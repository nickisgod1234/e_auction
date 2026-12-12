// flow test ขั้น 6: ลงขายสินค้า → อนุมัติ → แจ้งผล → ขึ้นหน้าแรก → ประกาศผู้ชนะ
// รหัสกล่องตรงกับ flow ขั้น 6 ในแผนภาพ
// - S T TY: เปิดหน้าลงสินค้าจริงจากแถบด้านล่าง (ERP ปลอม)
// - F V POST Q3 IMG: ตรวจระดับ service (ตัวเลือกรูป/วันที่ของระบบ ตรวจบนเครื่อง)
// - CWIN: หน้าตรวจสอบผู้ชนะของแอดมินทาง cm-api (เปิดหน้าจริงกับ cm-api ปลอม)
// - P AD AP CH NOTI LIVE WIN: เรียก service จริงที่แอปและหน้าแอดมินใช้ กับ ERP / แชทปลอม (ทางเดิมที่ build สโตร์ใช้)

import 'dart:convert';
import 'dart:io';

import 'package:e_auction/core/api_client.dart';
import 'package:e_auction/core/cm_api.dart';
import 'package:e_auction/core/token_store.dart';
import 'package:e_auction/views/first_page/my_products_page/edit_product_page.dart';
import 'package:e_auction/views/first_page/my_products_page/my_products_page.dart';
import 'package:e_auction/services/add_auction_service/add_auction_service.dart';
import 'package:e_auction/services/approval_chat_notifier.dart';
import 'package:e_auction/services/my_products_service.dart';
import 'package:e_auction/services/product_approval_service.dart';
import 'package:e_auction/services/product_service.dart';
import 'package:e_auction/services/product_status_notifier.dart';
import 'package:e_auction/services/winner_service.dart';
import 'package:e_auction/views/config/config_prod.dart';
import 'package:e_auction/views/first_page/add_auction_page/add_auction_page.dart';
import 'package:e_auction/views/first_page/add_auction_page/widget_add/add_auction_methods.dart';
import 'package:e_auction/views/first_page/admin_dashboard/product_approval_page.dart';
import 'package:e_auction/views/first_page/admin_dashboard/winner_management_page.dart';
import 'package:e_auction/views/first_page/widget_home_cm/bottom_navigation_bar.dart';
import 'package:e_auction/views/first_page/home_screen.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/material.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:intl/intl.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fakes.dart';
import 'flow_harness.dart';

String _fmt(DateTime d) => DateFormat('yyyy-MM-dd HH:mm:ss').format(d);

Map<String, dynamic> _form({String type = 'AS01', Object? inc = 50, int startH = 1, int endH = 5}) {
  final now = DateTime.now();
  return {
    'product_name': 'นาฬิกา',
    'description': 'สภาพดี',
    'starting_price': 1000,
    'min_increment': inc,
    'start_date': _fmt(now.add(Duration(hours: startH))),
    'end_date': _fmt(now.add(Duration(hours: endH))),
    'purchase_order_type_id': '3',
    'quotation_type_code': type,
    if (type == 'AS03') 'max_quantity_available': 10,
  };
}

Map<String, String> _errors(Map<String, dynamic> d) =>
    AddAuctionService.validateAuctionData(d)['errors'] as Map<String, String>;

/// ตัวแจ้งเตือนในเครื่องปลอม: จดว่าแอปสั่งเด้งอะไร (ไม่มีแจ้งเตือนจริงใน flutter test)
class _Noti extends Fake implements FlutterLocalNotificationsPlugin {
  final shown = <({int id, String? title, String? body, String? payload})>[];

  @override
  Future<void> show(int id, String? title, String? body, NotificationDetails? details, {String? payload}) async =>
      shown.add((id: id, title: title, body: body, payload: payload));
}

/// ERP + แชทเดิม (HR-API) ปลอม ของสินค้าชิ้นเดียวที่ผู้ขาย 4321 ลงไว้ · [status] เปลี่ยนเมื่อแอดมินกดอนุมัติ
class _Server {
  int status = 0; // 0 รออนุมัติ · 1 อนุมัติ · 2 ปฏิเสธ
  final calls = <String>[];
  final bodies = <String, Map<String, dynamic>>{};

  Map<String, Object?> _item({bool withOwner = true}) => {
        'quotation_id': 501,
        if (withOwner) 'customer_id': 4321,
        'description': 'นาฬิกาผู้ขาย',
        'status': status,
        'auction_start_date': _fmt(DateTime.now().subtract(const Duration(hours: 1))),
        'auction_end_date': _fmt(DateTime.now().add(const Duration(hours: 5))),
      };

  http.Client client() => FakeBackendClient((method, url, body) {
        calls.add('$method $url');
        if (body.isNotEmpty) bodies[url.split('/').last.split('?').first] = jsonDecode(body) as Map<String, dynamic>;
        final u = Uri.parse(url);
        if (url.contains('flutter_quotation_approval_controller.php')) {
          if (method == 'POST') {
            status = bodies['flutter_quotation_approval_controller.php']!['status'] == 'approved' ? 1 : 2;
            return FakeReply(200, {'status': 'success', 'message': 'บันทึกแล้ว', 'data': []});
          }
          if (u.queryParameters.containsKey('customer_id')) {
            // รายการของผู้ขาย: เซิร์ฟเวอร์ส่งของคนอื่นปนมาด้วย แอปต้องกรองเหลือของตัวเอง
            return FakeReply(200, {'status': 'success', 'data': [_item(), {..._item(), 'quotation_id': 502, 'customer_id': 7777}]});
          }
          if (u.queryParameters.containsKey('id')) return FakeReply(200, {'status': 'success', 'data': [_item()]});
          // หน้าแอดมิน: รายการรวมไม่มี customer_id
          return FakeReply(200, {'status': 'success', 'data': [_item(withOwner: false)]});
        }
        if (url.contains('api/chat/sessions.php')) return FakeReply(200, {'success': true, 'data': {'id': 77, 'customer_id': 4321}});
        if (url.contains('api/chat/messages.php')) return FakeReply(200, {'success': true, 'data': {'id': 1}});
        if (url.contains('announce_winner')) return FakeReply(200, {'status': 'success', 'message': 'ประกาศผู้ชนะแล้ว'});
        if (url.contains('list_quotation_type_auction_price_controller.php')) {
          final now = DateTime.now();
          Map<String, Object> row(String id, int status, Duration start) => {
                'quotation_id': id, 'quotation_more_information_id': id, 'quotation_type_code': 'AS01', 'short_text': 'สินค้า $id',
                'status': '$status',
                'auction_start_date': _fmt(now.add(start)), 'auction_end_date': _fmt(now.add(const Duration(days: 2))),
              };
          return FakeReply(200, [
            row('501', status, const Duration(hours: -1)), // ของผู้ขาย เริ่มแล้ว
            row('503', 1, const Duration(days: 1)), // อนุมัติแล้วแต่ยังไม่ถึงวันเริ่ม
            row('504', 0, const Duration(hours: -1)), // ยังไม่อนุมัติ ต้องไม่ขึ้นหน้าแรก
          ]);
        }
        return FakeReply(200, []);
      });
}

void main() {
  flowTest(6, 'P0', 'AS01: กรอกวันเวลา → ตรวจผ่าน → ส่งพร้อมเวลาและเจ้าของ', (tester, path) async {
    SharedPreferences.setMockInitialValues({'id': '4321'});
    final form = _form();

    await path.step('F', 'กรอกราคา ขั้นต่ำ วันและเวลาเริ่ม/จบ (เวลาไม่ถูกทิ้ง)', () async {
      expect(form['start_date'], matches(RegExp(r' \d\d:\d\d:\d\d$')));
    });
    await path.step('V', 'ตรวจข้อมูลผ่าน', () async {
      expect(_errors(form), isEmpty);
    });
    await path.step('POST', 'ข้อมูลที่ส่ง create_flutter_auction มีวันเวลาเต็ม และ customer_id ของผู้ขาย', () async {
      final data = await AddAuctionService.formatAuctionDataForAPI(form);
      expect(data['end_date'], form['end_date']);
      expect(data['customer_id'], 4321);
      expect(data['min_increment'], 50);
    });
  });

  flowTest(6, 'P1', 'ข้อมูลผิด → กลับไปแก้', (tester, path) async {
    await path.step('V', 'วันจบก่อนวันเริ่ม · วันเริ่มย้อนหลัง · ไม่กรอกขั้นต่ำ → ไม่ผ่าน', () async {
      expect(_errors(_form(startH: 3, endH: 2)), contains('end_date'));
      expect(_errors(_form(startH: -2)), contains('start_date'));
      expect(_errors(_form(inc: '')), contains('min_increment'));
    });
  });

  flowTest(6, 'P2', 'AS03: กรอกจำนวนทั้งหมด ขั้นต่ำบังคับเป็น 1', (tester, path) async {
    SharedPreferences.setMockInitialValues({'id': '4321'});
    await path.step('Q3', 'AS03 ไม่ต้องกรอกขั้นต่ำ ส่งจำนวนทั้งหมด และขั้นต่ำเป็น 1', () async {
      final form = _form(type: 'AS03', inc: 0);
      expect(_errors(form), isEmpty);
      final data = await AddAuctionService.formatAuctionDataForAPI(form);
      expect(data['min_increment'], 1);
      expect(data['max_quantity_available'], 10);
    });
  });

  flowTest(6, 'P3', 'ผู้ขายกด เพิ่มสินค้าประมูล → โหลดประเภท → เลือกประเภท', (tester, path) async {
    seedLoggedInUser({'id': '4321'});
    final backend = FakeBackend()
      ..routes['quotation_type_controller.php'] = [
        {'quotation_type_id': '3', 'quotation_type_code': 'AS01', 'description': 'ประมูล'},
        {'quotation_type_id': '4', 'quotation_type_code': 'AS03', 'description': 'ลดจำนวน'},
        {'quotation_type_id': '9', 'quotation_type_code': 'QT01', 'description': 'ใบเสนอราคาทั่วไป'},
      ];
    ApiClient.instance = ApiClient(client: backend.client());
    addTearDown(() => ApiClient.instance = ApiClient());
    tester.view.physicalSize = const Size(1290, 2796);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    final original = FlutterError.onError;
    FlutterError.onError = (d) {
      if (d.exceptionAsString().contains('overflowed')) return; // ฟอนต์ทดสอบกว้างกว่าฟอนต์จริง
      original?.call(d);
    };

    // ช่องเลือกประเภท = dropdown ที่มีรายการ id ของประเภทประมูล
    final typeDropdown = find.byWidgetPredicate(
        (w) => w is DropdownButton<String> && (w.items?.any((i) => i.value == '4') ?? false));

    await path.step('S', 'แตะ ลงขาย ที่แถบด้านล่างของหน้าแรก → ฟอร์มลงสินค้าเป็นแท็บในหน้าแรก (แถบล่างยังอยู่ ไม่มีปุ่มย้อนกลับ)', () async {
      useFakePermission(AuthorizationStatus.authorized);
      await backend.run(() async {
        await tester.pumpWidget(const MaterialApp(home: HomeScreen()));
        await settle(tester);
        await tester.tap(find.descendant(of: find.byType(BottomNavigationBar), matching: find.text('ลงขาย')));
        await settle(tester);
      });
      expect(find.byType(AddAuctionPage), findsOneWidget);
      expect(find.byType(BottomNavigationBar), findsOneWidget, reason: 'แถบล่างต้องยังอยู่');
      expect(find.byType(BackButton), findsNothing, reason: 'เป็นแท็บ ไม่ใช่หน้าใหม่');
    });
    await path.step('T', 'โหลดประเภทจาก quotation_type_controller · เหลือเฉพาะประเภทประมูล (รหัสขึ้นต้น A)', () async {
      expect(backend.calls.where((c) => c.contains('quotation_type_controller.php')), hasLength(1));
      await backend.run(() async {
        expect(find.text('เลือกประเภทสินค้า'), findsOneWidget);
        await tester.ensureVisible(typeDropdown);
        await tester.pump();
        await tester.tap(typeDropdown);
        await settle(tester);
      });
      expect(find.text('AS01 - ประมูลแบบทั่วไป(ได้ราคาสูงสุดเป็นผู้ชนะ)'), findsWidgets);
      expect(find.text('AS03 - ประมูลแบบลดตามจำนวนของสินค้า'), findsWidgets);
      expect(find.textContaining('QT01'), findsNothing);
    });
    await path.step('TY', 'เลือก AS03 → ฟอร์มเปลี่ยนเป็นขายแบบเหมา (จำนวน) · เลือก AS01 → ฟอร์มราคา + ขั้นต่ำ · ทั้งสองฟอร์มและป๊อปอัปยืนยันบอกว่าราคาไม่รวมค่าขนส่ง', () async {
      await backend.run(() async {
        await tester.tap(find.text('AS03 - ประมูลแบบลดตามจำนวนของสินค้า').last);
        await settle(tester);
      });
      expect(find.text('การขายสินค้าแบบเหมา'), findsOneWidget);
      expect(find.text('ข้อมูลราคา'), findsNothing);
      // N2: ผู้ขายเห็นว่าราคาไม่รวมค่าขนส่ง ทั้งฟอร์มขายแบบเหมา
      expect(find.textContaining('ราคาสินค้าไม่รวมค่าขนส่ง', findRichText: true), findsOneWidget);
      await backend.run(() async {
        await tester.tap(typeDropdown);
        await settle(tester);
        await tester.tap(find.text('AS01 - ประมูลแบบทั่วไป(ได้ราคาสูงสุดเป็นผู้ชนะ)').last);
        await settle(tester);
      });
      expect(find.text('ข้อมูลราคา'), findsOneWidget);
      expect(find.text('การขายสินค้าแบบเหมา'), findsNothing);
      // N2: และฟอร์มราคา (ใต้ช่องราคาเริ่มต้น)
      expect(find.textContaining('ราคาสินค้าไม่รวมค่าขนส่ง', findRichText: true), findsOneWidget);
      // ป๊อปอัปยืนยันก่อนลงขายย้ำข้อความเดียวกัน (กดยกเลิก ไม่ส่งจริง)
      final ctx = tester.element(find.byType(AddAuctionPage));
      final confirm = AddAuctionMethods.showConfirmationDialog(ctx);
      await tester.pumpAndSettle();
      expect(find.descendant(of: find.byType(AlertDialog), matching: find.textContaining('ราคาสินค้าไม่รวมค่าขนส่ง')),
          findsOneWidget);
      await tester.tap(find.text('ยกเลิก'));
      await tester.pumpAndSettle();
      expect(await confirm, isFalse);
    });
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 35));
    FlutterError.onError = original;
  });

  flowTest(6, 'P4', 'ใส่รูปไม่เกิน 5 รูป → ส่งรูปไปพร้อมข้อมูล', (tester, path) async {
    final sent = <String>[];
    ApiClient.instance = ApiClient(client: MockClient((req) async {
      sent.add(latin1.decode(req.bodyBytes));
      return http.Response(jsonEncode({'status': 'success', 'data': {'quotation_id': 501}}), 201,
          headers: {'content-type': 'application/json'});
    }));
    addTearDown(() => ApiClient.instance = ApiClient());

    await path.step('IMG', 'เกิน 5 รูปไม่ส่ง · 2 รูปส่งเป็น images[] พร้อม data', () async {
      await tester.runAsync(() async {
        final dir = Directory.systemTemp.createTempSync('flow6_img');
        addTearDown(() => dir.deleteSync(recursive: true));
        final files = [for (var i = 0; i < 6; i++) File('${dir.path}/p$i.jpg')..writeAsBytesSync([0xFF, 0xD8, i])];
        await expectLater(AddAuctionService.saveAuction(auctionData: {'product_name': 'นาฬิกา'}, imageFiles: files),
            throwsA(predicate((e) => '$e'.contains('5'))));
        expect(sent, isEmpty, reason: 'เกิน 5 รูปต้องไม่ยิงคำขอ');
        final r = await AddAuctionService.saveAuction(auctionData: {'product_name': 'นาฬิกา'}, imageFiles: files.take(2).toList());
        expect(r['status'], 'success');
      });
      expect(sent, hasLength(1));
      expect('name="images[]"'.allMatches(sent.single), hasLength(2));
      expect(sent.single, contains('name="data"'));
      expect(sent.single, contains('filename="p1.jpg"'));
    });
  });

  flowTest(6, 'P5', 'หลังส่ง: รออนุมัติ → แอดมินอนุมัติ → แชทแจ้งเจ้าของ → เครื่องผู้ขายแจ้งเตือน → ขึ้นหน้าแรก → ประกาศผู้ชนะ',
      (tester, path) async {
    seedLoggedInUser({'id': '4321'});
    final server = _Server();
    ApiClient.instance = ApiClient(client: server.client());
    addTearDown(() => ApiClient.instance = ApiClient());
    final noti = _Noti();
    late ProductQuotation pending;

    await path.step('P', 'สินค้าของฉัน: ขึ้นเฉพาะของผู้ขายคนนี้ สถานะ รออนุมัติ (และจดไว้ให้ตัวเฝ้าผลอนุมัติ)', () async {
      final mine = await MyProductsService.getMyProducts();
      expect(mine.map((p) => p.quotationId), [501]);
      expect(mine.single.statusText, 'รออนุมัติ');
      expect(server.calls.first, contains('customer_id=4321'));
      await ProductStatusNotifier.discoverPendingProducts(force: true);
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getStringList('product_status_pending_ids'), ['501']);
    });
    await path.step('AD', 'หน้าอนุมัติของแอดมิน: เห็นรายการรออนุมัติ', () async {
      final r = await ProductApprovalService.defaultInstance().getPendingProducts(status: '0');
      expect(r.status, 'success');
      pending = r.data.single;
      expect(pending.quotationId, 501);
      expect(pending.customerId, isNull, reason: 'รายการรวมไม่มีรหัสเจ้าของ (ต้องดึงจากรายละเอียดตอนแจ้งแชท)');
      expect(server.calls.last, contains('status=0'));
    });
    await path.step('AP', 'กดอนุมัติ: POST approval controller พร้อม quotation_id สถานะ และเหตุผล', () async {
      final r = await ProductApprovalService.defaultInstance()
          .approveProduct(quotationId: 501, status: 'approved', comment: 'เรียบร้อย');
      expect(r.status, 'success');
      expect(server.bodies['flutter_quotation_approval_controller.php'],
          {'quotation_id': 501, 'status': 'approved', 'comment': 'เรียบร้อย'});
    });
    await path.step('CH', 'ส่งข้อความแชทหาเจ้าของ: หาเจ้าของจากรายละเอียด แล้วส่งผลในห้องของเจ้าของ', () async {
      final r = await ApprovalChatNotifier()
          .notifyOwner(product: pending, status: 'approved', adminUserId: 1, comment: 'เรียบร้อย');
      expect(r.success, isTrue);
      expect(server.calls.any((c) => c.contains('flutter_quotation_approval_controller.php?id=501')), isTrue);
      expect(server.bodies['sessions.php'], {'customer_id': 4321});
      final msg = server.bodies['messages.php']!;
      expect(msg['session_id'], 77);
      expect(msg['sender_type'], 'admin');
      expect(msg['message'], contains('สถานะ: อนุมัติแล้ว'));
      expect(msg['message'], contains('หมายเหตุจากเจ้าหน้าที่: เรียบร้อย'));
    }, note: 'ตรวจทางเดิม (HR-API) · ทาง cm-api createOrGetSession ใช้ห้องของผู้ที่ถือ token (แอดมิน) ข้อความจึงไม่ถึงเจ้าของ');
    await path.step('NOTI', 'รอบตรวจผลอนุมัติของเครื่องผู้ขาย: เห็นสถานะเปลี่ยน → เด้ง ผ่านการอนุมัติ ครั้งเดียว', () async {
      await ProductStatusNotifier.checkPendingProducts(noti);
      expect(noti.shown, hasLength(1));
      expect(noti.shown.single.title, '✅ สินค้าได้รับการอนุมัติ');
      expect(noti.shown.single.body, contains('นาฬิกาผู้ขาย'));
      expect(noti.shown.single.payload, 'product_approval_501');
      await ProductStatusNotifier.checkPendingProducts(noti);
      expect(noti.shown, hasLength(1), reason: 'แจ้งแล้วต้องเลิกเฝ้า ไม่เด้งซ้ำ');
    });
    await path.step('LIVE', 'อนุมัติแล้ว: หน้าแรกแสดงตามวันเริ่ม (เริ่มแล้ว = กำลังประมูล · ยังไม่ถึง = กำลังจะมาถึง · ยังไม่อนุมัติ = ไม่แสดง)', () async {
      final feed = await ProductService(baseUrl: Config.apiUrlAuction).getAuctionFeed();
      expect(feed!.current.map((p) => p['quotation_more_information_id']), ['501']);
      expect(feed.upcoming.map((p) => p['quotation_more_information_id']), ['503']);
    });
    await path.step('WIN', 'แอดมินประกาศผู้ชนะ: POST announce_winner ของประมูลนี้', () async {
      final r = await WinnerService.announceWinner('501', '1');
      expect(r['status'], 'success');
      expect(server.calls.last, allOf(startsWith('POST'), contains('id=501'), contains('action=announce_winner')));
      expect(server.bodies['list_quotation_type_auction_price_controller.php'], {'user_id': 1});
    });
  });

  flowTest(6, 'P6', 'แอดมินปฏิเสธพร้อมเหตุผล → แชทบอกเหตุผล → เครื่องผู้ขายแจ้ง ไม่ผ่าน', (tester, path) async {
    seedLoggedInUser({'id': '4321'});
    final server = _Server();
    ApiClient.instance = ApiClient(client: server.client());
    addTearDown(() => ApiClient.instance = ApiClient());
    final noti = _Noti();
    await ProductStatusNotifier.discoverPendingProducts(force: true);
    final pending = (await ProductApprovalService.defaultInstance().getPendingProducts()).data.single;

    await path.step('AP', 'กดปฏิเสธพร้อมเหตุผล', () async {
      await ProductApprovalService.defaultInstance().approveProduct(quotationId: 501, status: 'rejected', comment: 'รูปไม่ชัด');
      expect(server.bodies['flutter_quotation_approval_controller.php']!['status'], 'rejected');
      expect(server.status, 2);
    });
    await path.step('CH', 'ข้อความแชทบอกว่าไม่ผ่านและเหตุผล', () async {
      await ApprovalChatNotifier().notifyOwner(product: pending, status: 'rejected', adminUserId: 1, comment: 'รูปไม่ชัด');
      expect(server.bodies['messages.php']!['message'],
          allOf(contains('สถานะ: ไม่ผ่านการอนุมัติ'), contains('หมายเหตุจากเจ้าหน้าที่: รูปไม่ชัด')));
    });
    await path.step('NOTI', 'เครื่องผู้ขายเด้ง ไม่ผ่านการอนุมัติ', () async {
      await ProductStatusNotifier.checkPendingProducts(noti);
      expect(noti.shown.single.title, '❌ สินค้าไม่ผ่านการอนุมัติ');
    });
  });

  // ---------- ทาง cm-api (CmApi.enabled) ----------

  flowTest(6, 'C0', 'ทาง cm-api: ลงขาย → POST /biddee/products ผู้ขายจาก token ไม่ส่ง vendor_id', (tester, path) async {
    final cm = _CmServer();
    cm.install();
    SharedPreferences.setMockInitialValues({'id': '4321'});
    await path.step('CPOST', 'multipart: type title start_price step starts_at ends_at images[] · ไม่มี customer_id vendor_id created_by data', () async {
      await tester.runAsync(() async {
        final dir = Directory.systemTemp.createTempSync('flow6_cm');
        addTearDown(() => dir.deleteSync(recursive: true));
        final files = [for (var i = 0; i < 2; i++) File('${dir.path}/c$i.jpg')..writeAsBytesSync([0xFF, 0xD8, i])];
        final data = await AddAuctionService.formatAuctionDataForAPI(_form());
        final r = await AddAuctionService.saveAuction(auctionData: data, imageFiles: files);
        expect(r['status'], 'success');
      });
      final req = cm.requests.single;
      expect((req.method, req.path, req.auth), ('POST', '/api/v1/biddee/products', 'Bearer T'));
      expect(req.body, contains('name="type"\r\n\r\nAS01'));
      expect(req.body, contains('name="title"\r\n\r\n${latin1.decode(utf8.encode('นาฬิกา'))}'));
      expect(req.body, contains('name="start_price"\r\n\r\n1000'));
      expect(req.body, contains('name="step"\r\n\r\n50'));
      expect('name="images[]"'.allMatches(req.body), hasLength(2));
      for (final banned in ['customer_id', 'vendor_id', 'created_by', 'name="data"']) {
        expect(req.body, isNot(contains(banned)), reason: 'ผู้ขายมาจาก token (T10)');
      }
    });
  });

  flowTest(6, 'C1', 'ทาง cm-api: สินค้าของฉัน → ปุ่มแก้/ยกเลิกตามกติกา → แก้ไข → ยกเลิก', (tester, path) async {
    final cm = _CmServer();
    cm.install();
    seedLoggedInUser({'id': '4321'});
    tester.view.physicalSize = const Size(1290, 2796);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    final original = FlutterError.onError;
    FlutterError.onError = (d) {
      if (d.exceptionAsString().contains('overflowed')) return;
      original?.call(d);
    };
    addTearDown(() => FlutterError.onError = original);

    await path.step('MP', 'GET /biddee/me/products ด้วย token (ไม่ส่ง customer_id) · แสดงทุกสถานะ', () async {
      await tester.pumpWidget(const MaterialApp(home: MyProductsPage()));
      await settle(tester);
      expect(cm.requests.first.path, '/api/v1/biddee/me/products');
      expect(cm.requests.first.query, isNot(contains('customer_id')));
      expect(find.text('สินค้ารอตรวจ'), findsOneWidget);
      // แท็บแสดงชื่อและจำนวนแยกบรรทัด (จำนวนไม่ถูกตัดเมื่อชื่อยาว · รายงานไล่ใช้แอปข้อ 5)
      expect(
          find.descendant(of: find.byKey(const ValueKey('tab_ทั้งหมด')), matching: find.text('3')), findsOneWidget);
    });
    await path.step('BTN', 'ปุ่มแสดงเฉพาะเมื่อทำได้: รออนุมัติไม่มีผู้เสนอ = แก้+ยกเลิก · อนุมัติแล้วเริ่มแล้ว = ยกเลิก + เหตุผล', () async {
      expect(find.byKey(const ValueKey('edit_701')), findsOneWidget);
      expect(find.byKey(const ValueKey('cancel_701')), findsOneWidget);
      expect(find.byKey(const ValueKey('edit_702')), findsNothing);
      expect(find.byKey(const ValueKey('cancel_702')), findsOneWidget);
      expect(find.text('ประมูลเริ่มแล้ว แก้ไขไม่ได้ ยกเลิกได้ถ้ายังไม่มีผู้เสนอราคา'), findsOneWidget);
    });
    await path.step('LCK', 'มีผู้เสนอแล้ว: ไม่มีปุ่มแก้/ยกเลิก บอกเหตุผลภาษาไทย (409 จากเซิร์ฟเวอร์ตรวจในกล่อง ED)', () async {
      await tester.scrollUntilVisible(find.byKey(const ValueKey('lock_reason_703')), 300,
          scrollable: find.byType(Scrollable).last);
      await settle(tester);
      expect(find.byKey(const ValueKey('edit_703')), findsNothing);
      expect(find.byKey(const ValueKey('cancel_703')), findsNothing);
      expect(find.text('มีผู้เสนอราคาหรือจองแล้ว แก้ไขหรือยกเลิกไม่ได้ กรุณาติดต่อเจ้าหน้าที่'), findsOneWidget);
    });
    await path.step('ED', 'แก้ไข: เปลี่ยนชื่อ → ยืนยัน (บอกว่ากลับไปรออนุมัติ) → POST /biddee/products/701 ส่งเฉพาะชื่อ · มีคนเสนอราคาระหว่างแก้ = ข้อความไทยจากเซิร์ฟเวอร์', () async {
      await tester.scrollUntilVisible(find.byKey(const ValueKey('edit_701')), -300,
          scrollable: find.byType(Scrollable).last);
      await settle(tester);
      await tester.tap(find.byKey(const ValueKey('edit_701')));
      await settle(tester);
      expect(find.byType(EditProductPage), findsOneWidget);
      // ครั้งแรก: เซิร์ฟเวอร์ตอบ 409 มีผู้เสนอราคาแล้ว
      cm.editConflict = true;
      await tester.enterText(find.byKey(const Key('edit_title')), 'นาฬิกาแก้ชื่อ');
      await tester.scrollUntilVisible(find.byKey(const Key('edit_save')), 300,
          scrollable: find.descendant(of: find.byType(EditProductPage), matching: find.byType(Scrollable)).first);
      await settle(tester);
      await tester.tap(find.byKey(const Key('edit_save')));
      await settle(tester);
      expect(find.textContaining('กลับไปรอเจ้าหน้าที่อนุมัติใหม่'), findsOneWidget);
      await tester.runAsync(() async {
        await tester.tap(find.text('บันทึก'));
        await Future<void>.delayed(const Duration(milliseconds: 100));
      });
      await settle(tester);
      expect(find.text('มีผู้เสนอราคาหรือจองแล้ว แก้ไขหรือยกเลิกไม่ได้ กรุณาติดต่อเจ้าหน้าที่'), findsOneWidget);
      expect(find.byType(EditProductPage), findsOneWidget, reason: 'แก้ไม่ได้ยังอยู่หน้าเดิม');
      // ครั้งที่สอง: สำเร็จ กลับหน้าสินค้าของฉัน
      cm.editConflict = false;
      final sentBefore = cm.requests.length;
      // รอ snackbar ข้อความผิดหายก่อน (บังปุ่มบันทึกที่อยู่ล่างจอ)
      await tester.pump(const Duration(seconds: 5));
      await settle(tester);
      await tester.tap(find.byKey(const Key('edit_save')));
      await settle(tester);
      await tester.runAsync(() async {
        await tester.tap(find.text('บันทึก'));
        await Future<void>.delayed(const Duration(milliseconds: 100));
      });
      await settle(tester);
      for (var i = 0; i < 20 && find.byType(EditProductPage).evaluate().isNotEmpty; i++) {
        await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
        await tester.pump(const Duration(milliseconds: 100));
      }
      await settle(tester);
      expect(cm.requests.length, greaterThan(sentBefore));
      final edit = cm.requests.lastWhere((r) => r.method == 'POST' && r.path == '/api/v1/biddee/products/701');
      expect(edit.body, contains('name="title"'));
      for (final unchanged in ['start_price', 'starts_at', 'ends_at', 'keep_images', 'step']) {
        expect(edit.body, isNot(contains('name="$unchanged')), reason: 'ส่งเฉพาะช่องที่แก้');
      }
      expect(find.byType(EditProductPage), findsNothing);
      expect(find.textContaining('รอเจ้าหน้าที่อนุมัติใหม่'), findsOneWidget);
    });
    await path.step('CX', 'ยกเลิกการขาย: ยืนยัน → DELETE /biddee/products/702 → โหลดรายการใหม่', () async {
      final before = cm.requests.where((r) => r.path == '/api/v1/biddee/me/products').length;
      await tester.scrollUntilVisible(find.byKey(const ValueKey('cancel_702')), 200,
          scrollable: find.byType(Scrollable).last);
      await settle(tester);
      await tester.tap(find.byKey(const ValueKey('cancel_702')));
      await settle(tester);
      expect(find.text('ยกเลิกการขายสินค้านี้?'), findsOneWidget);
      await tester.tap(find.text('ยืนยันยกเลิก'));
      await settle(tester);
      expect(cm.requests.any((r) => r.method == 'DELETE' && r.path == '/api/v1/biddee/products/702'), isTrue);
      expect(cm.requests.where((r) => r.path == '/api/v1/biddee/me/products').length, before + 1);
    });
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 5));
  });

  flowTest(6, 'C2', 'ทาง cm-api: แอดมินอนุมัติ → เซิร์ฟเวอร์แจ้งผู้ขายเอง (แอปไม่ส่งแชท) → ส่ง ERP ผ่าน cm-api → ผู้ชนะประกาศอัตโนมัติ', (tester, path) async {
    final cm = _CmServer();
    cm.install();
    seedLoggedInUser({'id': '1', 'is_admin': true});
    final service = ProductApprovalService.defaultInstance();
    late ProductQuotation pending;

    await path.step('CAD', 'หน้าอนุมัติ: GET /biddee/admin/products?status=pending ด้วย token · มีเบอร์ผู้ขายจากเซิร์ฟเวอร์', () async {
      final r = await service.getPendingProducts(status: '0');
      expect(r.status, 'success');
      pending = r.data.single;
      expect(pending.quotationId, 701);
      expect(pending.phone, '0811111111');
      final req = cm.requests.single;
      expect(req.path, '/api/v1/biddee/admin/products');
      expect(req.query, contains('status=pending'));
      expect(req.auth, 'Bearer T');
    });
    await path.step('CAP', 'อนุมัติ: POST /admin/products/701/review {decision} ไม่ส่งข้อความสำเร็จรูป · ไม่มีคำขอแชทจากแอป (เซิร์ฟเวอร์ส่งเข้าห้องผู้ขายเอง · T12)', () async {
      final r = await service.approveProduct(quotationId: 701, status: 'approved', comment: 'อนุมัติโดย admin');
      expect(r.status, 'success');
      final req = cm.requests.last;
      expect(req.path, '/api/v1/biddee/admin/products/701/review');
      expect(_json(req.body), {'decision': 'approved'});
      expect(cm.requests.any((x) => x.path.contains('support') || x.path.contains('chat')), isFalse);
      // ปฏิเสธต้องมีเหตุผล ส่งไปด้วย
      await service.approveProduct(quotationId: 701, status: 'rejected', comment: 'รูปไม่ชัด');
      expect(_json(cm.requests.last.body), {'decision': 'rejected', 'comment': 'รูปไม่ชัด'});
    });
    await path.step('CERP', 'ส่งเข้า ERP: POST /admin/products/701/erp {vendor_id vendor_name vendor_sequence} ไม่เดา URL ของ ERP', () async {
      final r = await service.submitItemsToErp(items: [
        {'material_code': 'MAT-00701', 'vendor_id': 'V01', 'vendor_name': 'ร้านทดสอบ', 'vendor_sequence': '1'},
      ]);
      expect(r.success, isTrue);
      expect(r.message, contains('MAT-00701'));
      final req = cm.requests.last;
      expect(req.path, '/api/v1/biddee/admin/products/701/erp');
      expect(_json(req.body), {'vendor_id': 'V01', 'vendor_name': 'ร้านทดสอบ', 'vendor_sequence': '1'});
      expect(cm.requests.any((x) => x.path.contains('material_master_controller')), isFalse);
    });
    await path.step('AUTO', 'ผู้ชนะ: ทาง cm-api เซิร์ฟเวอร์ประกาศเองเมื่อหมดเวลา · แอปไม่ยิง announce_winner เดิม (ที่เขียนทับ customer_id)', () async {
      final count = cm.requests.length;
      final r = await WinnerService.triggerAnnounceWinner('701', '1');
      expect(r['status'], 'error');
      expect(r['message'], contains('อัตโนมัติ'));
      expect(await WinnerService.announceWinner('701', '1'), r);
      expect(cm.requests.length, count, reason: 'ไม่มีคำขอออกไป');
    });
  });

  flowTest(6, 'C5', 'ทาง cm-api: แอดมินกดอนุมัติ/ปฏิเสธจากหน้ารายละเอียดสินค้า → ส่งผลจริง → โหลดรายการใหม่', (tester, path) async {
    final cm = _CmServer();
    cm.install();
    seedLoggedInUser({'id': '1', 'is_admin': true});
    tester.view.physicalSize = const Size(1290, 2796);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);

    int listCalls() => cm.requests.where((r) => r.path == '/api/v1/biddee/admin/products').length;
    Future<void> openDetail() async {
      await tester.tap(find.text('ดูรายละเอียด'));
      await settle(tester);
      expect(find.text('รายละเอียดสินค้า'), findsOneWidget);
    }

    await tester.pumpWidget(const MaterialApp(home: ProductApprovalPage()));
    await settle(tester);

    await path.step('CAP', 'ปฏิเสธจากหน้ารายละเอียด: ไม่ใส่เหตุผลส่งไม่ได้ · ใส่แล้ว POST /admin/products/701/review {rejected, comment} แล้วโหลดรายการใหม่ (เดิมกล่องปิดเฉยๆ ไม่ส่งอะไร)', () async {
      final before = listCalls();
      await openDetail();
      await tester.tap(find.byKey(const ValueKey('detail_reject')));
      await settle(tester);
      await tester.tap(find.byKey(const ValueKey('detail_decision_confirm')));
      await settle(tester);
      expect(find.text('กรุณาใส่เหตุผลที่ปฏิเสธ'), findsOneWidget);
      expect(cm.requests.any((r) => r.path.endsWith('/review')), isFalse);
      await tester.enterText(find.byKey(const ValueKey('detail_decision_comment')), 'รูปไม่ชัด');
      await tester.tap(find.byKey(const ValueKey('detail_decision_confirm')));
      await settle(tester);
      final review = cm.requests.lastWhere((r) => r.path.endsWith('/review'));
      expect(review.method, 'POST');
      expect(review.path, '/api/v1/biddee/admin/products/701/review');
      expect(_json(review.body), {'decision': 'rejected', 'comment': 'รูปไม่ชัด'});
      expect(find.text('รายละเอียดสินค้า'), findsNothing);
      expect(listCalls(), greaterThan(before), reason: 'โหลดรายการใหม่หลังบันทึกผล');
    });
    await path.step('CAP', 'อนุมัติจากหน้ารายละเอียด: POST review {approved} ไม่บังคับหมายเหตุ แล้วโหลดรายการใหม่', () async {
      final before = listCalls();
      await openDetail();
      await tester.tap(find.byKey(const ValueKey('detail_approve')));
      await settle(tester);
      await tester.tap(find.byKey(const ValueKey('detail_decision_confirm')));
      await settle(tester);
      final review = cm.requests.lastWhere((r) => r.path.endsWith('/review'));
      expect(_json(review.body), {'decision': 'approved'}, reason: 'หมายเหตุว่าง แอปไม่ส่งข้อความสำเร็จรูป');
      expect(listCalls(), greaterThan(before));
    });
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 5));
  });

  flowTest(6, 'C3', 'ทาง cm-api: แตะแท็บ Admin → ถามสิทธิ์จากเซิร์ฟเวอร์ก่อน (B2)', (tester, path) async {
    final cm = _CmServer()..isAdmin = false;
    cm.install();
    seedLoggedInUser({'id': '1', 'is_admin': true}); // ค่าในเครื่องยังบอกว่าเป็นแอดมิน
    tester.view.physicalSize = const Size(1290, 2796);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);

    await path.step('ADMQ', 'ค่าในเครื่องบอกแอดมิน แต่ GET /biddee/me ตอบ is_admin=false → ไม่เปิดหน้าแอดมิน บอกว่าไม่มีสิทธิ์ และแท็บกลับเป็นแชท', () async {
      await tester.pumpWidget(MaterialApp(
          home: Scaffold(bottomNavigationBar: CustomBottomNavigationBar(currentIndex: 0, onItemTapped: (_) {}))));
      await settle(tester);
      expect(find.text('แอดมิน'), findsOneWidget);
      await tester.tap(find.text('แอดมิน'));
      await settle(tester);
      expect(cm.requests.any((r) => r.path == '/api/v1/biddee/me'), isTrue);
      expect(find.text('บัญชีนี้ไม่มีสิทธิ์ผู้ดูแลแล้ว'), findsOneWidget);
      expect(find.text('แชท'), findsOneWidget);
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getBool('is_admin'), isFalse);
    });
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 35));
  });
  flowTest(6, 'C4', 'ทาง cm-api: หน้าตรวจสอบผู้ชนะของแอดมินอ่านจาก /biddee/admin/winners (ไม่ใช่ ERP เดิม)', (tester, path) async {
    final cm = _CmServer();
    cm.install();
    seedLoggedInUser({'id': '1', 'is_admin': true});
    tester.view.physicalSize = const Size(1290, 2796);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);

    await path.step('CWIN', 'แท็บประกาศแล้ว: GET /admin/winners?status=announced ด้วย token · ชื่อผู้ชนะจากโปรไฟล์ เบอร์เต็ม (แอดมิน) · แท็บรอประกาศจาก status=pending ไม่มีปุ่มประกาศ', () async {
      await tester.pumpWidget(const MaterialApp(home: WinnerManagementPage()));
      await settle(tester);
      final paths = cm.requests.map((r) => '${r.path}?${r.query}').toList();
      expect(paths, containsAll([
        '/api/v1/biddee/admin/winners?status=announced&per_page=100&page=1',
        '/api/v1/biddee/admin/winners?status=pending&per_page=100&page=1',
      ]));
      expect(cm.requests.every((r) => r.auth == 'Bearer T'), isTrue);
      expect(find.text('ประกาศแล้ว (1)'), findsOneWidget);
      expect(find.text('รอประกาศ (1)'), findsOneWidget);
      expect(find.text('นาฬิกาทดสอบ'), findsOneWidget);
      expect(find.text('ผู้ชนะ: สมชาย ใจดี'), findsOneWidget);
      await tester.tap(find.text('นาฬิกาทดสอบ'));
      await settle(tester);
      expect(find.text('0812223333'), findsOneWidget);
      expect(find.textContaining('1/2 สุขุมวิท 10110'), findsOneWidget);
      await tester.tap(find.byIcon(Icons.close));
      await settle(tester);
      await tester.tap(find.text('รอประกาศ (1)'));
      await settle(tester);
      expect(find.text('แจกันรอปิด'), findsOneWidget);
      expect(find.byKey(const ValueKey('auto_announce_note')), findsOneWidget);
      expect(find.text('ประกาศผู้ชนะ'), findsNothing);
    });
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 5));

    await path.step('CWIN', 'ไม่ใช่แอดมินบนเซิร์ฟเวอร์ (403) → บอกข้อความไทยจากเซิร์ฟเวอร์ รายการว่าง ไม่ถอยไปอ่าน ERP เดิม', () async {
      cm.isAdmin = false;
      cm.requests.clear();
      await tester.pumpWidget(const MaterialApp(home: WinnerManagementPage()));
      await settle(tester);
      expect(find.textContaining('เฉพาะผู้ดูแลระบบ'), findsWidgets);
      expect(find.text('ประกาศแล้ว (0)'), findsOneWidget);
      expect(cm.requests.every((r) => r.path == '/api/v1/biddee/admin/winners'), isTrue);
    });
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 5));
  });
}

Object? _json(String latin1Body) => jsonDecode(utf8.decode(latin1.encode(latin1Body)));

/// cm-api ปลอมของขั้น 6: สินค้า 701 (รออนุมัติ ไม่มีผู้เสนอ) 702 (อนุมัติแล้ว เริ่มแล้ว ไม่มีผู้เสนอ) 703 (มีผู้เสนอแล้ว)
class _CmServer {
  final requests = <({String method, String path, String query, String? auth, String body})>[];
  bool editConflict = false;
  bool isAdmin = true;

  Map<String, Object?> _product(int id, String status, {int bids = 0, Duration start = const Duration(hours: 2)}) => {
        'id': id + 1000, 'product_id': id, 'type': 'AS01', 'title': id == 701 ? 'สินค้ารอตรวจ' : 'สินค้า $id',
        'description': 'สภาพดี', 'notes': null, 'images': ['http://cm.test/img/$id.jpg'],
        'state': status == 'approved' ? 'live' : status, 'approval_status': status, 'review_comment': null,
        'starts_at': DateTime.now().add(start).toIso8601String(),
        'ends_at': DateTime.now().add(const Duration(days: 1)).toIso8601String(),
        'start_price': 1000, 'current_price': 1000, 'step': 50, 'bid_count': bids, 'bidder_count': bids,
        'quantity': null, 'seller_customer_id': 4321, 'seller_name': 'ผู้ขาย', 'seller_phone': '0811111111',
      };

  void install() {
    CmApi.baseUrl = 'http://cm.test/api/v1';
    TokenStore.instance = MemoryTokenStore('T');
    addTearDown(() {
      CmApi.baseUrl = const String.fromEnvironment('CM_API_BASE');
      ApiClient.instance = ApiClient();
    });
    ApiClient.instance = ApiClient(client: MockClient((req) async {
      requests.add((method: req.method, path: req.url.path, query: req.url.query, auth: req.headers['Authorization'], body: latin1.decode(req.bodyBytes)));
      final p = req.url.path.replaceFirst('/api/v1', '');
      Object? data;
      if (p == '/biddee/me/products') {
        data = [_product(701, 'pending'), _product(702, 'approved', start: const Duration(hours: -1)), _product(703, 'approved', bids: 3)];
      } else if (p == '/biddee/products' && req.method == 'POST') {
        data = _product(705, 'pending');
      } else if (p == '/biddee/products/701' && req.method == 'POST') {
        if (editConflict) {
          return _reply(409, {'ok': false, 'error': {'code': 'PRODUCT_HAS_BIDS', 'message': 'มีผู้เสนอราคาหรือจองแล้ว แก้ไขหรือยกเลิกไม่ได้ กรุณาติดต่อเจ้าหน้าที่'}});
        }
        data = _product(701, 'pending');
      } else if (p.startsWith('/biddee/products/') && req.method == 'DELETE') {
        data = {'product_id': int.parse(p.split('/').last), 'cancelled': true};
      } else if (p == '/biddee/admin/products') {
        data = [_product(701, 'pending')];
      } else if (p.endsWith('/review')) {
        final decision = (jsonDecode(req.body) as Map)['decision'];
        data = _product(701, decision as String);
      } else if (p.endsWith('/erp')) {
        data = {'staging_id': 52, 'material_code': 'MAT-00701', 'status': 'pending', 'created': true};
      } else if (p == '/biddee/admin/winners') {
        if (!isAdmin) return _reply(403, {'ok': false, 'error': {'code': 'FORBIDDEN', 'message': 'เฉพาะผู้ดูแลระบบ'}});
        final pending = req.url.queryParameters['status'] == 'pending';
        final ends = DateTime.now().subtract(const Duration(hours: 2)).toUtc().toIso8601String();
        data = [
          {
            ..._product(pending ? 711 : 710, 'approved'), 'title': pending ? 'แจกันรอปิด' : 'นาฬิกาทดสอบ', 'state': 'ended',
            'ends_at': ends, 'bid_count': 3,
            'winner': pending
                ? null
                : {
                    'customer_id': 4101, 'name': 'สมชาย ใจดี', 'phone': '0812223333', 'email': 'w@example.com',
                    'address': '1/2 สุขุมวิท 10110', 'amount': 1300, 'bid_id': 9, 'announced_at': ends,
                  },
          },
        ];
      } else if (p == '/biddee/me') {
        data = {'customer_id': 1, 'phone': '0812345678', 'is_admin': isAdmin, 'role': isAdmin ? 'admin' : 'customer'};
      } else {
        data = [];
      }
      return _reply(200, {'ok': true, 'data': data});
    }));
  }

  static http.Response _reply(int status, Object body) => http.Response.bytes(utf8.encode(jsonEncode(body)), status,
      headers: {'content-type': 'application/json; charset=utf-8'});
}
