import 'package:e_auction/services/notification_permission.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

class FakePlatform implements PermissionPlatform {
  FakePlatform(this.current, {this.answer = AuthorizationStatus.authorized});

  AuthorizationStatus current;
  AuthorizationStatus answer;
  int asked = 0;
  int opened = 0;

  @override
  Future<AuthorizationStatus> read() async => current;

  @override
  Future<AuthorizationStatus> ask() async {
    asked++;
    current = answer;
    return answer;
  }

  @override
  Future<void> openSettings() async => opened++;
}

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));
  tearDown(() => debugDefaultTargetPlatformOverride = null);

  group('toStatus', () {
    test('iOS ยังไม่เคยถาม = notAsked, ปฏิเสธ = denied', () {
      debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
      expect(NotificationPermission.toStatus(AuthorizationStatus.notDetermined, requested: false),
          NotifyStatus.notAsked);
      expect(NotificationPermission.toStatus(AuthorizationStatus.denied, requested: false),
          NotifyStatus.denied);
      expect(NotificationPermission.toStatus(AuthorizationStatus.provisional, requested: false),
          NotifyStatus.granted);
    });

    test('Android ได้ denied ก่อนถาม ถือว่ายังไม่เคยถามจนกว่าแอปจะขอเอง', () {
      debugDefaultTargetPlatformOverride = TargetPlatform.android;
      expect(NotificationPermission.toStatus(AuthorizationStatus.denied, requested: false),
          NotifyStatus.notAsked);
      expect(NotificationPermission.toStatus(AuthorizationStatus.denied, requested: true),
          NotifyStatus.denied);
    });
  });

  group('decide', () {
    AskAction d(NotifyStatus s, AskMoment m, {int count = 0, bool reminded = false}) =>
        NotificationPermission.decide(
            status: s, moment: m, explainCount: count, bidReminded: reminded);

    test('อนุญาตแล้วไม่ต้องทำอะไร', () {
      expect(d(NotifyStatus.granted, AskMoment.afterLogin), AskAction.none);
      expect(d(NotifyStatus.granted, AskMoment.firstBid), AskAction.none);
    });

    test('ยังไม่เคยถาม: หลัง login อธิบายครั้งแรกครั้งเดียว', () {
      expect(d(NotifyStatus.notAsked, AskMoment.afterLogin), AskAction.explain);
      expect(d(NotifyStatus.notAsked, AskMoment.afterLogin, count: 1), AskAction.none);
    });

    test('กดไว้ทีหลัง: ถามอีกครั้งเดียวตอนเสนอราคา', () {
      expect(d(NotifyStatus.notAsked, AskMoment.firstBid, count: 1), AskAction.explain);
      expect(d(NotifyStatus.notAsked, AskMoment.firstBid, count: 2), AskAction.none);
    });

    test('ปฏิเสธแล้ว: ไม่ถามซ้ำ เตือนเรื่อง Settings ตอนเสนอราคาครั้งเดียว', () {
      expect(d(NotifyStatus.denied, AskMoment.afterLogin), AskAction.none);
      expect(d(NotifyStatus.denied, AskMoment.firstBid), AskAction.remindSettings);
      expect(d(NotifyStatus.denied, AskMoment.firstBid, reminded: true), AskAction.none);
    });
  });

  group('ใช้งานจริงผ่าน platform ปลอม', () {
    test('เปิดแอปครั้งแรกบน iOS → อธิบาย → อนุญาต → ไม่ถามอีก', () async {
      debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
      final fake = FakePlatform(AuthorizationStatus.notDetermined);
      final p = NotificationPermission(platform: fake);

      expect(await p.whatToDo(AskMoment.afterLogin), AskAction.explain);
      await p.markExplained();
      expect(await p.request(), isTrue);
      expect(fake.asked, 1);
      expect(await p.whatToDo(AskMoment.firstBid), AskAction.none);
    });

    test('Android กดไว้ทีหลัง แล้วปฏิเสธตอนเสนอราคา', () async {
      debugDefaultTargetPlatformOverride = TargetPlatform.android;
      final fake = FakePlatform(AuthorizationStatus.denied, answer: AuthorizationStatus.denied);
      final p = NotificationPermission(platform: fake);

      expect(await p.whatToDo(AskMoment.afterLogin), AskAction.explain);
      await p.markExplained(); // กดไว้ทีหลัง ไม่เรียก request
      expect(await p.whatToDo(AskMoment.afterLogin), AskAction.none);
      expect(await p.whatToDo(AskMoment.firstBid), AskAction.explain);
      await p.markExplained();
      expect(await p.request(), isFalse);
      expect(await p.status(), NotifyStatus.denied);
      expect(await p.whatToDo(AskMoment.firstBid), AskAction.remindSettings);
      await p.markBidReminded();
      expect(await p.whatToDo(AskMoment.firstBid), AskAction.none);
    });

    test('อ่านสถานะไม่ได้ ไม่รบกวนผู้ใช้', () async {
      final p = NotificationPermission(platform: _Broken());
      expect(await p.status(), NotifyStatus.granted);
      expect(await p.request(), isFalse);
      await p.openSettings(); // ไม่โยน error
    });
  });

  group('ช่อง e_auction/push (ปุ่มเปิดหน้าตั้งค่าแจ้งเตือน)', () {
    TestWidgetsFlutterBinding.ensureInitialized();
    const channel = MethodChannel('e_auction/push');
    final messenger = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    tearDown(() => messenger.setMockMethodCallHandler(channel, null));

    test('ตัวจริงเรียก openNotificationSettings ทางช่องเดียวกับที่ MainActivity (Android) และ AppDelegate (iOS) รับ', () async {
      final calls = <String>[];
      messenger.setMockMethodCallHandler(channel, (call) async {
        calls.add(call.method);
        return null;
      });
      await NotificationPermission().openSettings();
      expect(calls, ['openNotificationSettings']);
    });

    test('ฝั่งเครื่องไม่มีตัวรับ/เปิดไม่ได้ ไม่ทำให้แอปพัง', () async {
      messenger.setMockMethodCallHandler(channel, (call) async => throw PlatformException(code: 'NO_SETTINGS'));
      await NotificationPermission().openSettings();
    });
  });
}

class _Broken implements PermissionPlatform {
  @override
  Future<AuthorizationStatus> read() => throw Exception('x');
  @override
  Future<AuthorizationStatus> ask() => throw Exception('x');
  @override
  Future<void> openSettings() => throw Exception('x');
}
