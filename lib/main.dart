
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:e_auction/views/first_page/request_otp_page/pin_login_page.dart';
import 'package:e_auction/theme/app_theme.dart';
import 'package:e_auction/theme/theme_controller.dart';
import 'package:provider/provider.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:e_auction/noti_ios/noti_ios.dart';
import 'package:e_auction/views/first_page/app_update/app_update_gate.dart';
import 'package:e_auction/views/first_page/widgets/dev_server_banner.dart';
import 'package:e_auction/services/push_notification_service.dart';
import 'package:e_auction/services/push_router.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_crashlytics/firebase_crashlytics.dart';
import 'package:e_auction/core/app_log.dart';
import 'package:e_auction/core/cm_api.dart';
import 'package:e_auction/services/app_log_uploader.dart';
import 'package:e_auction/services/notification_permission.dart';
import 'package:flutter/foundation.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:timezone/data/latest.dart' as tz;
import 'dart:async';
import 'package:e_auction/services/product_service.dart';
import 'package:e_auction/services/product_status_notifier.dart';
import 'package:e_auction/views/config/config_prod.dart';
import 'package:e_auction/views/first_page/my_products_page/my_products_page.dart';

/// ใช้เปิดหน้าจากการแตะ notification ที่ไม่มี BuildContext ให้ใช้
final GlobalKey<NavigatorState> navigatorKey = GlobalKey<NavigatorState>();

void main() async {
  WidgetsFlutterBinding.ensureInitialized();

  try {
    await Firebase.initializeApp();
    FirebaseMessaging.onBackgroundMessage(firebaseMessagingBackgroundHandler);
    await _setupCrashlytics();
  } catch (error) {
    AppLog.w('Firebase init skipped: $error');
  }
  _setupAppLogUpload();

  // ธีมที่ผู้ใช้เลือก/ค่าเริ่มต้นล่าสุดในเครื่อง ให้หน้าแรกเป็นธีมที่ถูกตั้งแต่เฟรมแรก
  await ThemeController.instance.load();

  // เปิดหน้าแอปก่อน แล้วค่อยตั้งค่าแจ้งเตือน
  // ถ้าตั้งค่าก่อน runApp ผู้ใช้ iOS จะเห็นจอขาวคู่กับป๊อปอัปขอสิทธิ์แจ้งเตือน
  runApp(const MyApp());
  // รอให้หน้าแรกวาดเสร็จก่อน ไม่งั้นป๊อปอัปขอสิทธิ์จะขึ้นก่อนหน้าแรกเหมือนเดิม
  await WidgetsBinding.instance.endOfFrame;
  // ถามธีมเริ่มต้นที่แอดมินตั้ง (cm-api) เบื้องหลัง ได้ค่าใหม่แล้วสลับเอง
  unawaited(ThemeController.instance.refresh());

  try {
    await _setupNotifications();
  } catch (error) {
    AppLog.w('Notification setup skipped: $error');
  }

  try {
    await PushNotificationService.instance.start();
  } catch (error) {
    AppLog.w('Push setup skipped: $error');
  }
}

/// ส่งรายงานแอปพังเข้า Firebase Crashlytics (ข้อ T1)
/// เก็บเฉพาะ release build ตอน debug ไม่ส่ง จะได้ไม่ปนกับแครชตอนพัฒนา
Future<void> _setupCrashlytics() async {
  final crashlytics = FirebaseCrashlytics.instance;
  await crashlytics.setCrashlyticsCollectionEnabled(!kDebugMode);

  // error ที่ Flutter จับได้ตอนวาดหน้าจอ
  FlutterError.onError = crashlytics.recordFlutterFatalError;

  // error ที่หลุดจาก async (Future ที่ไม่มีใคร catch)
  PlatformDispatcher.instance.onError = (error, stack) {
    crashlytics.recordError(error, stack, fatal: true);
    return true;
  };

  // AppLog.e ส่ง error ที่แอปจับได้เองเข้า Crashlytics แบบไม่ใช่แครช
  AppLog.errorReporter = (error, stack, reason) {
    crashlytics.recordError(error, stack, reason: reason);
  };
}

/// ส่ง error เข้า cm-api ด้วย (ดูในหลังบ้านได้โดยไม่ต้องมีบัญชี Firebase)
/// ต่อท้ายตัวจับ error เดิม (Crashlytics) ไม่แทนที่ · ทำงานเฉพาะเมื่อแอปใช้ cm-api
void _setupAppLogUpload() {
  if (!CmApi.enabled) return;
  final uploader = AppLogUploader.instance;

  final previousReporter = AppLog.errorReporter;
  AppLog.errorReporter = (error, stack, reason) {
    previousReporter?.call(error, stack, reason);
    uploader.add('error', reason, error: error is String ? null : error, stack: stack);
  };

  final previousFlutter = FlutterError.onError;
  FlutterError.onError = (details) {
    previousFlutter?.call(details);
    uploader.add('fatal', details.exceptionAsString(), stack: details.stack);
  };

  final previousPlatform = PlatformDispatcher.instance.onError;
  PlatformDispatcher.instance.onError = (error, stack) {
    uploader.add('fatal', error.toString(), stack: stack);
    return previousPlatform?.call(error, stack) ?? false;
  };

  uploader.start();
}

Future<void> _setupNotifications() async {
  // ตั้งค่า timezone
  tz.initializeTimeZones();

  final FlutterLocalNotificationsPlugin flutterLocalNotificationsPlugin =
      FlutterLocalNotificationsPlugin();

  // ตั้งค่า Android
  const AndroidInitializationSettings initializationSettingsAndroid =
      AndroidInitializationSettings('@mipmap/ic_launcher');

  // ตั้งค่า iOS: ไม่ขอสิทธิ์ตอนเปิดแอป ให้ NotificationPermission ขอหลัง login (ข้อ N1)
  // ค่าเริ่มต้นของ plugin คือขอทันที จึงต้องใส่ false ให้ครบ
  const DarwinInitializationSettings initializationSettingsIOS =
      DarwinInitializationSettings(
    requestAlertPermission: false,
    requestBadgePermission: false,
    requestSoundPermission: false,
  );

  const InitializationSettings initializationSettings = InitializationSettings(
    android: initializationSettingsAndroid,
    iOS: initializationSettingsIOS,
  );

  PushNotificationService.instance.bind(flutterLocalNotificationsPlugin);

  await flutterLocalNotificationsPlugin.initialize(
    initializationSettings,
    onDidReceiveNotificationResponse: (NotificationResponse response) {
      // แจ้งเตือนที่มาจาก push มี payload เป็น JSON ของ data → ไปหน้าที่เกี่ยวข้อง (ข้อ T11)
      if (response.payload?.startsWith('{') ?? false) {
        PushRouter.openPayload(response.payload);
        return;
      }
      // จัดการเมื่อผู้ใช้แตะที่แจ้งเตือน
      AppLog.d('🔔 MAIN: Notification tapped!');
      AppLog.d('🔔 MAIN: Payload: ${response.payload}');
      AppLog.d('🔔 MAIN: ID: ${response.id}');
      AppLog.d('🔔 MAIN: Action ID: ${response.actionId}');

      // เช็คว่าเป็น scheduled notification สำหรับประกาศผู้ชนะหรือไม่
      if (response.payload == 'announce_winners') {
        AppLog.d('🔔 MAIN: Received scheduled winner announcement notification');
        AppLog.d('🔔 MAIN: Calling announceWinnersAtScheduledTime...');
        // เรียกใช้ฟังก์ชันประกาศผู้ชนะ
        announceWinnersAtScheduledTime(flutterLocalNotificationsPlugin);
      } else if (response.payload?.startsWith('product_approval_') ?? false) {
        // แจ้งผลอนุมัติสินค้า พาไปดูสถานะสินค้าที่ผู้ใช้ลงไว้
        navigatorKey.currentState?.push(
          MaterialPageRoute(builder: (context) => const MyProductsPage()),
        );
      } else {
        AppLog.d('🔔 MAIN: Not a winner announcement notification, payload: ${response.payload}');
      }
    },
  );

  // เตือนรายวัน 18:00 ของ iOS (ทางเดิมเท่านั้น · ทาง cm-api ฟังก์ชันจะยกเลิกตัวที่ตั้งค้างไว้แทน
  // เพราะแจ้งเตือนมาจากเซิร์ฟเวอร์แล้ว) ระบบไม่ให้ตั้งเวลาจนกว่าผู้ใช้จะอนุญาต (error 2003)
  // ถ้าตั้งไม่ได้ต้องไม่ล้มทั้งฟังก์ชัน ไม่งั้น timer ด้านล่างไม่เริ่ม
  // แล้วค่อยตั้งใหม่ตอนได้สิทธิ์จากหน้าอธิบาย (ข้อ N1)
  await _scheduleDailyReminder(flutterLocalNotificationsPlugin);
  NotificationPermission.instance.latest.addListener(() {
    if (NotificationPermission.instance.latest.value == NotifyStatus.granted) {
      _scheduleDailyReminder(flutterLocalNotificationsPlugin);
    }
  });

  // ทาง cm-api: เซิร์ฟเวอร์ปิดประมูล ประกาศผู้ชนะ และเตือนใกล้ปิดเองทุกนาทีแล้วส่ง push (ข้อ B3)
  // แอปไม่ต้องสั่งประกาศผู้ชนะตอน 18.00 และไม่ต้องดึงรายการทั้งก้อนทุก 30 วิ (ขั้น 9 ⚠1 ⚠2)
  if (!CmApi.enabled) {
    // ตั้งค่า background task สำหรับประกาศผู้ชนะ
    await setupBackgroundWinnerAnnouncement();

    // ตั้งค่า timer สำหรับตรวจสอบการประมูลที่ใกล้หมดเวลา (สำหรับ iOS)
    _setupNearExpiryNotificationTimer(flutterLocalNotificationsPlugin);
  }

  // ตั้งค่า timer สำหรับตรวจสอบผลอนุมัติสินค้าที่ผู้ใช้ลงไว้ (ทางเดิม)
  // ทาง cm-api เซิร์ฟเวอร์ส่ง push ผลอนุมัติเองแล้ว ไม่ต้องถามทุก 2 นาที (F1)
  if (!CmApi.enabled) {
    _setupProductApprovalNotificationTimer(flutterLocalNotificationsPlugin);
  }
}

bool _dailyReminderScheduled = false;

Future<void> _scheduleDailyReminder(FlutterLocalNotificationsPlugin plugin) async {
  if (_dailyReminderScheduled) return;
  try {
    await setupIOSNewAuctionNotification(plugin);
    _dailyReminderScheduled = true;
  } catch (error) {
    AppLog.w('ยังตั้งเตือนรายวันไม่ได้ (รอสิทธิ์แจ้งเตือน): $error');
  }
}

// Timer สำหรับตรวจสอบผลอนุมัติสินค้าของผู้ใช้
Timer? _productApprovalNotificationTimer;

void _setupProductApprovalNotificationTimer(
  FlutterLocalNotificationsPlugin plugin,
) {
  _productApprovalNotificationTimer?.cancel();

  Future<void> runCheck() async {
    // ถ้ายังไม่ล็อกอินทั้งสองฟังก์ชันจะออกก่อนยิง request
    await ProductStatusNotifier.discoverPendingProducts();
    await ProductStatusNotifier.checkPendingProducts(plugin);
  }

  runCheck();

  // ทุก 2 นาที รอบที่ไม่มีสินค้ารออนุมัติจะไม่ยิง request เลย
  _productApprovalNotificationTimer = Timer.periodic(
    Duration(minutes: 2),
    (timer) async {
      AppLog.d('📦 MAIN: ตรวจสอบผลอนุมัติสินค้าที่ลงไว้...');
      await runCheck();
    },
  );

  AppLog.d('✅ MAIN: ตั้งค่า timer สำหรับตรวจสอบผลอนุมัติสินค้าแล้ว (ทุก 2 นาที)');
}

// Timer สำหรับตรวจสอบการประมูลที่ใกล้หมดเวลา
Timer? _nearExpiryNotificationTimer;

void _setupNearExpiryNotificationTimer(
  FlutterLocalNotificationsPlugin plugin,
) {
  // หยุด timer เก่าก่อน (ถ้ามี)
  _nearExpiryNotificationTimer?.cancel();

  // สร้าง ProductService instance
  final productService = ProductService(baseUrl: Config.apiUrlAuction);

  // เรียกใช้ทันทีครั้งแรก
  productService.checkAndNotifyNearExpiryAuctions(plugin);
  productService.cleanupExpiredNotificationFlags(plugin);

  // ตั้ง timer ให้ตรวจสอบทุก 30 วินาที (เพื่อให้ตรวจสอบบ่อยขึ้นและแจ้งเตือนได้ทันที)
  _nearExpiryNotificationTimer = Timer.periodic(
    Duration(seconds: 30),
    (timer) async {
      AppLog.d('⏰ MAIN: ตรวจสอบการประมูลที่ใกล้หมดเวลา...');
      await productService.checkAndNotifyNearExpiryAuctions(plugin);
      await productService.cleanupExpiredNotificationFlags(plugin);
    },
  );

  AppLog.d('✅ MAIN: ตั้งค่า timer สำหรับตรวจสอบการประมูลที่ใกล้หมดเวลาแล้ว (ทุก 30 วินาที)');
  AppLog.d('✅ MAIN: ระบบจะแจ้งเตือนทันทีเมื่อเหลือ <= 5 นาที และตั้งเวลาแจ้งเตือนล่วงหน้าเพื่อให้แจ้งเตือนแม้เมื่อออกจากแอพ');
}

class MyApp extends StatelessWidget {
  const MyApp({super.key});

  @override
  Widget build(BuildContext context) {
    // ธีมเปลี่ยนเมื่อผู้ใช้เลือก/แอดมินตั้งค่าเริ่มต้นใหม่ (ThemeController)
    return ChangeNotifierProvider<ThemeController>.value(
      value: ThemeController.instance,
      child: Consumer<ThemeController>(
        builder: (context, themes, _) => MaterialApp(
          navigatorKey: navigatorKey,
          title: AppTheme.appTitle,
          theme: AppTheme.build(themes.effective),
          home: loginEntryPage(),
          // บังคับอัปเดต (ทาง cm-api) ครอบเหนือ Navigator ไม่มีหน้าไหนทับได้
          // ไอคอนแถบสถานะตามพื้นของธีม (หน้าที่ไม่มีแถบหัว เช่น หน้า login จะไม่เป็นไอคอนขาวบนพื้นขาว)
          builder: (context, child) => AnnotatedRegion<SystemUiOverlayStyle>(
            value: BidPalette.of(themes.effective).isDark ? SystemUiOverlayStyle.light : SystemUiOverlayStyle.dark,
            // แถบ "ทดสอบ · เซิร์ฟเวอร์ dev" เฉพาะ build ที่ชี้ cm-api ตัว dev (ตัวจริงไม่แสดง)
            child: DevServerBanner(
              child: AppUpdateGate(navigatorKey: navigatorKey, child: child ?? const SizedBox()),
            ),
          ),
          debugShowCheckedModeBanner: false,
        ),
      ),
    );
  }
}
