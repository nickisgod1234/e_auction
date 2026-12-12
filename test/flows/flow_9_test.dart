// flow test ขั้น 9: เบื้องหลัง · แตะ push แล้วไปหน้าที่เกี่ยวข้อง (T11) · ลงทะเบียนเครื่องกับ cm-api
// · รอบตรวจผลอนุมัติสินค้าทุก 2 นาที (B1 B2 B3) · ทางเดิมของ build สโตร์ (OLD)
// รหัสกล่องตรงกับ flow ขั้น 9 ในแผนภาพ
// S1 S2 S3 S4 เป็นงานตั้งเวลาของ cm-api (biddee:close-auctions / notify-near-expiry) อยู่คนละ repo ตรวจด้วย test ของ cm-api
import 'dart:convert';

import 'package:e_auction/core/api_client.dart';
import 'package:e_auction/core/cm_api.dart';
import 'package:e_auction/core/token_store.dart';
import 'package:e_auction/noti_ios/noti_ios.dart';
import 'package:e_auction/services/product_service.dart';
import 'package:e_auction/services/product_status_notifier.dart';
import 'package:e_auction/services/product_approval_service.dart';
import 'package:e_auction/services/push_router.dart';
import 'package:e_auction/services/notification_inbox_service.dart';
import 'package:e_auction/views/first_page/notification_page/notification_bell.dart';
import 'package:e_auction/views/first_page/notification_page/notification_inbox_page.dart';
import 'package:flutter/material.dart';
import 'package:e_auction/views/config/config_prod.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:intl/intl.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:timezone/data/latest.dart' as tzdata;
import 'package:timezone/timezone.dart';

import 'fakes.dart';
import 'flow_harness.dart';

/// ตัวแจ้งเตือนในเครื่องปลอม: จดว่าแอปสั่งเด้งอะไร
class _Noti extends Fake implements FlutterLocalNotificationsPlugin {
  final shown = <({String? title, String? body, String? payload})>[];

  @override
  Future<void> show(int id, String? title, String? body, NotificationDetails? details, {String? payload}) async =>
      shown.add((title: title, body: body, payload: payload));
}

/// ตัวแจ้งเตือนปลอมของเตือนรายวัน: จดว่าตั้งเวลา/ยกเลิกรหัสไหน
class _Scheduler extends Fake implements FlutterLocalNotificationsPlugin {
  final scheduled = <int>[];
  final cancelled = <int>[];

  // ทำเป็นเครื่อง iOS (resolvePlatformSpecificImplementation ตอบตัว iOS)
  // ชนิดของ type parameter อยู่ในแพ็กเกจที่ไม่ได้ export จึงตอบผ่าน noSuchMethod
  @override
  dynamic noSuchMethod(Invocation invocation) => invocation.memberName == #resolvePlatformSpecificImplementation
      ? IOSFlutterLocalNotificationsPlugin()
      : super.noSuchMethod(invocation);

  @override
  Future<void> cancel(int id, {String? tag}) async => cancelled.add(id);

  @override
  Future<void> zonedSchedule(int id, String? title, String? body, TZDateTime scheduledDate,
          NotificationDetails notificationDetails,
          {required UILocalNotificationDateInterpretation uiLocalNotificationDateInterpretation,
          required AndroidScheduleMode androidScheduleMode,
          String? payload,
          DateTimeComponents? matchDateTimeComponents}) async =>
      scheduled.add(id);
}

String _fmt(DateTime d) => DateFormat('yyyy-MM-dd HH:mm:ss').format(d);

void main() {
  final opened = <String>[];
  setUp(() {
    opened.clear();
    PushRouter.debugOpen = (route, data) => opened.add('$route ${data['auction_id'] ?? data['session_id'] ?? ''}'.trim());
  });
  tearDown(() {
    PushRouter.debugOpen = null;
    CmApi.baseUrl = const String.fromEnvironment('CM_API_BASE');
    ApiClient.instance = ApiClient();
  });

  flowTest(9, 'P0', 'แตะ push ตามประเภท → ไปหน้าที่เกี่ยวข้อง', (tester, path) async {
    await path.step('D2', 'push มี data.type ตามสัญญา cm-api และแนบเป็น payload ของแจ้งเตือนในเครื่อง', () async {
      expect(await PushRouter.openPayload(jsonEncode({'type': 'outbid', 'auction_id': '55'})), isTrue);
      expect(opened.single, 'auction 55');
    });
    await path.step('D3', 'แตะแล้วไป: ประมูล · ผลประมูล · สินค้าของฉัน · แชท · บริการ · ไม่รู้จัก = ไม่ทำอะไร', () async {
      opened.clear();
      for (final t in ['near_expiry', 'won', 'product_approved', 'chat_message', 'technician_message', 'test', 'อื่นๆ']) {
        await PushRouter.open({'type': t, 'auction_id': '7', 'session_id': '3'});
      }
      expect(opened, ['auction 7', 'my_auctions 7', 'my_products 7', 'chat 7', 'service 7']);
      expect(await PushRouter.openPayload('announce_winners'), isFalse, reason: 'payload เดิมของแจ้งเตือนในเครื่องไม่ใช่ JSON');
    });
  });

  flowTest(9, 'P1', 'ทาง cm-api: ลงทะเบียนเครื่องด้วย FCM token', (tester, path) async {
    CmApi.baseUrl = 'http://cm.test/api/v1';
    TokenStore.instance = MemoryTokenStore('T');
    Map<String, dynamic>? sent;
    ApiClient.instance = ApiClient(client: MockClient((req) async {
      expect(req.url.path, '/api/v1/core/devices');
      expect(req.headers['Authorization'], 'Bearer T');
      sent = jsonDecode(req.body) as Map<String, dynamic>;
      return http.Response(jsonEncode({'ok': true, 'data': {'id': 1}}), 201, headers: {'content-type': 'application/json'});
    }));

    await path.step('D1', 'POST /core/devices พร้อม platform และ fcm_token (เดิมไม่เคยส่งขึ้นเซิร์ฟเวอร์)', () async {
      await CmApi.call('POST', '/core/devices', body: {'platform': 'ios', 'fcm_token': 'F1'});
      expect(sent, {'platform': 'ios', 'fcm_token': 'F1'});
    });
  });

  flowTest(9, 'P2', 'ทุก 2 นาที: ถามสินค้าที่รออนุมัติทีละตัว → สถานะเปลี่ยน → แจ้งเตือนในเครื่อง', (tester, path) async {
    seedLoggedInUser({'id': '4321'});
    final calls = <String>[];
    ApiClient.instance = ApiClient(client: FakeBackendClient((method, url, body) {
      calls.add(url);
      final id = Uri.parse(url).queryParameters['id'];
      Map<String, Object> item(int status) =>
          {'status': 'success', 'data': [{'quotation_id': int.parse(id!), 'customer_id': 4321, 'description': 'สินค้า $id', 'status': status}]};
      return switch (id) {
        '601' => FakeReply(200, item(0)), // ยังรออยู่
        '602' => FakeReply(200, item(1)), // อนุมัติแล้ว
        '603' => const FakeReply(500, {'message': 'ล่ม'}), // ดึงไม่ได้รอบนี้
        _ => const FakeReply(404, {}),
      };
    }));
    // สินค้า 3 ชิ้นที่จดไว้ว่ารออนุมัติ (จากตอนลงสินค้า / เปิดหน้าสินค้าของฉัน)
    await ProductStatusNotifier.recordSnapshot([
      for (final id in [601, 602, 603]) ProductQuotation(quotationId: id, status: 0),
    ]);
    final noti = _Noti();
    await ProductStatusNotifier.checkPendingProducts(noti);
    final prefs = await SharedPreferences.getInstance();

    await path.step('B1', 'ถามรายละเอียดทีละตัวด้วย ?id= (ไม่โหลดรายการทั้งก้อน)', () async {
      expect(calls, hasLength(3));
      expect(calls.map((c) => Uri.parse(c).queryParameters['id']), ['601', '602', '603']);
      expect(calls.every((c) => c.contains('flutter_quotation_approval_controller.php')), isTrue);
    });
    await path.step('B2', 'สถานะเปลี่ยนเฉพาะ 602 · ที่ยังรอ (601) และที่ดึงไม่ได้ (603) เก็บไว้ถามรอบหน้า', () async {
      expect(prefs.getStringList('product_status_pending_ids'), ['601', '603']);
      expect(prefs.getInt('product_status_last_602'), 1);
    });
    await path.step('B3', 'เด้งแจ้งเตือนในเครื่องของ 602 ครั้งเดียว พร้อม payload สำหรับแตะไปสินค้าของฉัน', () async {
      expect(noti.shown, hasLength(1));
      expect(noti.shown.single.title, '✅ สินค้าได้รับการอนุมัติ');
      expect(noti.shown.single.payload, 'product_approval_602');
      await ProductStatusNotifier.checkPendingProducts(noti);
      expect(noti.shown, hasLength(1), reason: 'รอบถัดไปไม่เด้งซ้ำ');
    }, note: 'การแตะแจ้งเตือนแล้วเปิด MyProductsPage อยู่ใน closure ของ main.dart เรียกจาก test ไม่ได้ จึงตรวจถึง payload');
  });

  flowTest(9, 'P3', 'ทางเดิม (ไม่มี cm-api): ดึงรายการทุก 30 วิ เตือนใกล้ปิด และสั่งประกาศผู้ชนะ 18.00', (tester, path) async {
    SharedPreferences.setMockInitialValues({});
    final calls = <String>[];
    final now = DateTime.now();
    ApiClient.instance = ApiClient(client: FakeBackendClient((method, url, body) {
      calls.add('$method $url');
      if (url.contains('announce_all_winners')) return const FakeReply(200, {'status': 'success'});
      return FakeReply(200, [
        {
          'quotation_id': '701', 'quotation_more_information_id': '701', 'quotation_type_code': 'AS01', 'short_text': 'นาฬิกาใกล้ปิด',
          'status': '1', 'auction_start_date': _fmt(now.subtract(const Duration(hours: 1))),
          'auction_end_date': _fmt(now.add(const Duration(minutes: 3, seconds: 30))),
        },
      ]);
    }));
    final noti = _Noti();

    await path.step('OLD', 'ดึงรายการทั้งก้อนแล้วเด้ง ใกล้หมดเวลา ของประมูลที่เหลือ ≤ 5 นาที ครั้งเดียว · ตอน 18.00 POST announce_all_winners', () async {
      expect(CmApi.enabled, isFalse);
      final service = ProductService(baseUrl: Config.apiUrlAuction);
      await service.checkAndNotifyNearExpiryAuctions(noti);
      expect(calls.single, allOf(startsWith('GET'), contains('list_quotation_type_auction_price_controller.php')));
      expect(noti.shown.single.title, '⏰ ใกล้หมดเวลาประมูล!');
      expect(noti.shown.single.body, contains('นาฬิกาใกล้ปิด'));
      expect(noti.shown.single.payload, 'near_expiry_auction_701');
      await service.checkAndNotifyNearExpiryAuctions(noti);
      expect(noti.shown, hasLength(1), reason: 'รอบ 30 วิถัดไปไม่เด้งซ้ำ');
      await triggerWinnerAnnouncementInBackground();
      expect(calls.last, allOf(startsWith('POST'), contains('action=announce_all_winners')));
    }, note: 'ตัวตั้งเวลา (Timer 30 วิ / 18.00) อยู่ใน main.dart · ตรวจฟังก์ชันที่ตัวตั้งเวลาเรียก');
  });

  flowTest(9, 'P4', 'เตือนรายวัน 18:00 ในเครื่อง: ทางเดิมตั้งเวลา · ทาง cm-api ไม่ตั้ง และยกเลิกตัวที่ค้างจากแอปรุ่นก่อน', (tester, path) async {
    tzdata.initializeTimeZones();
    await path.step('OLD', 'ทางเดิม: ตั้งเวลาแจ้งเตือนรหัส 2 ทุกวัน 18:00 (payload announce_winners)', () async {
      expect(CmApi.enabled, isFalse);
      final noti = _Scheduler();
      await setupIOSNewAuctionNotification(noti);
      expect(noti.scheduled, [dailyReminderNotificationId]);
      expect(noti.cancelled, isEmpty);
    });
    await path.step('DR', 'ทาง cm-api: แจ้งเตือนมาจากเซิร์ฟเวอร์ แอปไม่ตั้งเตือนรายวันในเครื่อง และยกเลิกรหัส 2 ที่ตั้งค้างไว้', () async {
      CmApi.baseUrl = 'http://cm.test/api/v1';
      final noti = _Scheduler();
      await setupIOSNewAuctionNotification(noti);
      expect(noti.scheduled, isEmpty);
      expect(noti.cancelled, [dailyReminderNotificationId]);
    });
  });

  // ---------- กล่องแจ้งเตือน (5 ธ.ค. 2026 · กล่อง IB IL IR IA IE IX) ----------
  Map<String, Object?> inboxRow(int id, String type, {bool read = false, Map<String, Object?> data = const {}}) => {
        'id': id,
        'type': type,
        'title': 'เรื่อง $id',
        'body': 'รายละเอียด $id',
        'data': data,
        'read': read,
        'read_at': null,
        'created_at': DateTime.now().subtract(const Duration(minutes: 5)).toUtc().toIso8601String(),
      };

  /// cm-api ปลอมของกล่องแจ้งเตือน: จดคำขอ · [rows] ตอบรายการ · [failList] = รายการตอบ 500
  ({List<String> calls, void Function(bool) failList}) inboxBackend(List<Map<String, Object?>> rows) {
    final calls = <String>[];
    var fail = false;
    CmApi.baseUrl = 'http://cm.test/api/v1';
    TokenStore.instance = MemoryTokenStore('T');
    ApiClient.instance = ApiClient(client: MockClient((req) async {
      final path = req.url.path.replaceFirst('/api/v1', '');
      calls.add('${req.method} $path');
      Object? data;
      if (path == '/biddee/notifications/unread') {
        data = {'unread': rows.where((r) => r['read'] != true).length};
      } else if (path == '/biddee/notifications/read-all') {
        final n = rows.where((r) => r['read'] != true).length;
        for (final r in rows) {
          r['read'] = true;
        }
        data = {'updated': n, 'unread': 0};
      } else if (path.endsWith('/read')) {
        final id = int.parse(path.split('/')[3]);
        final r = rows.firstWhere((r) => r['id'] == id)..['read'] = true;
        data = {...r, 'unread': rows.where((r) => r['read'] != true).length};
      } else if (path == '/biddee/notifications') {
        if (fail) {
          return http.Response.bytes(utf8.encode(jsonEncode({'ok': false, 'error': {'code': 'SERVER', 'message': 'ระบบขัดข้อง ลองใหม่'}})), 500,
              headers: {'content-type': 'application/json; charset=utf-8'});
        }
        data = rows;
      }
      return http.Response.bytes(utf8.encode(jsonEncode({'ok': true, 'data': data})), 200,
          headers: {'content-type': 'application/json; charset=utf-8'});
    }));
    return (calls: calls, failList: (v) => fail = v);
  }

  flowTest(9, 'I1', 'กระดิ่งมีตัวเลขยังไม่อ่าน → กล่องแจ้งเตือน → แตะ → อ่านแล้ว + ไปหน้าเดียวกับแตะ push', (tester, path) async {
    final rows = [
      inboxRow(12, 'won', data: {'auction_id': 1000003}),
      inboxRow(11, 'chat_message', data: {'session_id': 7}),
      inboxRow(10, 'product_approved', read: true, data: {'product_id': 55}),
    ];
    final be = inboxBackend(rows);
    await path.step('IB', 'กระดิ่งบนแถบหัวแสดงจำนวนยังไม่อ่าน (2) จาก GET /biddee/notifications/unread', () async {
      await tester.pumpWidget(MaterialApp(home: Scaffold(appBar: AppBar(actions: const [NotificationBell()]))));
      await settle(tester);
      expect(be.calls, contains('GET /biddee/notifications/unread'));
      expect(find.descendant(of: find.byKey(const ValueKey('notification-badge')), matching: find.text('2')), findsOneWidget);
    });
    await path.step('IL', 'แตะกระดิ่ง → รายการใหม่สุดก่อน ยังไม่อ่านมีจุดและตัวหนา', () async {
      await tester.tap(find.byKey(const ValueKey('notification-bell')));
      await settle(tester);
      expect(find.byType(NotificationInboxPage), findsOneWidget);
      expect(find.text('เรื่อง 12'), findsOneWidget);
      expect(find.byKey(const ValueKey('inbox-unread-12')), findsOneWidget);
      expect(find.byKey(const ValueKey('inbox-unread-10')), findsNothing);
      expect(find.textContaining('5 นาทีที่แล้ว'), findsWidgets);
    });
    await path.step('IR', 'แตะรายการ won → POST read · ตัวพาไปหน้าของ push เปิด "ประมูลของฉัน" · ตัวเลขลดเหลือ 1', () async {
      await tester.tap(find.text('เรื่อง 12'));
      await settle(tester);
      expect(be.calls, contains('POST /biddee/notifications/12/read'));
      expect(opened, ['my_auctions 1000003']);
      expect(find.byKey(const ValueKey('inbox-unread-12')), findsNothing);
      expect(NotificationInboxService.unread.value, 1);
      await tester.tap(find.text('เรื่อง 11'));
      await settle(tester);
      expect(opened.last, 'chat 7');
    });
  });

  flowTest(9, 'I2', 'อ่านทั้งหมด → ไม่มีจุด ตัวเลขเป็น 0 · ไม่มีรายการ → สถานะว่าง · ดึงลงรีเฟรช', (tester, path) async {
    final rows = [inboxRow(21, 'outbid', data: {'auction_id': 55}), inboxRow(20, 'promotion')];
    final be = inboxBackend(rows);
    await tester.pumpWidget(const MaterialApp(home: NotificationInboxPage()));
    await settle(tester);
    await path.step('IA', 'กด "อ่านทั้งหมด" → POST read-all · ทุกแถวไม่มีจุด · กระดิ่งเป็น 0', () async {
      await tester.tap(find.byTooltip('อ่านทั้งหมด'));
      await settle(tester);
      expect(be.calls, contains('POST /biddee/notifications/read-all'));
      expect(find.byKey(const ValueKey('inbox-unread-21')), findsNothing);
      expect(find.byKey(const ValueKey('inbox-unread-20')), findsNothing);
      expect(NotificationInboxService.unread.value, 0);
    });
    await path.step('IR', 'แจ้งเตือนข่าวสารที่ไม่มีหน้าให้ไป → แสดงข้อความเต็มในป๊อปอัป', () async {
      await tester.tap(find.text('เรื่อง 20'));
      await settle(tester);
      expect(opened, isEmpty);
      expect(find.text('รายละเอียด 20'), findsWidgets);
      await tester.tap(find.text('ปิด'));
      await settle(tester);
    });
    await path.step('IE', 'ไม่มีรายการ → ดึงลงรีเฟรช → "ยังไม่มีการแจ้งเตือน"', () async {
      rows.clear();
      await tester.fling(find.byType(ListView), const Offset(0, 400), 1000);
      await settle(tester, const Duration(seconds: 3));
      expect(be.calls.where((c) => c == 'GET /biddee/notifications').length, 2);
      expect(find.text('ยังไม่มีการแจ้งเตือน'), findsOneWidget);
    });
  });

  flowTest(9, 'I3', 'โหลดกล่องแจ้งเตือนไม่ได้ → ข้อความไทย + ปุ่มลองใหม่ → ลองใหม่ได้รายการ', (tester, path) async {
    final rows = [inboxRow(31, 'coupon_received', data: {'coupon_code': 'NEW10'})];
    final be = inboxBackend(rows);
    be.failList(true);
    await path.step('IX', 'เซิร์ฟเวอร์ขัดข้อง → ข้อความจากเซิร์ฟเวอร์ + ปุ่มลองใหม่', () async {
      await tester.pumpWidget(const MaterialApp(home: NotificationInboxPage()));
      await settle(tester);
      expect(find.text('ระบบขัดข้อง ลองใหม่'), findsOneWidget);
      expect(find.text('ลองใหม่'), findsOneWidget);
    });
    await path.step('IL', 'กดลองใหม่ → ได้รายการ · แตะคูปอง → หน้าคูปองของฉัน', () async {
      be.failList(false);
      await tester.tap(find.text('ลองใหม่'));
      await settle(tester);
      expect(find.text('เรื่อง 31'), findsOneWidget);
      await tester.tap(find.text('เรื่อง 31'));
      await settle(tester);
      expect(opened, ['coupon']);
    });
  });

  flowTest(9, 'P5', 'push ประเภทใหม่: ผลถูกยกเลิก → ประมูลของฉัน · โปรโมชันที่แนบประมูล → หน้าประมูล', (tester, path) async {
    await path.step('D2', 'result_cancelled ไปประมูลของฉัน · promotion ไม่แนบประมูลไม่ไปไหน', () async {
      expect(await PushRouter.open({'type': 'result_cancelled', 'auction_id': '9'}), isTrue);
      expect(await PushRouter.open({'type': 'promotion', 'auction_id': '77'}), isTrue);
      expect(await PushRouter.open({'type': 'promotion'}), isFalse);
      // แคมเปญจาก cm-api ส่ง type = campaign
      expect(await PushRouter.open({'type': 'campaign', 'auction_id': '77'}), isTrue);
      expect(await PushRouter.open({'type': 'campaign'}), isFalse);
      expect(opened, ['my_auctions 9', 'auction 77', 'auction 77']);
    });
    await path.step('D2', 'คืนผล (result_restored) และผู้ชนะใหม่จากการประกาศผู้เสนอถัดไป (won) → ประมูลของฉัน', () async {
      opened.clear();
      expect(await PushRouter.open({'type': 'result_restored', 'auction_id': '9'}), isTrue);
      expect(await PushRouter.open({'type': 'won', 'auction_id': '10'}), isTrue);
      expect(opened, ['my_auctions 9', 'my_auctions 10']);
    });
  });
}
