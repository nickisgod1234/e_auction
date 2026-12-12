import 'package:e_auction/core/app_log.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// สถานะสิทธิ์แจ้งเตือนจากมุมของแอป
enum NotifyStatus {
  /// อนุญาตแล้ว
  granted,

  /// ปฏิเสธแล้ว ถามซ้ำไม่ได้ ต้องไปเปิดใน Settings
  denied,

  /// ยังไม่เคยถาม
  notAsked,
}

/// จังหวะที่แอปพิจารณาว่าจะถามสิทธิ์
enum AskMoment {
  /// เข้าหน้าแรกหลัง login
  afterLogin,

  /// เสนอราคาหรือจองสำเร็จครั้งแรก
  firstBid,
}

/// สิ่งที่หน้าจอควรทำ
enum AskAction {
  /// ไม่ต้องทำอะไร
  none,

  /// แสดงหน้าอธิบาย แล้วค่อยขอสิทธิ์ถ้าผู้ใช้กดเปิด
  explain,

  /// บอกว่าแจ้งเตือนปิดอยู่ พร้อมปุ่มไป Settings
  remindSettings,
}

/// ส่วนที่คุยกับระบบปฏิบัติการ แยกไว้ให้ test แทนได้
abstract class PermissionPlatform {
  Future<AuthorizationStatus> read();
  Future<AuthorizationStatus> ask();
  Future<void> openSettings();
}

class _RealPlatform implements PermissionPlatform {
  static const _channel = MethodChannel('e_auction/push');

  @override
  Future<AuthorizationStatus> read() async =>
      (await FirebaseMessaging.instance.getNotificationSettings())
          .authorizationStatus;

  // firebase_messaging ขอได้ทั้ง iOS และ Android 13 ขึ้นไป
  @override
  Future<AuthorizationStatus> ask() async =>
      (await FirebaseMessaging.instance
              .requestPermission(alert: true, badge: true, sound: true))
          .authorizationStatus;

  @override
  Future<void> openSettings() =>
      _channel.invokeMethod<void>('openNotificationSettings');
}

/// ที่เดียวในแอปที่ขอสิทธิ์แจ้งเตือน (ข้อ N1)
/// หน้าจอถาม [whatToDo] แล้วแสดงหน้าอธิบายหรือแถบเตือนตามผล
class NotificationPermission {
  NotificationPermission({PermissionPlatform? platform})
      : _platform = platform ?? _RealPlatform();

  static NotificationPermission instance = NotificationPermission();

  final PermissionPlatform _platform;

  /// สถานะล่าสุดที่อ่านได้ ให้แถบเตือนบนหน้าแรกอัปเดตตาม
  final ValueNotifier<NotifyStatus?> latest = ValueNotifier(null);

  // จำไว้ใน SharedPreferences
  static const keyRequested = 'notify_requested'; // เคยเรียกป๊อปอัปของระบบแล้ว
  static const keyExplainCount = 'notify_explain_count'; // แสดงหน้าอธิบายไปกี่ครั้ง
  static const keyBidReminded = 'notify_bid_reminded'; // เตือนตอนเสนอราคาแล้ว

  /// แสดงหน้าอธิบายได้ไม่เกินกี่ครั้ง (หลัง login 1 + ตอนเสนอราคาครั้งแรก 1)
  static const maxExplain = 2;

  Future<NotifyStatus> status() async {
    try {
      final system = await _platform.read();
      final prefs = await SharedPreferences.getInstance();
      final requested = prefs.getBool(keyRequested) ?? false;
      return latest.value = toStatus(system, requested: requested);
    } catch (error, stack) {
      AppLog.e('อ่านสิทธิ์แจ้งเตือนไม่ได้', error, stack);
      return NotifyStatus.granted; // อ่านไม่ได้ก็ไม่รบกวนผู้ใช้
    }
  }

  /// แปลงสถานะของระบบเป็นของแอป
  /// Android ไม่มีสถานะ "ยังไม่เคยถาม" ก่อนถามจะได้ denied จึงดูจากว่าแอปเคยถามหรือยัง
  @visibleForTesting
  static NotifyStatus toStatus(AuthorizationStatus system,
      {required bool requested}) {
    switch (system) {
      case AuthorizationStatus.authorized:
      case AuthorizationStatus.provisional:
        return NotifyStatus.granted;
      case AuthorizationStatus.notDetermined:
        return NotifyStatus.notAsked;
      case AuthorizationStatus.denied:
        if (defaultTargetPlatform == TargetPlatform.android && !requested) {
          return NotifyStatus.notAsked;
        }
        return NotifyStatus.denied;
    }
  }

  /// ตัดสินว่าจังหวะนี้หน้าจอควรทำอะไร
  Future<AskAction> whatToDo(AskMoment moment) async {
    final current = await status();
    final prefs = await SharedPreferences.getInstance();
    return decide(
      status: current,
      moment: moment,
      explainCount: prefs.getInt(keyExplainCount) ?? 0,
      bidReminded: prefs.getBool(keyBidReminded) ?? false,
    );
  }

  @visibleForTesting
  static AskAction decide({
    required NotifyStatus status,
    required AskMoment moment,
    required int explainCount,
    required bool bidReminded,
  }) {
    switch (status) {
      case NotifyStatus.granted:
        return AskAction.none;
      case NotifyStatus.notAsked:
        final limit = moment == AskMoment.afterLogin ? 1 : maxExplain;
        return explainCount < limit ? AskAction.explain : AskAction.none;
      case NotifyStatus.denied:
        // หน้าแรกมีแถบเตือนอยู่แล้ว ตอนเสนอราคาเตือนครั้งเดียวพอ
        if (moment == AskMoment.firstBid && !bidReminded) {
          return AskAction.remindSettings;
        }
        return AskAction.none;
    }
  }

  /// เรียกตอนหน้าอธิบายขึ้น
  Future<void> markExplained() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt(keyExplainCount, (prefs.getInt(keyExplainCount) ?? 0) + 1);
  }

  /// เรียกตอนเตือนเรื่อง Settings ระหว่างเสนอราคาแล้ว
  Future<void> markBidReminded() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(keyBidReminded, true);
  }

  /// เรียกป๊อปอัปของระบบ คืน true ถ้าได้สิทธิ์
  Future<bool> request() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(keyRequested, true);
      final result = toStatus(await _platform.ask(), requested: true);
      latest.value = result;
      return result == NotifyStatus.granted;
    } catch (error, stack) {
      AppLog.e('ขอสิทธิ์แจ้งเตือนไม่ได้', error, stack);
      return false;
    }
  }

  /// เปิดหน้าตั้งค่าแจ้งเตือนของแอปในเครื่อง
  Future<void> openSettings() async {
    try {
      await _platform.openSettings();
    } catch (error, stack) {
      AppLog.e('เปิด Settings ไม่ได้', error, stack);
    }
  }
}
