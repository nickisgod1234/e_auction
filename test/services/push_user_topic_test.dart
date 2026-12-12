// PushNotificationService.subscribeToUser: ทาง cm-api ลงทะเบียนเครื่องแทนการสมัครหัวข้อต่อผู้ใช้ (9 ธ.ค. 2026)
// หัวข้อ eauction_user_<id> เดาชื่อได้และใครก็สมัครได้ · ทางเดิม (CmApi ปิด) ยังสมัครหัวข้อเหมือนเดิม
import 'package:e_auction/core/cm_api.dart';
import 'package:e_auction/services/push_notification_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  final push = PushNotificationService.instance;
  late List<String> calls;
  var ready = true;

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    calls = [];
    ready = true;
    push.subscribeTopic = (t) async => calls.add('sub:$t');
    push.unsubscribeTopic = (t) async => calls.add('unsub:$t');
    push.pushReadyOverride = () async => ready;
    push.registerDeviceOverride = () async => calls.add('register');
  });

  tearDown(() async {
    CmApi.baseUrl = const String.fromEnvironment('CM_API_BASE');
    push.registeredTokenForTest = null;
    push.pushReadyOverride = null;
    push.registerDeviceOverride = null;
  });

  test('ทาง cm-api: ลงทะเบียนเครื่องทุกครั้ง ไม่สมัครหัวข้อ และยกเลิกหัวข้อเดิมครั้งเดียว', () async {
    CmApi.baseUrl = 'http://cm.test/api/v1';

    await push.subscribeToUser('4101');
    await push.subscribeToUser('4101');

    expect(calls, ['register', 'unsub:eauction_user_4101', 'register']);
    expect(calls.where((c) => c.startsWith('sub:')), isEmpty);
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getStringList(PushNotificationService.legacyTopicDroppedKey), ['eauction_user_4101']);
  });

  test('ทาง cm-api: เปลี่ยนบัญชีในเครื่องเดิม ยกเลิกหัวข้อเดิมของเลขใหม่ด้วย', () async {
    CmApi.baseUrl = 'http://cm.test/api/v1';

    await push.subscribeToUser('4101');
    await push.subscribeToUser('1000002');

    expect(calls, ['register', 'unsub:eauction_user_4101', 'register', 'unsub:eauction_user_1000002']);
  });

  test('ทาง cm-api: ยกเลิกหัวข้อเดิมไม่สำเร็จ ลองใหม่รอบถัดไป', () async {
    CmApi.baseUrl = 'http://cm.test/api/v1';
    var fail = true;
    push.unsubscribeTopic = (t) async {
      calls.add('unsub:$t');
      if (fail) throw Exception('offline');
    };

    await push.subscribeToUser('4101');
    fail = false;
    await push.subscribeToUser('4101');
    await push.subscribeToUser('4101');

    expect(calls.where((c) => c.startsWith('unsub:')).length, 2);
  });

  test('ทาง cm-api: iOS ยังไม่มี APNs token ยังไม่ลงทะเบียน (รอบเปิดแอปถัดไปลองใหม่)', () async {
    CmApi.baseUrl = 'http://cm.test/api/v1';
    ready = false;

    await push.subscribeToUser('4101');

    expect(calls, isEmpty);
  });

  test('ทาง cm-api: กลับเข้าแอปแล้วลงทะเบียนซ้ำเฉพาะเมื่อ login อยู่และยังลงทะเบียนไม่สำเร็จ', () async {
    CmApi.baseUrl = 'http://cm.test/api/v1';

    // ไม่ได้ login: ไม่ทำอะไร
    await push.retryRegistrationIfNeeded();
    expect(calls, isEmpty);

    // login อยู่ ยังไม่เคยลงทะเบียนสำเร็จ (เช่น APNs ยังไม่พร้อมตอน login): ลงทะเบียนใหม่
    SharedPreferences.setMockInitialValues({'id': '4101'});
    await push.retryRegistrationIfNeeded();
    expect(calls.where((c) => c == 'register').length, 1);

    // ลงทะเบียนสำเร็จแล้ว: ไม่ยิงซ้ำทุกครั้งที่สลับแอป
    push.registeredTokenForTest = 'fcm-ok';
    await push.retryRegistrationIfNeeded();
    expect(calls.where((c) => c == 'register').length, 1);
  });

  test('ทางเดิม: กลับเข้าแอปไม่ลงทะเบียนเครื่อง', () async {
    CmApi.baseUrl = '';
    SharedPreferences.setMockInitialValues({'id': '77'});

    await push.retryRegistrationIfNeeded();

    expect(calls, isEmpty);
  });

  test('ทางเดิม (CmApi ปิด): สมัครหัวข้อต่อผู้ใช้เหมือนเดิม ไม่ลงทะเบียนเครื่อง', () async {
    CmApi.baseUrl = '';

    await push.subscribeToUser('77');

    expect(calls, ['sub:eauction_user_77']);
    await push.unsubscribeFromUser('77');
    expect(calls, ['sub:eauction_user_77', 'unsub:eauction_user_77']);
  });

  test('ชื่อหัวข้อตัดอักษรที่ใช้ไม่ได้ · ว่าง = ไม่มีหัวข้อ', () {
    expect(PushNotificationService.userTopicFor('12 3#'), 'eauction_user_123');
    expect(PushNotificationService.userTopicFor('#'), isNull);
  });
}
