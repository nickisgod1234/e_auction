// flow test ขั้น 7: บริการช่างทาง cm-api · รหัสกล่องตรงกับ flow ขั้น 7
// หน้าจอเดิมใช้ store ชุดเดิม จึงตรวจที่ store ว่าเดินตาม flow และส่งเฉพาะสิ่งที่ควรส่ง
import 'dart:convert';
import 'dart:io';

import 'package:e_auction/core/api_client.dart';
import 'package:e_auction/core/cm_api.dart';
import 'package:e_auction/core/token_store.dart';
import 'package:e_auction/models/technician_profile.dart';
import 'package:e_auction/services/service_job_store.dart';
import 'package:e_auction/services/technician_contact_store.dart';
import 'package:e_auction/services/technician_profile_store.dart';
import 'package:e_auction/services/push_notification_service.dart';
import 'package:e_auction/views/first_page/service_page/technician_chat_page.dart';
import 'package:e_auction/views/first_page/service_page/service_jobs_tab.dart';
import 'package:e_auction/views/first_page/service_page/service_products_page.dart';
import 'package:e_auction/views/first_page/service_page/technician_image.dart';
import 'package:e_auction/views/first_page/service_page/technician_register_page.dart';
import 'package:e_auction/views/first_page/home_screen.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'fakes.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'flow_harness.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

Map<String, dynamic> _tech({int id = 11, int customer = 501, String status = 'approved', String? phone}) => {
      'id': id,
      'customer_id': customer,
      'display_name': 'ช่างแอร์ดี',
      'owner_name': 'สมศักดิ์',
      if (phone != null) 'owner_phone': phone,
      'skills': ['แอร์'],
      'service_area': 'บางนา',
      'starting_price': 500.0,
      'portfolio': [
        {'id': 7, 'url': 'https://x/7_portfolio.jpg'}
      ],
      'certificates': [],
      'jobs': [
        {'title': 'ล้างแอร์', 'detail': '2 เครื่อง'}
      ],
      'status': status,
      'review_comment': null,
      'rating': {'count': 1, 'average': 5},
      'updated_at': '2026-11-22T10:00:00+07:00',
    };

void main() {
  final calls = <String>[];
  final urls = <String>[]; // method + path + query (ดู after_id)
  final bodies = <String, Object?>{};
  final multipart = <String, String>{}; // เนื้อคำขอแบบ multipart (ส่งรูป) ตามคีย์ method + path
  late Map<String, Object> routes;

  setUp(() {
    calls.clear();
    urls.clear();
    bodies.clear();
    multipart.clear();
    CmApi.baseUrl = 'http://cm.test/api/v1';
    TokenStore.instance = MemoryTokenStore('T');
    SharedPreferences.setMockInitialValues({'id': '900', 'is_admin': false});
    routes = {};
    ApiClient.instance = ApiClient(client: MockClient((req) async {
      final key = '${req.method} ${req.url.path.replaceFirst('/api/v1', '')}';
      calls.add(key);
      urls.add('$key?${req.url.query}');
      final isMultipart = (req.headers['content-type'] ?? '').contains('multipart');
      if (isMultipart) multipart[key] = utf8.decode(req.bodyBytes, allowMalformed: true);
      if (!isMultipart && req.body.isNotEmpty) bodies[key] = jsonDecode(req.body);
      final data = routes[key];
      final body = data == null ? {'ok': false, 'error': {'code': 'NOT_FOUND', 'message': 'ไม่พบ'}} : {'ok': true, 'data': data};
      return http.Response.bytes(utf8.encode(jsonEncode(body)), data == null ? 404 : 200,
          headers: {'content-type': 'application/json; charset=utf-8'});
    }));
  });

  tearDown(() {
    CmApi.baseUrl = const String.fromEnvironment('CM_API_BASE');
    ApiClient.instance = ApiClient();
  });

  flowTest(7, 'P0', 'หาช่าง → หน้าช่าง → แชท → รีวิว', (tester, path) async {
    routes['GET /biddee/technicians'] = [_tech()];
    routes['GET /biddee/technicians/11/reviews'] = [];
    routes['POST /biddee/technicians/11/thread'] = {
      'id': 3, 'customer_id': 900, 'customer_name': 'ลูกค้า', 'technician_customer_id': 501, 'technician_name': 'ช่างแอร์ดี',
    };
    routes['GET /biddee/technician-threads/3/messages'] = {'thread': {}, 'messages': []};
    routes['POST /biddee/technician-threads/3/messages'] = {'id': 1};
    routes['POST /biddee/technicians/11/reviews'] = {'saved': true};

    await path.step('L', 'โหลดช่างจากเซิร์ฟเวอร์: เฉพาะที่อนุมัติ ไม่มีเบอร์ของคนอื่น', () async {
      final list = await TechnicianProfileStore.loadAll();
      expect(list.single.status, 1);
      expect(list.single.ownerPhone, '');
    });
    await path.step('FIND', 'รายการที่ได้เป็นช่างที่อนุมัติแล้ว (เซิร์ฟเวอร์กรอง ไม่ใช่แอป)', () async {
      expect(calls, contains('GET /biddee/technicians'));
      expect(calls.any((c) => c.contains('/admin/')), isFalse);
    });
    await path.step('DET', 'หน้าช่าง: โหลดรีวิวของช่างคนนี้', () async {
      expect(await TechnicianContactStore.reviewsFor('501'), isEmpty);
    });
    await path.step('CHAT', 'แชทกับช่าง: เปิดห้องและส่งข้อความ ผู้ส่งมาจาก token', () async {
      await TechnicianContactStore.send(
          customerId: '900', customerName: 'ลูกค้า', technicianOwnerId: '501', technicianName: 'ช่างแอร์ดี', senderId: '900', text: 'สวัสดี');
      expect(bodies['POST /biddee/technician-threads/3/messages'], {'text': 'สวัสดี'});
    });
    await path.step('REV', 'ให้ดาว: ส่งแค่ดาวและความเห็น (กฎต้องคุยก่อน เซิร์ฟเวอร์ตรวจ)', () async {
      await TechnicianContactStore.saveReview(customerId: '900', customerName: 'ลูกค้า', technicianOwnerId: '501', stars: 4, comment: '');
      expect(bodies['POST /biddee/technicians/11/reviews'], {'stars': 4, 'comment': ''});
    });
  });

  flowTest(7, 'P5', 'หน้าแชทกับช่าง: เปิดห้องครั้งเดียว → ได้ push technician_message ของห้อง ดึงเฉพาะข้อความใหม่ (after_id) → ส่งในห้องตรงๆ (F1)', (tester, path) async {
    tester.view.physicalSize = const Size(1290, 2796);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    routes['GET /biddee/technicians'] = [_tech()];
    routes['POST /biddee/technicians/11/thread'] = {
      'id': 3, 'customer_id': 900, 'customer_name': 'ลูกค้า', 'technician_customer_id': 501, 'technician_name': 'ช่างแอร์ดี',
    };
    routes['GET /biddee/technician-threads/3/messages'] = {
      'thread': {},
      'messages': [
        {'id': 1, 'sender_id': 501, 'is_mine': false, 'text': 'สวัสดีครับ', 'sent_at': '2026-12-08T10:00:00+07:00'}
      ],
    };
    int opens() => calls.where((c) => c == 'POST /biddee/technicians/11/thread').length;

    await path.step('CHAT', 'เปิดหน้าแชท: เปิดห้องครั้งเดียว ไม่เปิดซ้ำทุก 4 วิแล้ว (สำรองทุก 30 วิด้วย after_id)', () async {
      await tester.pumpWidget(const MaterialApp(
          home: TechnicianChatPage(customerId: '900', customerName: 'ลูกค้า', technicianOwnerId: '501', technicianName: 'ช่างแอร์ดี')));
      await settle(tester);
      expect(find.text('สวัสดีครับ'), findsOneWidget);
      expect(opens(), 1);
      expect(PushNotificationService.isOpenRoom({'type': 'technician_message', 'thread_id': '3'}), isTrue,
          reason: 'เปิดห้องนี้อยู่ push ของห้องนี้ไม่ขึ้นแถบแจ้งเตือน');
      await tester.pump(const Duration(seconds: 20));
      expect(opens(), 1, reason: 'เดิมเปิดห้องใหม่ทุก 4 วิ');
      await tester.pump(const Duration(seconds: 10));
      await settle(tester);
      expect(opens(), 1);
      expect(urls.last, 'GET /biddee/technician-threads/3/messages?after_id=1');
    });

    await path.step('CHAT', 'ได้ push ห้องอื่นไม่ดึง · push ของห้องนี้ → ดึงข้อความใหม่ด้วย after_id ขึ้นต่อท้าย', () async {
      routes['GET /biddee/technician-threads/3/messages'] = {
        'thread': {},
        'messages': [
          {'id': 2, 'sender_id': 501, 'is_mine': false, 'text': 'พรุ่งนี้สะดวกไหมครับ', 'sent_at': '2026-12-08T10:01:00+07:00'}
        ],
      };
      final before = urls.length;
      PushNotificationService.publish({'type': 'technician_message', 'thread_id': '4'});
      await settle(tester);
      expect(urls.length, before);
      PushNotificationService.publish({'type': 'technician_message', 'thread_id': '3'});
      await settle(tester);
      expect(urls.sublist(before), ['GET /biddee/technician-threads/3/messages?after_id=1']);
      expect(find.text('สวัสดีครับ'), findsOneWidget);
      expect(find.text('พรุ่งนี้สะดวกไหมครับ'), findsOneWidget);
    });

    await path.step('CHAT', 'ส่งข้อความ: POST ในห้องที่เปิดอยู่ครั้งเดียว แล้วต่อท้าย (ไม่เปิดห้องและโหลดทั้งห้องใหม่)', () async {
      routes['POST /biddee/technician-threads/3/messages'] = {
        'id': 3, 'sender_id': 900, 'is_mine': true, 'text': 'สะดวกครับ', 'sent_at': '2026-12-08T10:02:00+07:00'
      };
      final before = calls.length;
      await tester.enterText(find.byType(TextField), 'สะดวกครับ');
      await tester.tap(find.byIcon(Icons.send));
      await settle(tester);
      expect(calls.sublist(before), ['POST /biddee/technician-threads/3/messages']);
      expect(bodies['POST /biddee/technician-threads/3/messages'], {'text': 'สะดวกครับ'});
      expect(find.text('สะดวกครับ'), findsOneWidget);
    });

    await path.step('CHAT', 'อีกฝ่ายส่งพร้อมกัน (id น้อยกว่าข้อความที่เราเพิ่งส่ง): ดึงรอบถัดไปยังใช้ after_id จากที่ดึงมา ไม่ใช่ id ของเรา จึงไม่พลาดข้อความ', () async {
      routes['POST /biddee/technician-threads/3/messages'] = {
        'id': 5, 'sender_id': 900, 'is_mine': true, 'text': 'ตกลงครับ', 'sent_at': '2026-12-08T10:03:00+07:00'
      };
      await tester.enterText(find.byType(TextField), 'ตกลงครับ');
      await tester.tap(find.byIcon(Icons.send));
      await settle(tester);
      routes['GET /biddee/technician-threads/3/messages'] = {
        'thread': {},
        'messages': [
          {'id': 3, 'sender_id': 900, 'is_mine': true, 'text': 'สะดวกครับ', 'sent_at': '2026-12-08T10:02:00+07:00'},
          {'id': 4, 'sender_id': 501, 'is_mine': false, 'text': 'ส่งพร้อมกันครับ', 'sent_at': '2026-12-08T10:03:00+07:00'},
          {'id': 5, 'sender_id': 900, 'is_mine': true, 'text': 'ตกลงครับ', 'sent_at': '2026-12-08T10:03:00+07:00'},
        ],
      };
      final before = urls.length;
      PushNotificationService.publish({'type': 'technician_message', 'thread_id': '3'});
      await settle(tester);
      expect(urls.sublist(before), ['GET /biddee/technician-threads/3/messages?after_id=2'],
          reason: 'เดิมใช้ id สูงสุดในรายการ (5 ของเรา) ข้อความ 4 ของอีกฝ่ายจึงไม่ขึ้น');
      expect(find.text('ส่งพร้อมกันครับ'), findsOneWidget);
      expect(find.text('สะดวกครับ'), findsOneWidget);
      expect(find.text('ตกลงครับ'), findsOneWidget);
      final y4 = tester.getTopLeft(find.text('ส่งพร้อมกันครับ')).dy;
      expect(tester.getTopLeft(find.text('สะดวกครับ')).dy, lessThan(y4));
      expect(tester.getTopLeft(find.text('ตกลงครับ')).dy, greaterThan(y4), reason: 'เรียงตาม id');
    });

    await tester.pumpWidget(const SizedBox());
    expect(PushNotificationService.isOpenRoom({'type': 'technician_message', 'thread_id': '3'}), isFalse,
        reason: 'ปิดหน้าแล้วล้างห้อง');
    await tester.pump(const Duration(seconds: 35));
  });

  flowTest(7, 'P6', 'ช่างเปิดแชทกับลูกค้าจากกล่องข้อความ: หาห้องที่ฉันเป็นช่าง (ไม่เปิดห้องกับตัวเองที่เซิร์ฟเวอร์ตอบ OWN_PROFILE)', (tester, path) async {
    routes['GET /biddee/technician-threads'] = [
      {'id': 3, 'customer_id': 900, 'customer_name': 'ลูกค้า', 'technician_customer_id': 501, 'technician_name': 'ช่างแอร์ดี'},
      {'id': 4, 'customer_id': 901, 'customer_name': 'อีกคน', 'technician_customer_id': 501, 'technician_name': 'ช่างแอร์ดี'},
    ];
    routes['GET /biddee/technician-threads/3/messages'] = {'thread': {}, 'messages': []};
    routes['GET /biddee/technician-threads/4/messages'] = {'thread': {}, 'messages': []};
    await path.step('CHAT', 'threadFor(asTechnician) ได้ห้องของลูกค้าคนนั้น ไม่ POST /technicians/{id}/thread', () async {
      final thread = await TechnicianContactStore.threadFor(customerId: '900', technicianOwnerId: '501', asTechnician: true);
      expect(thread?.id, '3');
      expect(calls.any((c) => c.endsWith('/thread')), isFalse);
    });
  });

  flowTest(7, 'P4', 'รูปช่าง: ผลงานเปิดได้ไม่ต้อง login · ใบรับรองแนบ token · ไม่ login แสดงกล่องให้เข้าสู่ระบบ', (tester, path) async {
    const portfolio = 'https://cm.test/api/v1/biddee/images/technicians/7_portfolio.jpg';
    const cert = 'https://cm.test/api/v1/biddee/images/technician-certificates/8_certificate.jpg';
    Future<void> show(String url) async {
      await tester.pumpWidget(MaterialApp(
          key: UniqueKey(), home: Scaffold(body: technicianImage(url, width: 120, height: 120))));
      await tester.pump();
      await tester.pump();
    }

    await path.step('PF', 'รูปผลงาน: โหลดตรงไม่แนบ header', () async {
      await show(portfolio);
      final image = tester.widget<Image>(find.byType(Image));
      expect((image.image as ResizeImage).imageProvider, isA<NetworkImage>());
      final provider = (image.image as ResizeImage).imageProvider as NetworkImage;
      expect(provider.headers, isNull);
    });
    await path.step('CT', 'ใบรับรอง (login แล้ว): โหลดพร้อม Authorization: Bearer <token>', () async {
      TokenStore.instance = MemoryTokenStore('T-cert');
      await show(cert);
      expect(find.byKey(const ValueKey('technician-cert-image')), findsOneWidget);
      final image = tester.widget<Image>(find.byKey(const ValueKey('technician-cert-image')));
      final provider = (image.image as ResizeImage).imageProvider as NetworkImage;
      expect(provider.headers, {'Authorization': 'Bearer T-cert'});
    });
    await path.step('CL', 'ใบรับรอง (ยังไม่ login): ไม่โหลดรูป แสดง "เข้าสู่ระบบเพื่อดูใบรับรอง"', () async {
      TokenStore.instance = MemoryTokenStore();
      await show(cert);
      expect(find.byKey(const ValueKey('technician-cert-image')), findsNothing);
      expect(find.text('เข้าสู่ระบบเพื่อดูใบรับรอง'), findsOneWidget);
    });
  });

  flowTest(7, 'P1', 'ประกาศจ้าง → ช่างเสนอราคา → เลือกราคา', (tester, path) async {
    final job = {
      'id': 9, 'owner_id': 900, 'owner_name': 'ลูกค้า', 'skill': 'แอร์', 'title': 'ล้างแอร์', 'detail': '', 'area': 'บางนา',
      'budget': 800.0, 'status': 'open', 'awarded_quote_id': null, 'quote_count': 0, 'created_at': '2026-11-22T10:00:00+07:00',
    };
    routes['POST /biddee/service-jobs'] = job;
    routes['POST /biddee/service-jobs/9/quotes'] = {'id': 4, 'price': 700.0};
    routes['GET /biddee/service-jobs/9/quotes'] = [
      {'id': 4, 'technician_customer_id': 501, 'technician_name': 'ช่างแอร์ดี', 'price': 700.0, 'note': '', 'created_at': ''}
    ];
    routes['POST /biddee/service-jobs/9/award'] = {...job, 'status': 'awarded', 'awarded_quote_id': 4};

    await path.step('JOB', 'สร้างประกาศ: ไม่ส่ง owner_id (เจ้าของมาจาก token)', () async {
      await ServiceJobStore.create(ownerId: '900', ownerName: 'ลูกค้า', skill: 'แอร์', title: 'ล้างแอร์', detail: '', area: 'บางนา', budget: 800);
      expect((bodies['POST /biddee/service-jobs'] as Map).containsKey('owner_id'), isFalse);
    });
    await path.step('QUOTE', 'ช่างเสนอราคา: ไม่ส่งรหัสช่าง (เซิร์ฟเวอร์ตรวจว่าอนุมัติและทักษะตรง)', () async {
      await ServiceJobStore.submitQuote(jobId: '9', technicianOwnerId: '501', technicianName: 'ช่างแอร์ดี', price: 700, note: '');
      expect(bodies['POST /biddee/service-jobs/9/quotes'], {'price': 700.0, 'note': ''});
      expect((await ServiceJobStore.quotesFor('9')).single.price, 700);
    });
    await path.step('AWARD', 'เจ้าของงานเลือกราคา', () async {
      final awarded = await ServiceJobStore.award(jobId: '9', ownerId: '900', quoteId: '4');
      expect(awarded.status, 'awarded');
      expect(bodies['POST /biddee/service-jobs/9/award'], {'quote_id': 4});
    });
  });

  flowTest(7, 'P2', 'แอดมินตรวจช่าง: อนุมัติ / ปฏิเสธ + เหตุผล', (tester, path) async {
    SharedPreferences.setMockInitialValues({'id': '1', 'is_admin': true});
    routes['GET /biddee/admin/technicians'] = [_tech(status: 'pending', phone: '0811111111')];
    routes['POST /biddee/admin/technicians/11/review'] = _tech(status: 'rejected');
    routes['GET /biddee/me/technician'] = _tech(status: 'rejected');

    await path.step('PEND', 'แอดมินเห็นรายการรอตรวจ (จาก /admin ด้วย token)', () async {
      expect((await TechnicianProfileStore.loadAll()).single.status, 0);
    });
    await path.step('ADM', 'ปฏิเสธพร้อมเหตุผล ผ่าน API แอดมิน', () async {
      await TechnicianProfileStore.review(id: '11', status: 2, comment: 'รูปไม่ชัด');
      expect(bodies['POST /biddee/admin/technicians/11/review'], {'decision': 'reject', 'comment': 'รูปไม่ชัด'});
    });
    await path.step('HID', 'เจ้าของเห็นสถานะปฏิเสธของตัวเอง (GET /me/technician)', () async {
      expect((await TechnicianProfileStore.loadByOwner('501'))!.status, 2);
    });
  });

  flowTest(7, 'P3', 'แท็บ บริการ → เลือก หาช่าง / ประกาศจ้าง / ลงทะเบียนเป็นช่าง → ส่งใบสมัคร', (tester, path) async {
    // userConsent = ยอมรับ PDPA แล้ว (เปิดผ่านหน้าแรก ไม่ให้ป๊อปอัป PDPA บังแถบล่าง)
    SharedPreferences.setMockInitialValues({'id': '900', 'is_admin': false, 'phone_number': '0812345678', 'userConsent': true});
    routes['GET /biddee/technicians'] = [_tech()];
    routes['GET /biddee/technicians/11/reviews'] = [];
    routes['GET /biddee/service-jobs'] = [];
    routes['POST /biddee/me/technician'] = _tech(id: 12, customer: 900, status: 'pending', phone: '0812345678');
    tester.view.physicalSize = const Size(1290, 2796);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    final original = FlutterError.onError;
    FlutterError.onError = (d) {
      if (d.exceptionAsString().contains('overflowed')) return; // ฟอนต์ทดสอบกว้างกว่าฟอนต์จริง
      original?.call(d);
    };

    await path.step('A', 'แตะแท็บ บริการ ที่แถบด้านล่างของหน้าแรก → หน้าบริการเป็นแท็บในหน้าแรก (แถบล่างยังอยู่) และโหลดช่างจาก cm-api', () async {
      useFakePermission(AuthorizationStatus.authorized);
      await tester.pumpWidget(const MaterialApp(home: HomeScreen()));
      await settle(tester);
      await tester.tap(find.descendant(of: find.byType(BottomNavigationBar), matching: find.text('บริการ')));
      await settle(tester);
      expect(find.byType(ServiceProductsPage), findsOneWidget);
      expect(find.byType(BottomNavigationBar), findsOneWidget, reason: 'แถบล่างต้องยังอยู่');
      expect(calls, contains('GET /biddee/technicians'));
    });
    await path.step('TAB', 'มีตัวเลือก หาช่าง · ประกาศจ้าง · ลงทะเบียนเป็นช่าง (ยังไม่เคยสมัคร) · แตะ ประกาศจ้าง เปลี่ยนเป็นรายการงาน', () async {
      expect(find.widgetWithText(FilterChip, 'หาช่าง'), findsOneWidget);
      expect(find.widgetWithText(FilterChip, 'ประกาศจ้าง'), findsOneWidget);
      expect(find.text('ลงทะเบียนเป็นช่าง'), findsOneWidget);
      expect(find.byType(ServiceJobsTab), findsNothing);
      await tester.tap(find.widgetWithText(FilterChip, 'ประกาศจ้าง'));
      await settle(tester);
      expect(find.byType(ServiceJobsTab), findsOneWidget);
      await tester.tap(find.widgetWithText(FilterChip, 'หาช่าง'));
      await settle(tester);
      expect(find.byType(ServiceJobsTab), findsNothing);
    });
    await path.step('REG', 'แตะ ลงทะเบียนเป็นช่าง → หน้าสมัคร · ส่งข้อมูล + รูปผลงาน เป็น multipart ไม่ส่งรหัสลูกค้า ได้สถานะรออนุมัติ', () async {
      await tester.tap(find.text('ลงทะเบียนเป็นช่าง'));
      await settle(tester);
      expect(find.byType(TechnicianRegisterPage), findsOneWidget);

      late TechnicianProfile saved;
      await tester.runAsync(() async {
        final dir = Directory.systemTemp.createTempSync('flow7_reg');
        final photo = File('${dir.path}/work1.jpg')..writeAsBytesSync([0xFF, 0xD8, 0x01]);
        try {
          saved = await TechnicianProfileStore.submit(
            ownerId: '123456', ownerName: 'สมศักดิ์', ownerPhone: '0812345678', displayName: 'ช่างแอร์ดี',
            skills: ['แอร์'], serviceArea: 'บางนา', startingPrice: 500,
            keptPortfolioPaths: [], newPortfolioFiles: [photo],
            keptCertificatePaths: [], newCertificateFiles: [],
            jobs: [const TechnicianJob(title: 'ล้างแอร์', detail: '2 เครื่อง')],
          );
        } finally {
          dir.deleteSync(recursive: true);
        }
      });
      final body = multipart['POST /biddee/me/technician']!;
      expect(body, contains('name="display_name"'));
      expect(body, contains('name="skills[]"'));
      expect(body, contains('name="jobs[0][title]"'));
      expect(body, contains('name="portfolio[]"; filename="work1.jpg"'));
      expect(body, isNot(contains('customer_id')), reason: 'เจ้าของมาจาก token');
      expect(body, isNot(contains('owner_phone')), reason: 'cm-api ใช้เบอร์ของบัญชี ไม่รับเบอร์จากแอป');
      expect(saved.status, 0, reason: 'สมัครแล้วรออนุมัติ');
    });
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 35));
    FlutterError.onError = original;
  });
}
