// บริการช่างทาง cm-api (ขั้น 7): แปลงรูปแบบ · ตัวตนจาก token · ไม่มีเบอร์คนอื่น · อนุมัติแบบแอดมิน
import 'dart:convert';

import 'package:e_auction/core/api_client.dart';
import 'package:e_auction/core/cm_api.dart';
import 'package:e_auction/core/token_store.dart';
import 'package:e_auction/services/service_job_store.dart';
import 'package:e_auction/services/technician_contact_store.dart';
import 'package:e_auction/services/technician_profile_store.dart';
import 'package:flutter_test/flutter_test.dart';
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
  final bodies = <String, Object?>{};
  late Map<String, Object> routes;

  setUp(() {
    calls.clear();
    bodies.clear();
    CmApi.baseUrl = 'http://cm.test/api/v1';
    TokenStore.instance = MemoryTokenStore('T');
    SharedPreferences.setMockInitialValues({'id': '900', 'is_admin': false});
    routes = {};
    ApiClient.instance = ApiClient(client: MockClient((req) async {
      final key = '${req.method} ${req.url.path.replaceFirst('/api/v1', '')}';
      calls.add(key);
      expect(req.headers['Authorization'], 'Bearer T');
      if (req.body.isNotEmpty) bodies[key] = jsonDecode(req.body);
      final data = routes[key];
      final body = data == null
          ? {'ok': false, 'error': {'code': 'NOT_FOUND', 'message': 'ไม่พบ'}}
          : {'ok': true, 'data': data};
      return http.Response.bytes(utf8.encode(jsonEncode(body)), data == null ? 404 : 200,
          headers: {'content-type': 'application/json; charset=utf-8'});
    }));
  });

  tearDown(() {
    CmApi.baseUrl = const String.fromEnvironment('CM_API_BASE');
    ApiClient.instance = ApiClient();
  });

  test('รายชื่อช่าง: เฉพาะที่อนุมัติจากเซิร์ฟเวอร์ แปลงเป็นรูปแบบเดิม ไม่มีเบอร์คนอื่น', () async {
    routes['GET /biddee/technicians'] = [_tech()];
    final list = await TechnicianProfileStore.loadAll();
    expect(list, hasLength(1));
    final t = list.single;
    expect(t.id, '11');
    expect(t.ownerId, '501');
    expect(t.displayName, 'ช่างแอร์ดี');
    expect(t.ownerPhone, '');
    expect(t.status, 1);
    expect(t.portfolioPaths, ['https://x/7_portfolio.jpg']);
    expect(t.jobs.single.title, 'ล้างแอร์');
  });

  test('แอดมินเห็นทั้งหมดรวมที่รอตรวจ และอนุมัติผ่าน /admin ด้วย token', () async {
    SharedPreferences.setMockInitialValues({'id': '900', 'is_admin': true});
    routes['GET /biddee/admin/technicians'] = [_tech(status: 'pending', phone: '0811111111')];
    routes['POST /biddee/admin/technicians/11/review'] = _tech(status: 'rejected');
    final list = await TechnicianProfileStore.loadAll();
    expect(list.single.status, 0);
    final reviewed = await TechnicianProfileStore.review(id: '11', status: 2, comment: 'รูปไม่ชัด');
    expect(reviewed.status, 2);
    expect(bodies['POST /biddee/admin/technicians/11/review'], {'decision': 'reject', 'comment': 'รูปไม่ชัด'});
  });

  test('แชท: ส่งข้อความโดยไม่ส่ง sender_id (ผู้ส่งมาจาก token)', () async {
    routes['GET /biddee/technicians'] = [_tech()];
    routes['POST /biddee/technicians/11/thread'] = {
      'id': 3, 'customer_id': 900, 'customer_name': 'ลูกค้า', 'technician_customer_id': 501, 'technician_name': 'ช่างแอร์ดี',
    };
    routes['POST /biddee/technician-threads/3/messages'] = {'id': 1};
    routes['GET /biddee/technician-threads/3/messages'] = {
      'thread': {},
      'messages': [
        {'id': 1, 'sender_id': 900, 'is_mine': true, 'text': 'สวัสดีครับ', 'sent_at': '2026-11-22T10:00:00+07:00'}
      ],
    };
    final thread = await TechnicianContactStore.send(
      customerId: '900',
      customerName: 'ลูกค้า',
      technicianOwnerId: '501',
      technicianName: 'ช่างแอร์ดี',
      senderId: '900',
      text: ' สวัสดีครับ ',
    );
    expect(bodies['POST /biddee/technician-threads/3/messages'], {'text': 'สวัสดีครับ'});
    expect(thread.messages.single.text, 'สวัสดีครับ');
    expect(thread.technicianOwnerId, '501');
  });

  test('รีวิว: ส่งเฉพาะดาวและความเห็น', () async {
    routes['GET /biddee/technicians'] = [_tech()];
    routes['POST /biddee/technicians/11/reviews'] = {'saved': true};
    await TechnicianContactStore.saveReview(
        customerId: '900', customerName: 'ลูกค้า', technicianOwnerId: '501', stars: 5, comment: 'ดีมาก');
    expect(bodies['POST /biddee/technicians/11/reviews'], {'stars': 5, 'comment': 'ดีมาก'});
  });

  test('ประกาศจ้าง: สร้างงานโดยไม่ส่ง owner_id', () async {
    routes['POST /biddee/service-jobs'] = {
      'id': 9, 'owner_id': 900, 'owner_name': 'ลูกค้า', 'skill': 'แอร์', 'title': 'ล้างแอร์', 'detail': '', 'area': 'บางนา',
      'budget': 800.0, 'status': 'open', 'awarded_quote_id': null, 'quote_count': 0, 'created_at': '2026-11-22T10:00:00+07:00',
    };
    final job = await ServiceJobStore.create(
        ownerId: '900', ownerName: 'ลูกค้า', skill: 'แอร์', title: 'ล้างแอร์', detail: '', area: 'บางนา', budget: 800);
    expect(job.id, '9');
    expect((bodies['POST /biddee/service-jobs'] as Map).containsKey('owner_id'), isFalse);
  });
}
