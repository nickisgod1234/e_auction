// PushNotificationService: stream ของ push ระหว่างเปิดแอป และจำห้องแชทที่เปิดอยู่ (ไม่ขึ้นแถบแจ้งเตือนซ้ำ) · F1
import 'package:e_auction/services/push_notification_service.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  tearDown(() {
    PushNotificationService.leaveRoom('chat_message', 5);
    PushNotificationService.leaveRoom('technician_message', 9);
  });

  test('publish ส่ง data ให้ทุกตัวที่ฟัง · data ว่างไม่ส่ง', () async {
    final a = <Map<String, String>>[];
    final b = <Map<String, String>>[];
    final subA = PushNotificationService.messages.listen(a.add);
    final subB = PushNotificationService.messages.listen(b.add);
    PushNotificationService.publish({'type': 'outbid', 'auction_id': '12'});
    PushNotificationService.publish({});
    await Future<void>.delayed(Duration.zero);
    expect(a, [
      {'type': 'outbid', 'auction_id': '12'}
    ]);
    expect(b, a);
    await subA.cancel();
    await subB.cancel();
  });

  test('ห้องแชทที่เปิดอยู่: ชนิดและรหัสห้องตรงเท่านั้น', () {
    expect(PushNotificationService.isOpenRoom({'type': 'chat_message', 'session_id': '5'}), isFalse);
    PushNotificationService.enterRoom('chat_message', 5);
    expect(PushNotificationService.isOpenRoom({'type': 'chat_message', 'session_id': '5'}), isTrue);
    expect(PushNotificationService.isOpenRoom({'type': 'chat_message', 'session_id': 5}), isTrue);
    expect(PushNotificationService.isOpenRoom({'type': 'chat_message', 'session_id': '6'}), isFalse);
    expect(PushNotificationService.isOpenRoom({'type': 'technician_message', 'thread_id': '5'}), isFalse);
    expect(PushNotificationService.isOpenRoom({'type': 'outbid', 'auction_id': '5'}), isFalse);
  });

  test('มีหน้าอื่นทับห้อง (visible = false) ยังขึ้นแถบแจ้งเตือน', () {
    var visible = true;
    PushNotificationService.enterRoom('technician_message', 9, visible: () => visible);
    expect(PushNotificationService.isOpenRoom({'type': 'technician_message', 'thread_id': '9'}), isTrue);
    visible = false;
    expect(PushNotificationService.isOpenRoom({'type': 'technician_message', 'thread_id': '9'}), isFalse);
  });

  test('ปิดหน้าแล้วล้างห้อง · ล้างห้องอื่นไม่กระทบห้องที่เปิดอยู่', () {
    PushNotificationService.enterRoom('chat_message', 5);
    PushNotificationService.leaveRoom('chat_message', 4);
    expect(PushNotificationService.isOpenRoom({'type': 'chat_message', 'session_id': '5'}), isTrue);
    PushNotificationService.leaveRoom('chat_message', 5);
    expect(PushNotificationService.isOpenRoom({'type': 'chat_message', 'session_id': '5'}), isFalse);
  });

  test('ห้องเดียวกันเปิดซ้อน 2 หน้า: ปิดหน้าบน (token ของตัวเอง) ห้องของหน้าล่างยังจดอยู่', () {
    final lower = PushNotificationService.enterRoom('chat_message', 5);
    final upper = PushNotificationService.enterRoom('chat_message', 5);
    PushNotificationService.leaveRoom('chat_message', 5, token: upper);
    expect(PushNotificationService.isOpenRoom({'type': 'chat_message', 'session_id': '5'}), isTrue,
        reason: 'เดิมเก็บห้องเดียว ปิดหน้าบนแล้วล้างของหน้าล่างไปด้วย');
    PushNotificationService.leaveRoom('chat_message', 5, token: lower);
    expect(PushNotificationService.isOpenRoom({'type': 'chat_message', 'session_id': '5'}), isFalse);
  });

  test('หน้าบนถูกทับ (มองไม่เห็น) แต่หน้าล่างเปิดห้องอื่น: ตรวจทุกหน้า', () {
    final a = PushNotificationService.enterRoom('chat_message', 5, visible: () => false);
    final b = PushNotificationService.enterRoom('technician_message', 9);
    expect(PushNotificationService.isOpenRoom({'type': 'chat_message', 'session_id': '5'}), isFalse);
    expect(PushNotificationService.isOpenRoom({'type': 'technician_message', 'thread_id': '9'}), isTrue);
    PushNotificationService.leaveRoom('chat_message', 5, token: a);
    PushNotificationService.leaveRoom('technician_message', 9, token: b);
  });
}
