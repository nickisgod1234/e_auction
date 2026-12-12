// flow test ขั้น 8: แชทกับเจ้าหน้าที่ทาง cm-api · รหัสกล่องตรงกับ flow ขั้น 8
// ตัวตนมาจาก token: ไม่ส่ง customer_id / sender_id (แก้ ⚠2 · B5)
// P0 P1 ตรวจระดับ service · P2–P6 เปิดหน้าจริง (แถบด้านล่าง หน้าแชท แดชบอร์ดแอดมิน หน้าแชทของแอดมิน หน้าแรก)
import 'dart:async';
import 'dart:convert';

import 'package:e_auction/core/api_client.dart';
import 'package:e_auction/core/cm_api.dart';
import 'package:e_auction/core/token_store.dart';
import 'package:e_auction/services/chat_service.dart';
import 'package:e_auction/services/chat_unread_service.dart';
import 'package:e_auction/services/push_notification_service.dart';
import 'package:e_auction/services/push_router.dart';
import 'package:e_auction/main.dart';
import 'package:e_auction/views/first_page/admin_chat_page/admin_chat_page.dart';
import 'package:e_auction/views/first_page/admin_dashboard/admin_dashboard.dart';
import 'package:e_auction/views/first_page/chat_page/chat_page.dart';
import 'package:e_auction/views/first_page/coupon_page/coupon_detail_page.dart';
import 'package:e_auction/views/first_page/coupon_page/my_coupons_page.dart';
import 'package:e_auction/views/first_page/home_screen.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/material.dart';
import 'package:e_auction/models/coupon_model.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fakes.dart';
import 'flow_harness.dart';

/// ผู้ใช้ที่ login แล้ว (UserDataManager.isLoggedIn ต้องมีเบอร์ token และ id)
void _loggedIn(String id, {bool admin = false}) => SharedPreferences.setMockInitialValues(
    {'id': id, 'phone_number': '0812345678', 'token_otp': 'cm-api', 'is_admin': admin, 'userConsent': true});

/// จอขนาดมือถือ และไม่นับ error ล้นจอจากฟอนต์ทดสอบ (กว้างกว่าฟอนต์จริง)
void _phone(WidgetTester tester) {
  tester.view.physicalSize = const Size(1290, 2796);
  tester.view.devicePixelRatio = 3;
  addTearDown(tester.view.reset);
  final original = FlutterError.onError;
  FlutterError.onError = (d) {
    if (d.exceptionAsString().contains('overflowed')) return;
    original?.call(d);
  };
  addTearDown(() => FlutterError.onError = original);
}

/// ปิดหน้าให้ตัวดึงข้อมูลเป็นรอบหยุด ก่อนจบ test
Future<void> _close(WidgetTester tester) async {
  await tester.pumpWidget(const SizedBox());
  await tester.pump(const Duration(seconds: 35));
}

Map<String, Object?> _msg(int id, String type, String text) => {
      'id': id, 'session_id': 5, 'sender_type': type, 'sender_id': type == 'admin' ? 1 : 900, 'sender_name': type,
      'message': text, 'message_type': 'text', 'is_read': false, 'is_mine': type == 'customer',
      'created_at': '2026-11-22T10:0$id:00+07:00',
    };

/// คูปองแบบ CouponResource ของ cm-api
Map<String, Object?> _coupon(String code, String status, {String? name, double? percent = 10, double? used, String? ref}) => {
      'id': code.hashCode, 'code': code, 'type': 'promotion', 'name': name ?? 'คูปอง $code', 'description': 'ทดสอบ',
      'status': status, 'quotation_id': null, 'discount_percent': percent, 'discount_amount': percent == null ? 100.0 : null,
      'min_purchase_amount': 0.0, 'max_discount_amount': 500.0, 'created_at': '2026-11-29T12:00:00+07:00',
      'expires_at': '2026-12-29T12:00:00+07:00', 'used_at': used == null ? null : '2026-11-30T12:00:00+07:00',
      'used_in_order_id': ref, 'used_discount': used,
    };

/// คูปองของฉัน: ใช้ได้ 2 · ใช้แล้ว 1 (ประมูล 412) · หมดอายุ 1 · ยกเลิก 1
final _coupons = [
  _coupon('BDAAAA1111', 'active'),
  _coupon('BDEEEE5555', 'active', percent: null),
  _coupon('BDBBBB2222', 'used', used: 120, ref: 'auction:412'),
  _coupon('BDCCCC3333', 'expired'),
  _coupon('BDDDDD4444', 'cancelled'),
];

/// แถวของ GET /me/bids
Map<String, Object?> _bid(int id, String type, String title, bool won, num total) => {
      'id': id, 'product_id': id + 1000, 'type': type, 'title': title, 'state': 'ended',
      'my': {'bid_count': 1, 'best_bid': total, 'reserved_quantity': 1, 'total_amount': total, 'is_leading': won, 'won': won},
    };

void main() {
  final calls = <String>[];
  final bodies = <String, Object?>{};
  late Map<String, Object> routes;
  Completer<void>? gate; // ตั้งไว้ = คำขอรอจนกว่าจะ complete (ดูสถานะกำลังโหลด)

  setUp(() {
    gate = null;
    calls.clear();
    bodies.clear();
    CmApi.baseUrl = 'http://cm.test/api/v1';
    TokenStore.instance = MemoryTokenStore('T');
    SharedPreferences.setMockInitialValues({'id': '900'});
    routes = {};
    ApiClient.instance = ApiClient(client: MockClient((req) async {
      final key = '${req.method} ${req.url.path.replaceFirst('/api/v1', '')}';
      calls.add('$key?${req.url.query}');
      expect(req.headers['Authorization'], 'Bearer T');
      if (req.body.isNotEmpty) bodies[key] = jsonDecode(req.body);
      if (gate != null) await gate!.future;
      final data = routes[key];
      if (data is FakeReply) return data.toResponse();
      final body = data == null ? {'ok': false, 'error': {'code': 'FORBIDDEN', 'message': 'ไม่มีสิทธิ์'}} : {'ok': true, 'data': data};
      return http.Response.bytes(utf8.encode(jsonEncode(body)), data == null ? 403 : 200,
          headers: {'content-type': 'application/json; charset=utf-8'});
    }));
  });

  tearDown(() {
    CmApi.baseUrl = const String.fromEnvironment('CM_API_BASE');
    ApiClient.instance = ApiClient();
  });

  flowTest(8, 'P0', 'ลูกค้า: เปิดห้อง → โหลดข้อความ → ส่ง', (tester, path) async {
    routes['POST /biddee/support/sessions'] = {'id': 5, 'customer_id': 900, 'admin_id': null, 'status': 'waiting', 'created_at': '2026-11-22T10:00:00+07:00', 'updated_at': '2026-11-22T10:00:00+07:00'};
    routes['GET /biddee/support/sessions/5/messages'] = {'session': {}, 'messages': [_msg(1, 'admin', 'สวัสดีค่ะ')]};
    routes['POST /biddee/support/sessions/5/read'] = {'ok': true};
    routes['POST /biddee/support/sessions/5/messages'] = _msg(2, 'customer', 'สอบถามค่ะ');
    routes['GET /biddee/support/unread'] = {'unread_count': 1};

    await path.step('SES', 'เปิด/ดึงห้องของฉันด้วย token ไม่ส่ง customer_id', () async {
      final r = await ChatService.createOrGetSession(customerId: 123456); // id ที่ส่งมาไม่ถูกใช้
      expect(r.success, isTrue);
      expect(r.data!['id'], 5);
      expect(bodies.containsKey('POST /biddee/support/sessions'), isFalse);
    });
    await path.step('MSG', 'โหลดข้อความ และทำเครื่องหมายอ่านแล้ว', () async {
      final r = await ChatService.getMessages(sessionId: 5, customerId: 123456);
      expect(r.data!.single.message, 'สวัสดีค่ะ');
      expect((await ChatService.markMessagesAsRead(sessionId: 5, recipientType: 'customer', recipientId: 123456)).success, isTrue);
      expect(await ChatUnreadService.getUnreadCount(), 1);
    });
    await path.step('SEND', 'ส่งข้อความ: ส่งแค่ข้อความ ผู้ส่งมาจาก token', () async {
      final r = await ChatService.sendMessage(sessionId: 5, customerId: 123456, message: 'สอบถามค่ะ');
      expect(r.success, isTrue);
      expect(bodies['POST /biddee/support/sessions/5/messages'], {'message': 'สอบถามค่ะ'});
    });
  });

  flowTest(8, 'P1', 'แอดมิน: ห้องที่รอ → รับผิดชอบ · ไม่ใช่แอดมินเซิร์ฟเวอร์ปฏิเสธ', (tester, path) async {
    routes['GET /biddee/admin/support/sessions'] = [
      {'id': 5, 'customer_id': 900, 'status': 'waiting', 'customer_phone': '0812345678', 'unread_count': 1}
    ];
    routes['POST /biddee/admin/support/sessions/5/assign'] = {'id': 5, 'status': 'active', 'admin_id': 1};

    await path.step('DASH', 'ห้องที่รอและห้องของฉันจาก API แอดมิน', () async {
      final pending = await ChatService.getPendingSessions();
      expect(pending.data!.single['customer_phone'], '0812345678');
      await ChatService.getMySessions(adminId: 1);
      expect(calls.any((c) => c.contains('status=waiting')), isTrue);
      expect(calls.any((c) => c.contains('mine=1')), isTrue);
    });
    await path.step('CLAIM', 'กดรับผิดชอบ: assign ด้วย token ของแอดมิน', () async {
      final r = await ChatService.assignAdmin(sessionId: 5, adminId: 1);
      expect(r.success, isTrue);
      routes.remove('POST /biddee/admin/support/sessions/5/assign');
      final denied = await ChatService.assignAdmin(sessionId: 5, adminId: 1);
      expect(denied.success, isFalse, reason: 'ผู้ใช้ทั่วไปต้องถูกปฏิเสธที่เซิร์ฟเวอร์');
    });
  });

  flowTest(8, 'P2', 'ลูกค้าแตะ แชท → มี customer_id → เปิดห้อง → ดึงข้อความใหม่เมื่อได้ push (สำรองทุก 30 วิ)', (tester, path) async {
    _phone(tester);
    _loggedIn('900');
    routes['GET /biddee/support/unread'] = {'unread_count': 0};
    // รูปแบบเดียวกับ SupportSessionResource ของ cm-api (last_message_at ส่งเสมอ ถ้ายังไม่มีข้อความใช้ created_at)
    routes['POST /biddee/support/sessions'] = {'id': 5, 'customer_id': 900, 'admin_id': null, 'status': 'waiting', 'created_at': '2026-11-22T10:00:00+07:00', 'updated_at': '2026-11-22T10:00:00+07:00', 'last_message_at': '2026-11-22T10:00:00+07:00'};
    routes['GET /biddee/support/sessions/5/messages'] = {'session': {}, 'messages': [_msg(1, 'admin', 'สวัสดีค่ะ')]};
    routes['POST /biddee/support/sessions/5/read'] = {'ok': true};

    await path.step('A', 'แตะ แชท ที่แถบด้านล่างของหน้าแรก → หน้าแชทเป็นแท็บในหน้าแรก (แถบล่างยังอยู่) เปิดห้องตอนเลือกแท็บ', () async {
      useFakePermission(AuthorizationStatus.authorized);
      await tester.pumpWidget(const MaterialApp(home: HomeScreen()));
      await settle(tester);
      expect(find.byType(ChatPage), findsNothing);
      expect(calls.any((c) => c.startsWith('POST /biddee/support/sessions')), isFalse, reason: 'ยังไม่เลือกแท็บแชท ต้องยังไม่เปิดห้อง');
      await tester.tap(find.descendant(of: find.byType(BottomNavigationBar), matching: find.text('แชท')));
      await settle(tester);
      expect(find.byType(ChatPage), findsOneWidget);
      expect(find.byType(BottomNavigationBar), findsOneWidget, reason: 'แถบล่างต้องยังอยู่');
    });
    await path.step('ID', 'มี customer_id (login แล้ว) → เปิดห้องของฉันและโหลดข้อความ', () async {
      expect(calls, contains('POST /biddee/support/sessions?'));
      expect(find.text('สวัสดีค่ะ'), findsOneWidget);
    });
    await path.step('POLL', 'ได้ push chat_message ของห้องนี้ → ดึงเฉพาะข้อความใหม่ (after_id) ขึ้นบนจอทันที · ไม่ดึงทุก 5 วิแล้ว สำรองทุก 30 วิ (F1)', () async {
      int fetches() => calls.where((c) => c.startsWith('GET /biddee/support/sessions/5/messages')).length;
      final before = fetches();
      await tester.pump(const Duration(seconds: 10));
      await settle(tester);
      expect(fetches(), before, reason: 'ไม่ดึงทุก 5 วิแล้ว');

      // push ของห้องอื่นไม่ทำอะไร
      PushNotificationService.publish({'type': 'chat_message', 'session_id': '6'});
      await settle(tester);
      expect(fetches(), before);

      routes['GET /biddee/support/sessions/5/messages'] = {'session': {}, 'messages': [_msg(2, 'admin', 'มีอะไรให้ช่วยคะ')]};
      expect(find.text('มีอะไรให้ช่วยคะ'), findsNothing);
      expect(PushNotificationService.isOpenRoom({'type': 'chat_message', 'session_id': '5'}), isTrue,
          reason: 'เปิดห้องนี้อยู่ push ของห้องนี้ไม่ขึ้นแถบแจ้งเตือน');
      final pushedAt = calls.length;
      PushNotificationService.publish({'type': 'chat_message', 'session_id': '5'});
      await settle(tester);
      expect(calls.sublist(pushedAt).any((c) => c.startsWith('POST /biddee/support/sessions/5/read')), isTrue,
          reason: 'ข้อความใหม่จากเจ้าหน้าที่ ทำเครื่องหมายอ่านแล้ว');
      expect(calls.where((c) => c.startsWith('GET /biddee/support/sessions/5/messages?after_id=1&')), hasLength(1));
      expect(find.text('สวัสดีค่ะ'), findsOneWidget, reason: 'ข้อความเดิมยังอยู่');
      expect(find.text('มีอะไรให้ช่วยคะ'), findsOneWidget);

      // สำรอง: ครบ 30 วิ โหลดล่าสุด (ไม่มี after_id)
      routes['GET /biddee/support/sessions/5/messages'] = {
        'session': {},
        'messages': [_msg(1, 'admin', 'สวัสดีค่ะ'), _msg(2, 'admin', 'มีอะไรให้ช่วยคะ'), _msg(3, 'admin', 'รอสักครู่นะคะ')]
      };
      final mid = fetches();
      await tester.pump(const Duration(seconds: 30));
      await settle(tester);
      expect(fetches(), mid + 1);
      expect(calls.lastWhere((c) => c.startsWith('GET /biddee/support/sessions/5/messages')), isNot(contains('after_id')));
      expect(find.text('รอสักครู่นะคะ'), findsOneWidget);
    });
    await _close(tester);
  });

  flowTest(8, 'P15', 'badge แชทบนแถบล่าง (cm-api): นับใหม่เมื่อได้ push chat_message · สำรองทุก 2 นาที (F1 · เดิมทุก 30 วิ)', (tester, path) async {
    _phone(tester);
    _loggedIn('900');
    routes['GET /biddee/support/unread'] = {'unread_count': 0};
    int counts() => calls.where((c) => c.startsWith('GET /biddee/support/unread')).length;

    await path.step('A', 'หน้าแรกนับครั้งแรก แล้วไม่นับซ้ำทุก 30 วิ', () async {
      useFakePermission(AuthorizationStatus.authorized);
      await tester.pumpWidget(const MaterialApp(home: HomeScreen()));
      await settle(tester);
      expect(counts(), 1);
      await tester.pump(const Duration(seconds: 60));
      expect(counts(), 1);
    });
    await path.step('A', 'ได้ push chat_message → นับใหม่ทันที ตัวเลขขึ้นบนแถบล่าง', () async {
      routes['GET /biddee/support/unread'] = {'unread_count': 3};
      PushNotificationService.publish({'type': 'outbid', 'auction_id': '1'});
      await settle(tester);
      expect(counts(), 1, reason: 'push ชนิดอื่นไม่นับใหม่');
      PushNotificationService.publish({'type': 'chat_message', 'session_id': '5'});
      await settle(tester);
      expect(counts(), 2);
      expect(find.descendant(of: find.byType(BottomNavigationBar), matching: find.text('3')), findsOneWidget);
    });
    await path.step('A', 'สำรอง: ครบ 2 นาทีนับใหม่เอง', () async {
      await tester.pump(const Duration(minutes: 2));
      await settle(tester);
      expect(counts(), 3);
    });
    await _close(tester);
  });

  flowTest(8, 'P3', 'ยังไม่มี customer_id → ให้ล็อกอินใหม่', (tester, path) async {
    _phone(tester);
    SharedPreferences.setMockInitialValues({});
    await tester.pumpWidget(const MaterialApp(home: ChatPage()));
    await settle(tester);

    await path.step('ID', 'ไม่มีข้อมูลผู้ใช้ในเครื่อง → ไม่เปิดห้อง ไม่เรียก API', () async {
      expect(calls, isEmpty);
    });
    await path.step('RE', 'แจ้ง ไม่พบข้อมูลผู้ใช้ กรุณาล็อกอินใหม่', () async {
      expect(find.text('ไม่พบข้อมูลผู้ใช้ กรุณาล็อกอินใหม่'), findsOneWidget);
    });
    await _close(tester);
  });

  flowTest(8, 'P4', 'บัญชีรีวิวของ Apple (999) → โหมดสาธิต ไม่เรียก API', (tester, path) async {
    _phone(tester);
    _loggedIn('999');
    await tester.pumpWidget(const MaterialApp(home: ChatPage()));
    await settle(tester);

    await path.step('ID', 'customer_id = 999 (บัญชีรีวิว)', () async {
      expect(find.text('โหมดสาธิต'), findsOneWidget);
    });
    await path.step('DEMO', 'แสดงข้อความตัวอย่าง และไม่เรียก API เลยแม้ผ่านไปเกินรอบดึง 5 วิ', () async {
      expect(find.text('สวัสดีครับ ยินดีต้อนรับสู่ระบบประมูลออนไลน์'), findsOneWidget);
      await tester.pump(const Duration(seconds: 6));
      await settle(tester);
      expect(calls, isEmpty);
    });
    await _close(tester);
  });

  flowTest(8, 'P5', 'แอดมิน: แท็บ Admin → แดชบอร์ด → แชทกับลูกค้า (ดึงเมื่อได้ push สำรองทุก 30 วิ)', (tester, path) async {
    _phone(tester);
    _loggedIn('1', admin: true);
    routes['GET /biddee/admin/technicians'] = [];
    routes['GET /biddee/admin/support/sessions'] = [
      {'id': 5, 'customer_id': 900, 'status': 'waiting', 'customer_phone': '0812345678', 'unread_count': 1}
    ];
    routes['GET /biddee/support/sessions/5/messages'] = {'session': {}, 'messages': [_msg(1, 'customer', 'สอบถามค่ะ')]};
    routes['POST /biddee/support/sessions/5/read'] = {'ok': true};
    routes['GET /biddee/me'] = {'customer_id': 1, 'phone': '0812345678', 'is_admin': true, 'role': 'admin'};

    await path.step('AD', 'แอดมินเห็นแท็บ แอดมิน (แทน แชท) แตะแล้วถามสิทธิ์จากเซิร์ฟเวอร์ (B2) ก่อนเข้าแดชบอร์ด', () async {
      useFakePermission(AuthorizationStatus.authorized);
      await tester.pumpWidget(const MaterialApp(home: HomeScreen()));
      await settle(tester);
      expect(find.text('แชท'), findsNothing);
      expect(calls.any((c) => c.contains('/support/unread')), isFalse, reason: 'แอดมินไม่นับ badge ของลูกค้า');
      await tester.tap(find.text('แอดมิน'));
      await settle(tester);
      expect(calls.any((c) => c.startsWith('GET /biddee/me?')), isTrue, reason: 'ถาม is_admin จากเซิร์ฟเวอร์ก่อนเปิด');
      expect(find.byType(AdminDashboard), findsOneWidget);
      expect(find.byType(BottomNavigationBar), findsOneWidget, reason: 'แดชบอร์ดเป็นแท็บในหน้าแรก แถบล่างยังอยู่');
    });
    await path.step('DASH', 'แดชบอร์ดโหลดห้องที่รอ · ห้องของฉัน แล้วดึงใหม่เมื่อได้ push chat_message (สำรองทุก 30 วิ · เดิมทุก 10 วิ)', () async {
      int waiting() => calls.where((c) => c.contains('status=waiting')).length;
      final first = waiting();
      expect(first, greaterThan(0));
      expect(calls.any((c) => c.contains('mine=1')), isTrue);
      await tester.pump(const Duration(seconds: 10));
      await settle(tester);
      expect(waiting(), first, reason: 'ไม่ดึงทุก 10 วิแล้ว');
      PushNotificationService.publish({'type': 'chat_message', 'session_id': '5'});
      await settle(tester);
      expect(waiting(), first + 1);
      await tester.pump(const Duration(seconds: 30));
      await settle(tester);
      expect(waiting(), first + 2, reason: 'สำรองครบ 30 วิ');
    });
    await _close(tester);
    calls.clear();

    await path.step('ACH', 'หน้าแชทของแอดมิน: โหลดข้อความ · ได้ push chat_message ของห้องนี้ → เห็นข้อความใหม่ของลูกค้าทันที (after_id) · สำรองทุก 30 วิ', () async {
      await tester.pumpWidget(const MaterialApp(home: AdminChatPage(sessionId: 5, adminId: 1, customerName: 'ลูกค้า 0812')));
      await settle(tester);
      expect(find.text('สอบถามค่ะ'), findsOneWidget);
      final loads = calls.where((c) => c.startsWith('GET /biddee/support/sessions/5/messages')).length;
      routes['GET /biddee/support/sessions/5/messages'] = {'session': {}, 'messages': [_msg(2, 'customer', 'ส่งของวันไหนคะ')]};
      await tester.pump(const Duration(seconds: 10));
      await settle(tester);
      expect(calls.where((c) => c.startsWith('GET /biddee/support/sessions/5/messages')).length, loads, reason: 'ไม่ดึงทุก 5 วิแล้ว');
      PushNotificationService.publish({'type': 'chat_message', 'session_id': '5'});
      await settle(tester);
      expect(calls, contains('GET /biddee/support/sessions/5/messages?after_id=1&limit=100'));
      expect(find.text('สอบถามค่ะ'), findsOneWidget);
      expect(find.text('ส่งของวันไหนคะ'), findsOneWidget);
    });
    await _close(tester);
    calls.clear();

    await path.step('ACH', 'ปุ่มปิดห้อง: ยกเลิกไม่ส่งอะไร · ยืนยัน → POST /admin/support/sessions/5/close → หยุดดึงข้อความ กลับหน้ารายการ · เซิร์ฟเวอร์ไม่รับ แสดงข้อความไทยจากเซิร์ฟเวอร์ อยู่หน้าเดิม', () async {
      // เปิดหน้าแชทจากหน้าก่อน เพื่อดูว่าปิดห้องแล้วถอยกลับ
      await tester.pumpWidget(MaterialApp(
        home: Builder(
          builder: (context) => Scaffold(
            body: TextButton(
              onPressed: () => Navigator.push(context,
                  MaterialPageRoute(builder: (_) => const AdminChatPage(sessionId: 5, adminId: 1, customerName: 'ลูกค้า 0812'))),
              child: const Text('รายการห้อง'),
            ),
          ),
        ),
      ));
      await tester.tap(find.text('รายการห้อง'));
      await settle(tester);
      expect(find.byType(AdminChatPage), findsOneWidget);

      await tester.tap(find.byTooltip('ปิดการสนทนา'));
      await settle(tester);
      await tester.tap(find.text('ยกเลิก'));
      await settle(tester);
      expect(calls.any((c) => c.contains('/close')), isFalse);

      routes['POST /biddee/admin/support/sessions/5/close'] =
          const FakeReply(409, {'ok': false, 'error': {'code': 'SESSION_CLOSED', 'message': 'ห้องนี้ปิดไปแล้ว'}});
      await tester.tap(find.byTooltip('ปิดการสนทนา'));
      await settle(tester);
      await tester.tap(find.byKey(const ValueKey('admin_close_session_confirm')));
      await settle(tester);
      expect(find.text('ห้องนี้ปิดไปแล้ว'), findsOneWidget);
      expect(find.byType(AdminChatPage), findsOneWidget);

      routes['POST /biddee/admin/support/sessions/5/close'] = {'id': 5, 'status': 'closed'};
      await tester.tap(find.byTooltip('ปิดการสนทนา'));
      await settle(tester);
      await tester.tap(find.byKey(const ValueKey('admin_close_session_confirm')));
      await settle(tester);
      expect(calls.where((c) => c.startsWith('POST /biddee/admin/support/sessions/5/close')), hasLength(2));
      expect(find.byType(AdminChatPage), findsNothing, reason: 'ปิดสำเร็จกลับหน้ารายการ');
      expect(find.text('ปิดการสนทนาแล้ว'), findsOneWidget);
      final count = calls.length;
      await tester.pump(const Duration(seconds: 6));
      expect(calls.where((c) => c.contains('/messages')).length, calls.sublist(0, count).where((c) => c.contains('/messages')).length,
          reason: 'ปิดห้องแล้วไม่ดึงข้อความต่อ');
    });
    await _close(tester);
  });

  flowTest(8, 'P6', 'ทางเดิม: ไม่มีระบบคูปอง ผู้ใช้และแอดมินไม่เห็นเมนูคูปอง', (tester, path) async {
    _phone(tester);
    CmApi.baseUrl = ''; // หน้าแรกทางเดิม (ERP ปลอม)
    PackageInfo.setMockInitialValues(
        appName: 'e_auction', packageName: 'com.cloudmate.th.e_auction', version: '1.1.1', buildNumber: '24', buildSignature: '');
    useFakePermission(AuthorizationStatus.authorized);
    seedLoggedInUser({'id': '900'});
    final backend = FakeBackend();

    await path.step('COUP', 'ทางเดิม (build สโตร์ตอนนี้): หน้าแรกไม่มีปุ่ม คูปองของฉัน · แดชบอร์ดแอดมินไม่มี จัดการคูปอง', () async {
      await backend.run(() async {
        await tester.pumpWidget(MaterialApp(navigatorKey: navigatorKey, home: const HomeScreen()));
        await settle(tester);
      });
      expect(find.byType(HomeScreen), findsOneWidget);
      expect(find.byTooltip('คูปองของฉัน'), findsNothing);
      expect(find.textContaining('คูปอง'), findsNothing);
      expect(backend.calls.any((c) => c.toLowerCase().contains('coupon')), isFalse);
      await backend.run(() async {
        await tester.pumpWidget(const MaterialApp(home: AdminDashboard()));
        await settle(tester);
      });
      expect(find.byType(AdminDashboard), findsOneWidget);
      expect(find.textContaining('คูปอง'), findsNothing);
    });
    await _close(tester);
  });

  // ── คูปองทาง cm-api (T6) ──

  flowTest(8, 'P7', 'cm-api: ไอคอนคูปองหน้าแรกพร้อมตัวเลข → หน้าคูปองของฉัน 3 แท็บ', (tester, path) async {
    _phone(tester);
    PackageInfo.setMockInitialValues(
        appName: 'e_auction', packageName: 'com.cloudmate.th.e_auction', version: '1.1.1', buildNumber: '24', buildSignature: '');
    useFakePermission(AuthorizationStatus.authorized);
    seedLoggedInUser({'id': '900', 'token_otp': 'cm-api'});
    final backend = FakeBackend()
      ..routes['/core/consents'] = {
        'ok': true,
        'data': [
          for (final doc in ['privacy_policy', 'terms', 'marketing'])
            {'document': doc, 'current_version': '1.0', 'accepted': true, 'needs_action': false},
        ],
      }
      ..routes['/biddee/auctions'] = {'ok': true, 'data': []}
      ..routes['/biddee/coupons'] = {'ok': true, 'data': _coupons};

    await path.step('CICON', 'หน้าแรกมีไอคอน คูปองของฉัน ตัวเลข = คูปองที่ใช้ได้ (2)', () async {
      await backend.run(() async {
        await tester.pumpWidget(MaterialApp(navigatorKey: navigatorKey, home: const HomeScreen()));
        await settle(tester);
      });
      expect(find.byTooltip('คูปองของฉัน'), findsOneWidget);
      expect(find.descendant(of: find.byKey(const ValueKey('coupon-badge')), matching: find.text('2')), findsOneWidget);
    });
    await path.step('CL', 'แตะไอคอน → GET /coupons ครั้งเดียว แท็บ ใช้ได้ (2) · ใช้แล้ว (1) · หมดอายุ (2 รวมยกเลิก)', () async {
      final before = backend.calls.where((c) => c.contains('/biddee/coupons')).length;
      await backend.run(() async {
        await tester.tap(find.byTooltip('คูปองของฉัน'));
        await settle(tester);
      });
      expect(find.byType(MyCouponsPage), findsOneWidget);
      expect(backend.calls.where((c) => c.contains('/biddee/coupons')).length, before + 1);
      expect(find.text('ใช้ได้ (2)'), findsOneWidget);
      expect(find.text('ใช้แล้ว (1)'), findsOneWidget);
      expect(find.text('หมดอายุ (2)'), findsOneWidget);
      expect(find.text('ลด 10%'), findsOneWidget);
      expect(find.text('ลด ฿100'), findsOneWidget);
      expect(backend.calls.any((c) => c.contains('user_id')), isFalse, reason: 'ผู้ใช้มาจาก token');
    });
    await _close(tester);
  });

  flowTest(8, 'P8', 'cm-api: กำลังโหลด → ผิดพลาด + ปุ่มลองใหม่ → ว่าง', (tester, path) async {
    _phone(tester);
    _loggedIn('900');
    gate = Completer<void>();
    routes['GET /biddee/coupons'] = const FakeReply.offline();
    await tester.pumpWidget(const MaterialApp(home: MyCouponsPage()));
    await tester.pump();

    await path.step('CST', 'ระหว่างโหลดแสดงวงกลมหมุน · เน็ตหลุดแสดงข้อความไทยและปุ่มลองใหม่ · ลองใหม่แล้วว่างแสดงข้อความแต่ละแท็บ', () async {
      expect(find.byType(CircularProgressIndicator), findsOneWidget);
      gate!.complete();
      gate = null;
      await settle(tester);
      expect(find.text('โหลดคูปองไม่สำเร็จ'), findsOneWidget);
      expect(find.text('เชื่อมต่ออินเทอร์เน็ตไม่ได้ ตรวจสอบเน็ตแล้วลองใหม่'), findsOneWidget);
      routes['GET /biddee/coupons'] = [];
      await tester.tap(find.text('ลองใหม่'));
      await settle(tester);
      expect(find.text('ยังไม่มีคูปองที่ใช้ได้'), findsOneWidget);
      expect(find.text('ใช้ได้ (0)'), findsOneWidget);
      await tester.tap(find.text('ใช้แล้ว (0)'));
      await settle(tester);
      expect(find.text('ยังไม่เคยใช้คูปอง'), findsOneWidget);
      expect(calls.where((c) => c.startsWith('GET /biddee/coupons')).length, 2);
    });
    await _close(tester);
  });

  flowTest(8, 'P9', 'cm-api: กรอกรหัสโปรโมชัน → รับคูปอง / รหัสผิดแสดงข้อความของเซิร์ฟเวอร์', (tester, path) async {
    _phone(tester);
    _loggedIn('900');
    routes['GET /biddee/coupons'] = [];
    await tester.pumpWidget(const MaterialApp(home: MyCouponsPage()));
    await settle(tester);

    await path.step('CCL', 'ว่าง = เตือนไม่เรียก API · รหัสผิด = ข้อความไทยของเซิร์ฟเวอร์ · ถูก = POST /coupons/claim ส่งแค่รหัส แล้วคูปองขึ้นในแท็บใช้ได้', () async {
      await tester.tap(find.byKey(const ValueKey('coupon-claim-button')));
      await settle(tester);
      expect(find.text('กรอกรหัสโปรโมชันก่อน'), findsOneWidget);
      expect(calls.any((c) => c.contains('/claim')), isFalse);

      routes['POST /biddee/coupons/claim'] = const FakeReply(404,
          {'ok': false, 'error': {'code': 'COUPON_NOT_FOUND', 'message': 'ไม่พบรหัสคูปอง หรือคูปองหมดเขตแล้ว'}});
      await tester.enterText(find.byKey(const ValueKey('coupon-claim-field')), 'WRONG');
      await tester.tap(find.byKey(const ValueKey('coupon-claim-button')));
      await settle(tester);
      expect(find.text('ไม่พบรหัสคูปอง หรือคูปองหมดเขตแล้ว'), findsOneWidget);

      routes['POST /biddee/coupons/claim'] = _coupon('BDPROMO001', 'active', name: 'โปรเปิดตัว');
      routes['GET /biddee/coupons'] = [_coupon('BDPROMO001', 'active', name: 'โปรเปิดตัว')];
      await tester.enterText(find.byKey(const ValueKey('coupon-claim-field')), ' promo10 ');
      await tester.tap(find.byKey(const ValueKey('coupon-claim-button')));
      await settle(tester);
      expect(bodies['POST /biddee/coupons/claim'], {'code': 'promo10'});
      expect(find.text('ได้รับคูปอง "โปรเปิดตัว" แล้ว'), findsOneWidget);
      expect(find.text('ใช้ได้ (1)'), findsOneWidget);
      expect(find.byKey(const ValueKey('coupon-BDPROMO001')), findsOneWidget);
    });
    await _close(tester);
  });

  flowTest(8, 'P10', 'cm-api: รายละเอียด → เลือกประมูลที่ชนะ → quote → ยืนยัน → ใช้แล้ว', (tester, path) async {
    _phone(tester);
    _loggedIn('900');
    routes['GET /biddee/coupons'] = _coupons;
    routes['GET /biddee/coupons/BDAAAA1111'] = _coupon('BDAAAA1111', 'active');
    routes['GET /biddee/me/bids'] = [_bid(410, 'AS01', 'นาฬิกาที่ชนะ', true, 2000), _bid(411, 'AS02', 'พัดลมที่แพ้', false, 900), _bid(412, 'AS01', 'ใช้คูปองไปแล้ว', true, 800)];
    routes['POST /biddee/coupons/BDAAAA1111/quote'] = {'amount': 2000, 'discount': 200, 'total': 1800};
    routes['POST /biddee/coupons/BDAAAA1111/use'] = _coupon('BDAAAA1111', 'used', used: 200, ref: 'auction:410');
    await tester.pumpWidget(const MaterialApp(home: MyCouponsPage()));
    await settle(tester);

    await path.step('CDT', 'แตะคูปอง → GET /coupons/{code} แสดงส่วนลด สูงสุด ขั้นต่ำ วันหมดอายุ และปุ่มใช้', () async {
      await tester.tap(find.byKey(const ValueKey('coupon-BDAAAA1111')));
      await settle(tester);
      expect(find.byType(CouponDetailPage), findsOneWidget);
      expect(calls, contains('GET /biddee/coupons/BDAAAA1111?'));
      expect(find.text('ลดสูงสุด'), findsOneWidget);
      expect(find.text('ใช้ได้ถึง'), findsOneWidget);
      expect(find.byKey(const ValueKey('coupon-use-button')), findsOneWidget);
    });
    await path.step('CW', 'แตะ ใช้กับประมูลที่ชนะ → รายการเฉพาะที่ชนะ ไม่มีที่แพ้ และไม่มีประมูลที่ใช้คูปองใบอื่นไปแล้ว', () async {
      await tester.tap(find.byKey(const ValueKey('coupon-use-button')));
      await settle(tester);
      expect(find.text('เลือกประมูลที่จะใช้คูปอง'), findsOneWidget);
      expect(find.text('นาฬิกาที่ชนะ'), findsOneWidget);
      expect(find.text('พัดลมที่แพ้'), findsNothing);
      expect(find.text('ใช้คูปองไปแล้ว'), findsNothing);
    });
    await path.step('CQ', 'เลือกประมูล → POST quote {amount} → ยืนยันแสดง ยอด ส่วนลด ยอดสุทธิ จากเซิร์ฟเวอร์', () async {
      await tester.tap(find.text('นาฬิกาที่ชนะ'));
      await settle(tester);
      expect(bodies['POST /biddee/coupons/BDAAAA1111/quote'], {'amount': 2000.0});
      expect(find.text('ยืนยันใช้คูปอง'), findsOneWidget);
      expect(find.text('-฿200'), findsOneWidget);
      expect(find.text('฿1,800'), findsOneWidget);
      expect(calls.any((c) => c.contains('/use')), isFalse, reason: 'ยังไม่ตัดคูปองจนกว่าจะยืนยัน');
    });
    await path.step('CU', 'ยืนยัน → POST use {auction_id} → คูปองเป็น ใช้แล้ว · กลับหน้ารายการโหลดใหม่ อยู่ในแท็บใช้แล้ว', () async {
      routes['GET /biddee/coupons'] = [_coupon('BDAAAA1111', 'used', used: 200, ref: 'auction:410')];
      await tester.tap(find.byKey(const ValueKey('coupon-use-confirm')));
      await settle(tester);
      expect(bodies['POST /biddee/coupons/BDAAAA1111/use'], {'auction_id': 410});
      expect(find.text('ใช้คูปองแล้ว ลด ฿200'), findsOneWidget);
      expect(find.byKey(const ValueKey('coupon-use-button')), findsNothing);
      expect(find.text('#410'), findsOneWidget);
      final lists = calls.where((c) => c == 'GET /biddee/coupons?').length;
      await tester.pageBack();
      await settle(tester);
      expect(calls.where((c) => c == 'GET /biddee/coupons?').length, lists + 1);
      expect(find.text('ใช้แล้ว (1)'), findsOneWidget);
    });
    await _close(tester);
  });

  flowTest(8, 'P11', 'cm-api: ใช้ไม่ได้ → ข้อความไทยของเซิร์ฟเวอร์ · ไม่มีประมูลที่ชนะ', (tester, path) async {
    _phone(tester);
    _loggedIn('900');
    routes['GET /biddee/coupons/BDAAAA1111'] = _coupon('BDAAAA1111', 'active');
    routes['GET /biddee/me/bids'] = [_bid(410, 'AS01', 'นาฬิกาที่ชนะ', true, 500)];
    routes['POST /biddee/coupons/BDAAAA1111/quote'] = const FakeReply(422,
        {'ok': false, 'error': {'code': 'COUPON_MIN_PURCHASE', 'message': 'ยอดซื้อไม่ถึงขั้นต่ำ 1,000.00 บาท'}});
    await tester.pumpWidget(const MaterialApp(home: CouponDetailPage(code: 'BDAAAA1111')));
    await settle(tester);

    await path.step('CQ', 'ยอดไม่ถึงขั้นต่ำ: แสดงข้อความของเซิร์ฟเวอร์ ไม่ถามยืนยัน ไม่เรียก use', () async {
      await tester.tap(find.byKey(const ValueKey('coupon-use-button')));
      await settle(tester);
      await tester.tap(find.text('นาฬิกาที่ชนะ'));
      await settle(tester);
      expect(find.text('ยอดซื้อไม่ถึงขั้นต่ำ 1,000.00 บาท'), findsOneWidget);
      expect(find.text('ยืนยันใช้คูปอง'), findsNothing);
      expect(calls.any((c) => c.contains('/use')), isFalse);
    });
    await path.step('CW', 'ยังไม่มีประมูลที่ชนะ: แจ้ง ยังไม่มีประมูลที่ชนะ', () async {
      routes['GET /biddee/me/bids'] = [_bid(411, 'AS02', 'พัดลมที่แพ้', false, 900)];
      await tester.tap(find.byKey(const ValueKey('coupon-use-button')));
      await settle(tester);
      expect(find.text('ยังไม่มีประมูลที่ชนะ'), findsOneWidget);
    });
    await _close(tester);
  });

  flowTest(8, 'P12', 'cm-api: ประวัติการใช้ในแท็บใช้แล้ว', (tester, path) async {
    _phone(tester);
    _loggedIn('900');
    routes['GET /biddee/coupons'] = _coupons;
    routes['GET /biddee/coupons/BDBBBB2222'] = _coupon('BDBBBB2222', 'used', used: 120, ref: 'auction:410');
    await tester.pumpWidget(const MaterialApp(home: MyCouponsPage()));
    await settle(tester);

    await path.step('CH', 'แท็บใช้แล้ว: วันที่ใช้และส่วนลดที่ได้ · รายละเอียดบอกประมูลที่ใช้ ไม่มีปุ่มใช้', () async {
      await tester.tap(find.text('ใช้แล้ว (1)'));
      await settle(tester);
      expect(find.text('ใช้เมื่อ 30/11/2026 · ลด ฿120'), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('coupon-BDBBBB2222')));
      await settle(tester);
      expect(find.text('#410'), findsOneWidget);
      expect(find.text('฿120'), findsOneWidget);
      expect(find.byKey(const ValueKey('coupon-use-button')), findsNothing);
    });
    await _close(tester);
  });

  flowTest(8, 'P13', 'cm-api: แตะ push coupon_received → หน้าคูปองของฉัน', (tester, path) async {
    _phone(tester);
    _loggedIn('900');
    routes['GET /biddee/coupons'] = _coupons;
    await tester.pumpWidget(MaterialApp(navigatorKey: navigatorKey, home: const Scaffold()));

    await path.step('CPUSH', 'push type coupon_received (แอดมินแจกคูปอง) แตะแล้วเปิดหน้าคูปองของฉัน', () async {
      expect(await PushRouter.open({'type': 'coupon_received', 'coupon_code': 'BDAAAA1111'}), isTrue);
      await settle(tester);
      expect(find.byType(MyCouponsPage), findsOneWidget);
      expect(find.text('ใช้ได้ (2)'), findsOneWidget);
    });
    await _close(tester);
  });

  flowTest(8, 'P14', 'cm-api: รายละเอียดคูปองแสดงทันทีจากหน้ารายการ ไม่รอ GET /coupons/{code}', (tester, path) async {
    _phone(tester);
    _loggedIn('900');
    // รายละเอียดจากเซิร์ฟเวอร์ล่ม: ถ้าหน้ารอผลนี้ จะขึ้น โหลดคูปองไม่สำเร็จ
    routes['GET /biddee/coupons/BDAAAA1111'] = const FakeReply(500, {'ok': false});
    routes['GET /biddee/me/bids'] = [_bid(410, 'AS01', 'นาฬิกาที่ชนะ', true, 2000)];
    final fromList = Coupon.fromJson(Map<String, dynamic>.from(_coupon('BDAAAA1111', 'active')));
    await tester.pumpWidget(MaterialApp(home: CouponDetailPage(code: 'BDAAAA1111', initial: fromList)));

    await path.step('CDT', 'เฟรมแรกแสดงข้อมูลจากรายการเลย (ไม่มีวงโหลดกลางจอ) · ดึงฉบับล่าสุดเบื้องหลัง พลาดก็แสดงต่อ · โหลดประมูลที่ชนะไว้ล่วงหน้า', () async {
      expect(find.text('ใช้ได้ถึง'), findsOneWidget);
      expect(find.byKey(const ValueKey('coupon-use-button')), findsOneWidget);
      await settle(tester);
      expect(calls, contains('GET /biddee/coupons/BDAAAA1111?'));
      expect(find.text('โหลดคูปองไม่สำเร็จ'), findsNothing);
      expect(find.text('ใช้ได้ถึง'), findsOneWidget);
      expect(calls.where((c) => c.startsWith('GET /biddee/me/bids')).length, 1, reason: 'เริ่มโหลดพร้อมรายละเอียด');
      await tester.tap(find.byKey(const ValueKey('coupon-use-button')));
      await settle(tester);
      expect(find.text('นาฬิกาที่ชนะ'), findsOneWidget);
      expect(calls.where((c) => c.startsWith('GET /biddee/me/bids')).length, 1, reason: 'ใช้ผลที่โหลดไว้ ไม่ยิงซ้ำ');
    });
    await _close(tester);
  });
}
