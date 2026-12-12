import 'dart:async';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'dart:convert';
import 'dart:io' show Platform;

import 'package:shared_preferences/shared_preferences.dart';

import '../core/app_log.dart';
import '../core/cm_api.dart';
import 'notification_inbox_service.dart';
import 'push_router.dart';

const _pushChannel = MethodChannel('e_auction/push');
const _notifyIcon = '@drawable/ic_stat_notify';
const _channelId = 'eauction_general';

@pragma('vm:entry-point')
Future<void> firebaseMessagingBackgroundHandler(RemoteMessage message) async {
  WidgetsFlutterBinding.ensureInitialized();
  await Firebase.initializeApp();
  await PushNotificationService.instance.presentRemote(message);
}

class PushNotificationService {
  PushNotificationService._();

  static final PushNotificationService instance = PushNotificationService._();

  // ── push ระหว่างเปิดแอป ให้หน้าจอที่เปิดอยู่ดึงข้อมูลทันที (F1 · ใช้กับ RefreshPolicy) ──

  static final StreamController<Map<String, String>> _messages =
      StreamController<Map<String, String>>.broadcast();

  /// data ของทุก push ที่มาตอนเปิดแอปอยู่ (FirebaseMessaging.onMessage) · ทุกค่าเป็น String มี `type` เสมอ (cm-api แนบให้)
  static Stream<Map<String, String>> get messages => _messages.stream;

  /// ส่ง data เข้า [messages] (onMessage เรียก · test เรียกจำลอง push ได้)
  static void publish(Map<String, String> data) {
    if (data.isEmpty || _messages.isClosed) return;
    _messages.add(data);
  }

  // ── ห้องแชทที่เปิดอยู่: push ของห้องนั้นไม่ต้องขึ้นแถบแจ้งเตือน (ข้อความขึ้นบนจออยู่แล้ว) ──

  /// ห้องที่หน้าแชทเปิดอยู่ (เก็บทุกหน้า: ห้องเดียวกันเปิดซ้อน 2 หน้าได้ เช่น แท็บแชท + หน้าที่เปิดจากการแตะแจ้งเตือน)
  static final List<_OpenRoom> _openRooms = [];

  /// ช่องรหัสห้องตามชนิด push · ชนิดอื่นไม่ใช่ห้องแชท
  static const Map<String, String> _roomField = {
    'chat_message': 'session_id',
    'technician_message': 'thread_id',
  };

  /// หน้าแชทจดว่ากำลังเปิดห้องนี้ ([type] = ชนิด push เช่น `chat_message`) · [visible] = หน้ายังอยู่บนสุดไหม
  /// คืน token ของหน้านี้ ปิดหน้าแล้วต้องเรียก [leaveRoom] พร้อม token เสมอ
  static Object enterRoom(String type, Object id, {bool Function()? visible}) {
    final room = _OpenRoom('$type:$id', visible);
    _openRooms.add(room);
    return room;
  }

  /// ล้างห้องที่จดไว้ของหน้านี้ ([token] จาก [enterRoom]) ไม่ไปล้างของหน้าอื่นที่เปิดห้องเดียวกันอยู่
  /// (เดิมเก็บห้องเดียว ปิดหน้าบนแล้วหน้าล่างที่เปิดห้องเดียวกันถูกล้างไปด้วย แจ้งเตือนขึ้นซ้ำ · ผลตรวจ F1)
  /// ไม่ส่ง token = ล้างรายการล่าสุดของห้องนี้
  static void leaveRoom(String type, Object id, {Object? token}) {
    if (token != null) {
      _openRooms.removeWhere((room) => identical(room, token));
      return;
    }
    final index = _openRooms.lastIndexWhere((room) => room.key == '$type:$id');
    if (index >= 0) _openRooms.removeAt(index);
  }

  /// push นี้เป็นของห้องแชทที่เปิดอยู่บนจอหรือไม่
  static bool isOpenRoom(Map<String, dynamic> data) {
    if (_openRooms.isEmpty) return false;
    final type = data['type']?.toString() ?? '';
    final field = _roomField[type];
    if (field == null) return false;
    final id = data[field]?.toString() ?? '';
    if (id.isEmpty) return false;
    return _openRooms.any((room) => room.key == '$type:$id' && room.isVisible);
  }

  FlutterLocalNotificationsPlugin? _localNotifications;
  bool _channelReady = false;
  String? _userTopic;
  DateTime? _appleMissAt;

  void bind(FlutterLocalNotificationsPlugin plugin) {
    _localNotifications = plugin;
  }

  Future<void> start() async {
    try {
      await _ensureChannel();
      final messaging = FirebaseMessaging.instance;

      // ไม่ขอสิทธิ์ตอนเปิดแอปแล้ว NotificationPermission ขอหลัง login (ข้อ N1)
      await messaging.setForegroundNotificationPresentationOptions(
        alert: false,
        badge: true,
        sound: false,
      );

      FirebaseMessaging.onMessage.listen((m) {
        // push มาตอนเปิดแอปอยู่: ตัวเลขบนกระดิ่งเพิ่มทันที (เซิร์ฟเวอร์เขียนกล่องแจ้งเตือนไว้แล้ว)
        unawaited(const NotificationInboxService().refreshUnread());
        // หน้าจอที่ฟังอยู่ (แชท ราคา realtime badge) ดึงข้อมูลทันที
        publish(_data(m));
        unawaited(presentRemote(m));
      });

      // แตะ push ตอนแอปอยู่เบื้องหลัง / ตอนแอปปิดอยู่แล้วเปิดจาก push → ไปหน้าที่เกี่ยวข้อง (ข้อ T11)
      FirebaseMessaging.onMessageOpenedApp.listen((m) => PushRouter.open(_data(m)));
      final initial = await messaging.getInitialMessage();
      if (initial != null) unawaited(PushRouter.open(_data(initial)));

      // ลงทะเบียนเครื่องกับ cm-api ใหม่ทุกครั้งที่ token เปลี่ยน (เดิมไม่เคยส่ง token ขึ้นเซิร์ฟเวอร์)
      messaging.onTokenRefresh.listen((t) => registerDevice(token: t));

      // เปิดแอปที่ login ค้างอยู่: ทาง cm-api ลงทะเบียนเครื่องซ้ำทุกครั้ง ให้เซิร์ฟเวอร์ผูกเครื่องกับ token ปัจจุบัน
      // (แถวที่ลงทะเบียนก่อนเซิร์ฟเวอร์มี access_token_id จะได้ผูก) · ทางเดิมสมัครหัวข้อต่อผู้ใช้เหมือนเดิม
      final prefs = await SharedPreferences.getInstance();
      final userId = prefs.get('id')?.toString() ?? '';
      if (userId.isNotEmpty) {
        await subscribeToUser(userId);
      }

      // ทาง cm-api ไม่มีหัวข้อสำรองแล้ว: ลงทะเบียนไม่สำเร็จ (เน็ตหลุด/APNs ยังไม่พร้อม) ให้ลองใหม่ทุกครั้งที่กลับเข้าแอป
      // ไม่งั้นเครื่องนี้ไม่ได้ push เลยจนกว่าจะปิดแล้วเปิดแอปใหม่
      _lifecycle ??= AppLifecycleListener(
          onResume: () => unawaited(retryRegistrationIfNeeded()));
    } catch (error) {
      AppLog.w('Push setup skipped: $error');
    }
  }

  AppLifecycleListener? _lifecycle;
  bool _retrying = false;

  /// ทาง cm-api: login อยู่แต่เครื่องนี้ยังลงทะเบียนกับเซิร์ฟเวอร์ไม่สำเร็จ → ลงทะเบียนใหม่ (เรียกตอนกลับเข้าแอป)
  /// ลงทะเบียนสำเร็จแล้ว / ไม่ได้ login / ทางเดิม = ไม่ทำอะไร
  @visibleForTesting
  Future<void> retryRegistrationIfNeeded() async {
    if (!CmApi.enabled || _registeredToken != null || _retrying) return;
    _retrying = true;
    try {
      final prefs = await SharedPreferences.getInstance();
      final userId = prefs.get('id')?.toString() ?? '';
      if (userId.isEmpty) return;
      await subscribeToUser(userId);
    } catch (error) {
      AppLog.w('ลงทะเบียนเครื่องซ้ำไม่สำเร็จ: $error');
    } finally {
      _retrying = false;
    }
  }

  Future<void> presentRemote(RemoteMessage message) async {
    final foreground =
        WidgetsBinding.instance.lifecycleState == AppLifecycleState.resumed;
    if (!foreground && message.notification != null) return;
    // เปิดห้องแชทนั้นอยู่: ข้อความขึ้นบนจออยู่แล้ว ไม่ต้องขึ้นแถบแจ้งเตือน
    if (foreground && isOpenRoom(message.data)) return;

    final title = _text(message.notification?.title) ??
        _text(message.data['title']) ??
        'BidDee';
    final body = _text(message.notification?.body) ??
        _text(message.data['body']) ??
        '';
    if (body.isEmpty && title == 'BidDee') return;
    // แนบ data เป็น payload ให้แตะแล้วไปหน้าที่เกี่ยวข้องได้
    await _showNotification(title, body.isEmpty ? 'มีการแจ้งเตือนใหม่' : body,
        payload: message.data.isEmpty ? null : jsonEncode(message.data));
  }

  static Map<String, String> _data(RemoteMessage m) => m.data.map((k, v) => MapEntry(k, '$v'));

  /// ส่ง FCM token ขึ้น cm-api (`POST /core/devices`) หลัง login, เมื่อ token เปลี่ยน และตอนเปิดแอปที่ login ค้างอยู่ · ทางเดิมไม่ทำอะไร
  ///
  /// เซิร์ฟเวอร์ผูกเครื่องกับ token ที่ login อยู่ และส่ง push ถึงผู้ใช้เฉพาะเครื่องที่ลงทะเบียนที่นี่
  Future<void> registerDevice({String? token}) async {
    if (!CmApi.enabled) return;
    try {
      final fcm = token ?? await FirebaseMessaging.instance.getToken();
      if (fcm == null || fcm.isEmpty) return;
      await CmApi.call('POST', '/core/devices', body: {
        'platform': Platform.isIOS ? 'ios' : 'android',
        'fcm_token': fcm,
      });
      _registeredToken = fcm;
    } catch (error) {
      AppLog.w('ลงทะเบียนเครื่องกับ cm-api ไม่สำเร็จ: $error');
    }
  }

  /// ยกเลิกเครื่องนี้บน cm-api ก่อน logout (ต้องยังมี token)
  Future<void> unregisterDevice() async {
    if (!CmApi.enabled) return;
    try {
      final fcm = _registeredToken ?? await FirebaseMessaging.instance.getToken();
      if (fcm == null || fcm.isEmpty) return;
      await CmApi.call('DELETE', '/core/devices', body: {'fcm_token': fcm});
    } catch (error) {
      AppLog.w('ยกเลิกเครื่องบน cm-api ไม่สำเร็จ: $error');
    }
    _registeredToken = null;
  }

  String? _registeredToken;

  /// test: จำลองว่าเครื่องนี้ลงทะเบียนสำเร็จแล้ว / ยังไม่สำเร็จ
  @visibleForTesting
  set registeredTokenForTest(String? token) => _registeredToken = token;

  /// เลขสมาชิกที่ยกเลิกหัวข้อต่อผู้ใช้เดิมไปแล้ว (ทาง cm-api ทำครั้งเดียวต่อเลข)
  static const legacyTopicDroppedKey = 'push_legacy_user_topic_dropped';

  // จุดที่แตะ Firebase โดยตรง · test แทนที่ได้
  @visibleForTesting
  Future<void> Function(String topic) subscribeTopic =
      (topic) => FirebaseMessaging.instance.subscribeToTopic(topic);
  @visibleForTesting
  Future<void> Function(String topic) unsubscribeTopic =
      (topic) => FirebaseMessaging.instance.unsubscribeFromTopic(topic);
  @visibleForTesting
  Future<bool> Function()? pushReadyOverride;
  @visibleForTesting
  Future<void> Function()? registerDeviceOverride;

  /// ชื่อหัวข้อต่อผู้ใช้ของทางเดิม (null = เลขใช้ทำชื่อหัวข้อไม่ได้)
  @visibleForTesting
  static String? userTopicFor(String userId) {
    final safe = userId.replaceAll(RegExp(r'[^A-Za-z0-9\-_.~%]'), '');
    return safe.isEmpty ? null : 'eauction_user_$safe';
  }

  /// เรียกหลัง login และตอนเปิดแอปที่ login ค้างอยู่
  /// - ทาง cm-api: ลงทะเบียนเครื่อง (`POST /core/devices`) ไม่สมัครหัวข้อต่อผู้ใช้ (ดู [_useDeviceRegistration])
  /// - ทางเดิม (CmApi ปิด): สมัครหัวข้อ `eauction_user_<id>` เหมือนเดิม
  Future<void> subscribeToUser(String userId) async {
    if (CmApi.enabled) {
      await _useDeviceRegistration(userId);
      return;
    }
    final topic = userTopicFor(userId);
    if (topic == null) return;
    if (_userTopic == topic) return;
    if (!await _applePushReady()) return;
    if (_userTopic != null) {
      await unsubscribeTopic(_userTopic!);
    }
    await subscribeTopic(topic);
    _userTopic = topic;
    AppLog.d('สมัครรับหัวข้อ $topic');
  }

  /// ทาง cm-api: เซิร์ฟเวอร์ส่ง push ตรงถึงเครื่องที่ลงทะเบียนและยัง login อยู่
  /// หัวข้อ `eauction_user_<id>` เดาชื่อได้และเครื่องใดก็สมัครได้ (แอบรับ push ของคนอื่นได้ · logout แล้วยังได้รับ)
  /// จึงไม่สมัคร และยกเลิกหัวข้อเดิมครั้งเดียวต่อเลขสมาชิก เผื่อเครื่องนี้เคยสมัครตอนใช้ทางเดิม
  Future<void> _useDeviceRegistration(String userId) async {
    // iOS ต้องมี APNs token ก่อนจึงขอ FCM token และยกเลิกหัวข้อได้
    if (!await (pushReadyOverride ?? _applePushReady)()) return;
    await (registerDeviceOverride ?? registerDevice)();

    final topic = userTopicFor(userId);
    if (topic == null) return;
    final prefs = await SharedPreferences.getInstance();
    final dropped = prefs.getStringList(legacyTopicDroppedKey) ?? const <String>[];
    if (dropped.contains(topic)) return;
    try {
      await unsubscribeTopic(topic);
      await prefs.setStringList(legacyTopicDroppedKey, [...dropped, topic]);
      AppLog.d('ยกเลิกหัวข้อเดิม $topic (ทาง cm-api ใช้การลงทะเบียนเครื่อง)');
    } catch (error) {
      // ไม่บันทึกว่าทำแล้ว · รอบเปิดแอปถัดไปลองใหม่
      AppLog.w('ยกเลิกหัวข้อเดิมไม่สำเร็จ: $error');
    }
  }

  Future<void> unsubscribeFromUser(String userId) async {
    final topic = userTopicFor(userId);
    if (topic == null) return;
    await unsubscribeTopic(topic);
    if (_userTopic == topic) _userTopic = null;
  }

  String? _text(Object? value) {
    final text = value?.toString().trim() ?? '';
    if (text.isEmpty) return null;
    return text;
  }

  Future<bool> _applePushReady() async {
    if (defaultTargetPlatform != TargetPlatform.iOS) return true;
    final current = await FirebaseMessaging.instance.getAPNSToken();
    if (current != null && current.isNotEmpty) {
      _appleMissAt = null;
      return true;
    }
    final missed = _appleMissAt;
    if (missed != null &&
        DateTime.now().difference(missed) < const Duration(seconds: 8)) {
      return false;
    }
    String? problem;
    try {
      problem = await _pushChannel.invokeMethod<String>('registerApns');
    } catch (error) {
      problem = '$error';
    }
    for (var attempt = 0; attempt < 20; attempt++) {
      await Future.delayed(const Duration(milliseconds: 500));
      final token = await FirebaseMessaging.instance.getAPNSToken();
      if (token != null && token.isNotEmpty) {
        _appleMissAt = null;
        return true;
      }
    }
    _appleMissAt = DateTime.now();
    final detail = problem == null || problem.isEmpty ? '' : ': $problem';
    AppLog.d('APNs token ยังไม่มี จึงยังไม่สมัครรับหัวข้อ/ลงทะเบียนเครื่อง$detail');
    return false;
  }

  Future<void> _ensureChannel() async {
    if (_localNotifications == null) {
      final plugin = FlutterLocalNotificationsPlugin();
      const android = AndroidInitializationSettings(_notifyIcon);
      // ตัวนี้ใช้ตอนรับ push เบื้องหลัง ห้ามขอสิทธิ์ (ค่าเริ่มต้นของ plugin คือขอ)
      const ios = DarwinInitializationSettings(
        requestAlertPermission: false,
        requestBadgePermission: false,
        requestSoundPermission: false,
      );
      await plugin.initialize(
        const InitializationSettings(android: android, iOS: ios),
      );
      _localNotifications = plugin;
    }
    final plugin = _localNotifications;
    if (plugin == null) return;
    if (!_channelReady) {
      final androidPlugin = plugin.resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin>();
      await androidPlugin?.createNotificationChannel(
        const AndroidNotificationChannel(
          _channelId,
          'ทั่วไป',
          description: 'การแจ้งเตือนของ BidDee',
          importance: Importance.max,
        ),
      );
      _channelReady = true;
    }
  }

  Future<void> _showNotification(String title, String body, {String? payload}) async {
    await _ensureChannel();
    final plugin = _localNotifications;
    if (plugin == null) return;
    final details = NotificationDetails(
      android: const AndroidNotificationDetails(
        _channelId,
        'ทั่วไป',
        channelDescription: 'การแจ้งเตือนของ BidDee',
        importance: Importance.max,
        priority: Priority.high,
        icon: _notifyIcon,
      ),
      iOS: const DarwinNotificationDetails(
        presentAlert: true,
        presentBadge: true,
        presentSound: true,
      ),
    );
    await plugin.show(
      DateTime.now().millisecondsSinceEpoch.remainder(100000),
      title,
      body,
      details,
      payload: payload,
    );
  }
}

/// ห้องแชทที่หน้าหนึ่งเปิดอยู่ (ใช้เป็น token ของ [PushNotificationService.enterRoom])
class _OpenRoom {
  _OpenRoom(this.key, this.visible);
  final String key;
  final bool Function()? visible;

  bool get isVisible {
    try {
      return visible?.call() ?? true;
    } catch (_) {
      return false;
    }
  }
}
