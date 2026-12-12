// flow test ขั้น 6 (ส่วนแอดมิน): เมนูแอดมินในแอปเท่าเว็บหลังบ้าน (gaps ข้อ 8 · 11 · 12 · 25) ทาง cm-api
// รหัสกล่อง: DG (แดชบอร์ดจัดกลุ่ม) · AM MD MA (สมาชิก) · WE WX (ผู้ชนะ: เอกสาร ERP / ยกเลิกผล) · SU SA (สินค้าไม่ทราบผู้ขาย)
//           KC KI KR (คูปอง / แจก / ที่ออกแล้ว) · PC PS PX (แคมเปญ push) · SV SM VR (ตั้งค่าระบบ) · MI (ระบบที่เชื่อมต่อ)
//           LG LI LA LP (บันทึกระบบ: audit / ผลนำเข้า / log จากแอป / push และ API)
//           CG CE CT CF CN (ตั้งค่าอีเมล SMS Push ERP เฉพาะ superadmin: กลุ่ม / แก้ค่า / ทดสอบ / Firebase JSON / ไม่ใช่ superadmin)
// backend ปลอมตอบแทน cm-api (รูปแบบ ok/data/error) · เบอร์/อีเมลในไฟล์นี้เป็นค่าสมมติ
import 'dart:convert';

import 'package:e_auction/core/api_client.dart';
import 'package:e_auction/core/cm_api.dart';
import 'package:e_auction/core/token_store.dart';
import 'package:e_auction/services/admin/admin_system_config_service.dart';
import 'package:e_auction/views/first_page/admin_dashboard/admin_accounts_page.dart';
import 'package:e_auction/views/first_page/admin_dashboard/admin_campaigns_page.dart';
import 'package:e_auction/views/first_page/admin_dashboard/admin_coupon_issue_page.dart';
import 'package:e_auction/views/first_page/admin_dashboard/admin_coupons_page.dart';
import 'package:e_auction/views/first_page/admin_dashboard/admin_dashboard.dart';
import 'package:e_auction/views/first_page/admin_dashboard/admin_system_page.dart';
import 'package:e_auction/views/first_page/admin_dashboard/admin_system_config_page.dart';
import 'package:e_auction/views/first_page/admin_dashboard/admin_integrations_page.dart';
import 'package:e_auction/views/first_page/admin_dashboard/admin_logs_page.dart';
import 'package:e_auction/views/first_page/admin_dashboard/admin_unresolved_seller_page.dart';
import 'package:e_auction/views/first_page/admin_dashboard/winner_management_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'flow_harness.dart';

/// cm-api ปลอม: `METHOD /path` → data (Map/List) หรือ (status, error) · จดคำขอและ body
class AdminBackend {
  final routes = <String, Object?>{};
  final errors = <String, (int, String, String)>{};
  final calls = <String>[];
  final bodies = <String, Map<String, dynamic>>{};

  void install() {
    CmApi.baseUrl = 'http://cm.test/api/v1';
    TokenStore.instance = MemoryTokenStore('T-admin');
    ApiClient.instance = ApiClient(client: MockClient((req) async {
      final path = req.url.path.replaceFirst('/api/v1', '');
      final key = '${req.method} $path';
      calls.add('$key${req.url.query.isEmpty ? '' : '?${req.url.query}'}');
      if (req.body.isNotEmpty) bodies[key] = Map<String, dynamic>.from(jsonDecode(req.body) as Map);
      final err = errors[key];
      if (err != null) {
        return _json(err.$1, {'ok': false, 'error': {'code': err.$2, 'message': err.$3}});
      }
      if (routes.containsKey(key)) {
        final v = routes[key];
        return _json(200, {'ok': true, 'data': v is Function ? v() : v});
      }
      return _json(200, {'ok': true, 'data': <Object>[]});
    }));
  }

  static http.Response _json(int status, Object body) => http.Response.bytes(utf8.encode(jsonEncode(body)), status,
      headers: {'content-type': 'application/json; charset=utf-8'});

  bool called(String prefix) => calls.any((c) => c.startsWith(prefix));
}

Map<String, Object?> accountRow(int id,
        {String status = 'active', String role = 'customer', bool locked = false, bool self = false}) =>
    {
      'id': id,
      'customer_id': 4100 + id,
      'display_name': 'สมาชิก $id',
      'phone_masked': '******56$id$id',
      'email_masked': id == 52 ? 'so***@example.com' : null,
      'email_verified': id == 52,
      'role': role,
      'status': status,
      'pin': {'set': true, 'locked': locked, 'locked_until': null, 'failed_count': locked ? 5 : 0},
      'marketing_opt_in': false,
      'is_self': self,
      'last_login_at': '2026-12-05T09:00:00+07:00',
      'created_at': '2026-11-01T10:00:00+07:00',
    };

/// ช่อง 1 ช่องของ `/biddee/admin/system-settings/{group}` (ค่าลับไม่มี `value` ตามสัญญา)
Map<String, Object?> cfgField(String key, String label, String type,
    {Object? value, String source = 'default', String? env, bool secret = false, bool? isSet, List<String>? options, String? help}) {
  final locked = source == 'env' || source == 'file';
  return {
    'key': key, 'label': label, 'type': type, 'secret': secret, 'env': env, 'source': source, 'locked': locked,
    'is_set': isSet ?? (value != null && '$value'.isNotEmpty),
    if (!secret) 'value': value,
    if (options != null) 'options': [for (final o in options) {'value': o, 'label': 'ตัวเลือก $o'}],
    if (help != null) 'help': help,
    if (locked) 'locked_reason': 'ตั้งใน .env (แก้ที่นี่ไม่ได้)',
  };
}

/// กลุ่มตั้งค่าตามสัญญา cm-api (ค่าสมมติ) · [mail] / [push] แทนค่าบางช่องได้
Map<String, Object?> cfgGroup(String group, {Map<String, Object?> mail = const {}, String saSource = 'none', String pushDriver = 'log'}) =>
    switch (group) {
      'mail' => {
          'group': 'mail', 'label': 'อีเมล (SMTP)', 'updated_at': '2026-12-09T10:00:00+07:00', 'testable': true,
          'fields': [
            cfgField('mailer', 'วิธีส่ง', 'select', value: 'smtp', source: 'database', env: 'MAIL_MAILER', options: ['smtp', 'log']),
            cfgField('host', 'SMTP host', 'text', value: 'smtp.example.test', source: 'env', env: 'MAIL_HOST'),
            cfgField('port', 'พอร์ต', 'int', value: mail['port'] ?? 587, source: mail.containsKey('port') ? 'database' : 'default', env: 'MAIL_PORT'),
            cfgField('username', 'ชื่อผู้ใช้ SMTP', 'text', value: 'noreply@example.test', source: 'database', env: 'MAIL_USERNAME'),
            cfgField('password', 'รหัสผ่าน SMTP', 'secret', secret: true, isSet: mail['password'] != false,
                source: mail['password'] != false ? 'database' : 'default', env: 'MAIL_PASSWORD'),
            cfgField('encryption', 'การเข้ารหัส', 'select', env: 'MAIL_SCHEME', options: ['tls', 'ssl']),
            cfgField('from_address', 'อีเมลผู้ส่ง', 'email', value: mail['from_address'],
                source: mail.containsKey('from_address') ? 'database' : 'default', env: 'MAIL_FROM_ADDRESS'),
            cfgField('from_name', 'ชื่อผู้ส่ง', 'text', value: 'BidDee', env: 'MAIL_FROM_NAME'),
          ],
        },
      'sms' => {
          'group': 'sms', 'label': 'SMS (ThaiBulkSMS)', 'updated_at': null, 'testable': true,
          'fields': [
            cfgField('driver', 'วิธีส่ง', 'select', value: 'log', source: 'env', env: 'SMS_DRIVER', options: ['log', 'thaibulksms']),
            cfgField('api_key', 'API key', 'secret', secret: true, env: 'THAIBULKSMS_API_KEY'),
            cfgField('api_secret', 'API secret', 'secret', secret: true, env: 'THAIBULKSMS_API_SECRET'),
            cfgField('sender', 'ชื่อผู้ส่ง', 'text', value: 'Cloudmate', source: 'env', env: 'THAIBULKSMS_SENDER'),
          ],
        },
      'push' => {
          'group': 'push', 'label': 'Push (Firebase)', 'updated_at': null, 'testable': true,
          'service_account': {
            'source': saSource,
            'project_id': saSource == 'none' ? null : 'demo-project',
            'client_email': saSource == 'none' ? null : 'cm-api-fcm@demo-project.iam.gserviceaccount.com',
          },
          'fields': [
            cfgField('driver', 'วิธีส่ง', 'select', value: pushDriver, source: 'database', env: 'PUSH_DRIVER', options: ['log', 'fcm']),
            cfgField('service_account', 'Service account', 'service_account', secret: true, isSet: saSource != 'none',
                source: saSource == 'none' ? 'default' : saSource),
          ],
        },
      'erp' => {
          'group': 'erp', 'label': 'ส่งข้อมูลให้ ERP', 'updated_at': null, 'testable': true, 'targets_from_env': false,
          'fields': [
            cfgField('enabled', 'ส่งเหตุการณ์ให้ ERP', 'bool', value: false),
            cfgField('url', 'URL ปลายทาง', 'url'),
            cfgField('secret', 'SECRET', 'secret', secret: true),
            cfgField('client', 'prefix คีย์', 'text'),
            cfgField('max_attempts', 'ลองส่งสูงสุด', 'int', value: 10, env: 'INTEGRATION_PUSH_MAX_ATTEMPTS'),
          ],
        },
      _ => {
          'group': 'general', 'label': 'ข้อมูลลูกค้า', 'updated_at': null, 'testable': false,
          'fields': [
            cfgField('company_name', 'ชื่อบริษัท', 'text'),
            cfgField('admin_title', 'ชื่อหลังบ้าน', 'text', value: 'BidDee หลังบ้าน'),
          ],
        },
    };

/// จอมือถือ 390x844 (iPhone)
void phoneScreen(WidgetTester tester) {
  tester.view.physicalSize = const Size(1170, 2532);
  tester.view.devicePixelRatio = 3;
  addTearDown(tester.view.reset);
}

/// เลื่อนรายการแนวตั้งจนเห็น [f] (รายการที่ยังไม่ขึ้นจอ finder หาไม่เจอ)
Future<void> scrollTo(WidgetTester tester, Finder f) async {
  if (f.evaluate().isEmpty) {
    await tester.scrollUntilVisible(f, 150,
        scrollable: find.byWidgetPredicate((w) => w is Scrollable && w.axisDirection == AxisDirection.down).first);
  }
  await tester.ensureVisible(f.last);
  await tester.pump();
}

/// ข้อความแจ้งผลด้านล่างจอบังปุ่มได้ ปิดก่อนแตะ
Future<void> clearSnack(WidgetTester tester) async {
  for (final m in tester.stateList<ScaffoldMessengerState>(find.byType(ScaffoldMessenger))) {
    m.removeCurrentSnackBar();
  }
  await tester.pump();
}

/// เลื่อนรายการ (ขึ้นหรือลง) จนเห็นวิดเจ็ตที่มี key [key]
Future<void> revealKey(WidgetTester tester, String key) async {
  final f = find.byKey(ValueKey(key));
  if (f.evaluate().isEmpty) {
    final list = find.byWidgetPredicate((w) => w is Scrollable && w.axisDirection == AxisDirection.down).first;
    try {
      await tester.scrollUntilVisible(f, -200, scrollable: list, maxScrolls: 40);
    } on StateError {
      await tester.scrollUntilVisible(f, 200, scrollable: list, maxScrolls: 80);
    }
  }
  await tester.ensureVisible(f);
  await tester.pump();
}

Future<void> tapText(WidgetTester tester, String text) async {
  await clearSnack(tester);
  await scrollTo(tester, find.text(text));
  await tester.tap(find.text(text).last);
  await settle(tester);
}

/// แตะชิปตัวกรองที่อาจอยู่นอกจอ (แถบเลื่อนแนวนอน)
Future<void> tapKey(WidgetTester tester, String key) async {
  final f = find.byKey(ValueKey(key));
  await tester.ensureVisible(f);
  await tester.pump();
  await tester.tap(f);
}

void main() {
  late AdminBackend be;

  setUp(() {
    SharedPreferences.setMockInitialValues({'id': '4152', 'phone_number': '0811111111', 'token_otp': 'cm-api', 'is_admin': true});
    be = AdminBackend()..install();
  });

  tearDown(() {
    CmApi.baseUrl = const String.fromEnvironment('CM_API_BASE');
    ApiClient.instance = ApiClient();
  });

  flowTest(6, 'M0', 'แดชบอร์ดแอดมินจัดกลุ่ม: งานประจำวัน · สมาชิกและสินค้า · การตลาด · ตั้งค่า (ทาง cm-api)', (tester, path) async {
    phoneScreen(tester);
    await path.step('DG', 'เมนูเรียงเป็นกลุ่มแถวเดียว อ่านง่ายบนมือถือ · มีเมนูใหม่ของ cm-api ครบ', () async {
      await tester.pumpWidget(const MaterialApp(home: AdminDashboard()));
      await settle(tester);
      // เรียงตามลำดับบนจอ (เลื่อนลงอย่างเดียว)
      for (final t in ['งานประจำวัน', 'การแชท', 'อนุมัติสินค้า', 'ตรวจสอบผู้ชนะ', 'สมาชิกและสินค้า', 'สมาชิก', 'การตลาด', 'คูปอง', 'แคมเปญ push', 'ตั้งค่าระบบ']) {
        await scrollTo(tester, find.text(t));
        expect(find.text(t), findsWidgets, reason: t);
      }
      expect(tester.takeException(), isNull);
    });
  });

  flowTest(6, 'M1', 'สมาชิก: ค้นเบอร์ 4 ตัวท้าย → ดูรายละเอียด → ดูเบอร์เต็ม → ปลดล็อก PIN → ระงับ → ถอน/ตั้งแอดมิน', (tester, path) async {
    phoneScreen(tester);
    var current = accountRow(53, locked: true);
    be.routes['GET /biddee/admin/accounts'] = [accountRow(52), current];
    be.routes['GET /biddee/admin/accounts/53'] = () => {...current, 'first_name': 'สมชาย', 'last_name': 'ใจดี', 'address': '1/2 ถนนสุขุมวิท', 'stats': {'bids': 3, 'auctions': 2, 'products': 0, 'wins': 1}};
    be.routes['POST /biddee/admin/accounts/53/reveal-phone'] = {'phone': '0812345653'};
    be.routes['POST /biddee/admin/accounts/53/unlock-pin'] = () => current = accountRow(53);
    be.routes['PUT /biddee/admin/accounts/53/role'] = () => current = accountRow(53, role: 'admin');
    be.routes['POST /biddee/admin/accounts/53/status'] = () => current = accountRow(53, role: 'admin', status: 'suspended');

    await path.step('AM', 'รายการสมาชิกแสดงเบอร์แบบปิดบัง · ค้น "5653" ส่ง q · ตัวกรอง PIN ถูกล็อก ส่ง pin_locked=1', () async {
      await tester.pumpWidget(const MaterialApp(home: AdminAccountsPage(isSuperAdmin: true)));
      await settle(tester);
      expect(find.text('สมาชิก 53'), findsOneWidget);
      expect(find.textContaining('******5653'), findsOneWidget);
      expect(find.text('0812345653'), findsNothing);
      await tester.enterText(find.byType(TextField), '5653');
      await tester.testTextInput.receiveAction(TextInputAction.search);
      await settle(tester);
      expect(be.calls.last, contains('q=5653'));
      await tester.ensureVisible(find.widgetWithText(ChoiceChip, 'PIN ถูกล็อก'));
      await tester.tap(find.widgetWithText(ChoiceChip, 'PIN ถูกล็อก'));
      await settle(tester);
      expect(be.calls.last, contains('pin_locked=1'));
    });
    await path.step('MD', 'แตะสมาชิก → รายละเอียด (ชื่อ ที่อยู่ สถิติ) · กด "ดูเบอร์เต็ม" → POST reveal-phone แสดงเบอร์เต็ม', () async {
      await tester.tap(find.text('สมาชิก 53'));
      await settle(tester);
      expect(find.byType(AdminAccountDetailPage), findsOneWidget);
      expect(find.text('สมชาย ใจดี'), findsOneWidget);
      expect(find.textContaining('ชนะ 1'), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('reveal-phone')));
      await settle(tester);
      expect(be.called('POST /biddee/admin/accounts/53/reveal-phone'), isTrue);
      expect(find.text('0812345653'), findsOneWidget);
    });
    await path.step('MA', 'ปลดล็อก PIN · superadmin เปลี่ยนสิทธิ์ (เลือก แอดมิน → ยืนยัน) → ส่ง role=admin · ระงับ (ยืนยันก่อน) → ส่ง status=suspended', () async {
      await tapText(tester, 'ปลดล็อก PIN');
      expect(be.called('POST /biddee/admin/accounts/53/unlock-pin'), isTrue);
      expect(find.text('ปลดล็อก PIN'), findsNothing, reason: 'ปลดแล้วไม่มีปุ่มนี้');
      await tapText(tester, 'เปลี่ยนสิทธิ์');
      expect(find.text('สมาชิก (ปัจจุบัน)'), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('role-admin')));
      await settle(tester);
      await tester.tap(find.widgetWithText(TextButton, 'ตั้งเป็นแอดมิน'));
      await settle(tester);
      expect(be.bodies['PUT /biddee/admin/accounts/53/role'], {'role': 'admin'});
      expect(find.text('ตอนนี้: แอดมิน'), findsOneWidget);
      await tapText(tester, 'ระงับบัญชี');
      expect(find.textContaining('ออกจากระบบทุกเครื่อง'), findsWidgets);
      await tester.tap(find.widgetWithText(TextButton, 'ระงับ'));
      await settle(tester);
      expect(be.bodies['POST /biddee/admin/accounts/53/status'], {'status': 'suspended'});
      expect(find.text('คืนสิทธิ์บัญชี'), findsOneWidget);
      expect(find.text('เปลี่ยนสิทธิ์'), findsNothing, reason: 'บัญชีไม่ active เปลี่ยนสิทธิ์ไม่ได้');
    });
  });

  flowTest(6, 'M1S', 'superadmin: แอดมินปกติไม่เห็นปุ่มเปลี่ยนสิทธิ์ / เปิดบัญชีที่ลบเอง / ระงับ superadmin · superadmin เห็นและเปิดบัญชีที่ลบเองได้ · 403 แสดงข้อความไทย', (tester, path) async {
    phoneScreen(tester);
    be.routes['GET /biddee/admin/accounts/60'] = accountRow(60, status: 'deleted');
    be.routes['GET /biddee/admin/accounts/61'] = accountRow(61, role: 'superadmin');
    be.routes['GET /biddee/admin/accounts/62'] = accountRow(62);
    be.routes['GET /biddee/admin/accounts/63'] = accountRow(63, status: 'suspended');
    be.routes['POST /biddee/admin/accounts/60/status'] = accountRow(60);
    be.errors['PUT /biddee/admin/accounts/62/role'] = (403, 'SUPERADMIN_REQUIRED', 'คำสั่งนี้ทำได้เฉพาะ superadmin');
    await path.step('SR', 'แอดมินปกติ: บัญชีลบเองไม่มีปุ่มเปิด · บัญชี superadmin ไม่มีปุ่มระงับ · ทุกบัญชีไม่มีปุ่มเปลี่ยนสิทธิ์ · บัญชีที่ถูกระงับคืนสิทธิ์ได้', () async {
      await tester.pumpWidget(const MaterialApp(home: AdminAccountDetailPage(key: ValueKey(60), accountId: 60, isSuperAdmin: false)));
      await settle(tester);
      expect(find.text('ลบแล้ว'), findsOneWidget);
      expect(find.text('เปิดบัญชีที่สมาชิกลบเอง'), findsNothing);
      expect(find.text('คืนสิทธิ์บัญชี'), findsNothing);
      await tester.pumpWidget(const MaterialApp(home: AdminAccountDetailPage(key: ValueKey(61), accountId: 61, isSuperAdmin: false)));
      await settle(tester);
      expect(find.text('superadmin'), findsWidgets);
      expect(find.text('ระงับบัญชี'), findsNothing);
      expect(find.text('เปลี่ยนสิทธิ์'), findsNothing);
      await tester.pumpWidget(const MaterialApp(home: AdminAccountDetailPage(key: ValueKey(62), accountId: 62, isSuperAdmin: false)));
      await settle(tester);
      expect(find.text('ระงับบัญชี'), findsOneWidget);
      expect(find.text('เปลี่ยนสิทธิ์'), findsNothing);
      await tester.pumpWidget(const MaterialApp(home: AdminAccountDetailPage(key: ValueKey(63), accountId: 63, isSuperAdmin: false)));
      await settle(tester);
      expect(find.text('คืนสิทธิ์บัญชี'), findsOneWidget);
    });
    await path.step('SR', 'superadmin: เปิดบัญชีที่สมาชิกลบเอง (ยืนยัน) → status=active · ระงับ superadmin ได้ · เซิร์ฟเวอร์ตอบ 403 SUPERADMIN_REQUIRED → แสดงข้อความ', () async {
      await tester.pumpWidget(const MaterialApp(home: AdminAccountDetailPage(key: ValueKey('s60'), accountId: 60, isSuperAdmin: true)));
      await settle(tester);
      await tapText(tester, 'เปิดบัญชีที่สมาชิกลบเอง');
      await tester.tap(find.widgetWithText(TextButton, 'เปิดบัญชี'));
      await settle(tester);
      expect(be.bodies['POST /biddee/admin/accounts/60/status'], {'status': 'active'});
      await tester.pumpWidget(const MaterialApp(home: AdminAccountDetailPage(key: ValueKey('s61'), accountId: 61, isSuperAdmin: true)));
      await settle(tester);
      expect(find.text('ระงับบัญชี'), findsOneWidget);
      await tester.pumpWidget(const MaterialApp(home: AdminAccountDetailPage(key: ValueKey('s62'), accountId: 62, isSuperAdmin: true)));
      await settle(tester);
      await tapText(tester, 'เปลี่ยนสิทธิ์');
      await tester.tap(find.byKey(const ValueKey('role-superadmin')));
      await settle(tester);
      await tester.tap(find.widgetWithText(TextButton, 'ตั้งเป็นsuperadmin'));
      await settle(tester);
      expect(be.bodies['PUT /biddee/admin/accounts/62/role'], {'role': 'superadmin'});
      expect(find.text('คำสั่งนี้ทำได้เฉพาะ superadmin'), findsOneWidget);
    });
  });

  flowTest(6, 'M2', 'สมาชิก: บัญชีของตัวเองไม่มีปุ่มระงับ/ถอนสิทธิ์ · เซิร์ฟเวอร์ปฏิเสธ → ข้อความไทย', (tester, path) async {
    phoneScreen(tester);
    be.routes['GET /biddee/admin/accounts/1'] = accountRow(1, role: 'admin', self: true);
    be.routes['GET /biddee/admin/accounts/52'] = accountRow(52);
    be.errors['POST /biddee/admin/accounts/52/clear-email'] = (403, 'FORBIDDEN', 'เฉพาะผู้ดูแลระบบเท่านั้น');
    await path.step('MD', 'บัญชีของคุณ: มีป้าย "บัญชีของคุณ" ไม่มีปุ่มระงับ/ถอนสิทธิ์', () async {
      await tester.pumpWidget(const MaterialApp(home: AdminAccountDetailPage(accountId: 1)));
      await settle(tester);
      expect(find.text('บัญชีของคุณ'), findsOneWidget);
      expect(find.text('ระงับบัญชี'), findsNothing);
      expect(find.text('ถอนสิทธิ์แอดมิน'), findsNothing);
    });
    await path.step('MA', 'ล้างอีเมล (ยืนยันก่อน) แต่เซิร์ฟเวอร์ปฏิเสธ → แสดงข้อความจากเซิร์ฟเวอร์', () async {
      await tester.pumpWidget(const MaterialApp(home: AdminAccountDetailPage(key: ValueKey(52), accountId: 52)));
      await settle(tester);
      await tapText(tester, 'ล้างอีเมล');
      await tester.tap(find.widgetWithText(TextButton, 'ล้างอีเมล'));
      await settle(tester);
      expect(be.called('POST /biddee/admin/accounts/52/clear-email'), isTrue);
      expect(find.text('เฉพาะผู้ดูแลระบบเท่านั้น'), findsOneWidget);
    });
  });

  Map<String, Object?> winnerRow(int auctionId,
          {String status = 'announced', String? erp, String? reason, Map<String, Object?>? actions, int? resultId, int? superseded}) =>
      {
        'id': auctionId,
        'product_id': auctionId + 1,
        'type': 'AS01',
        'title': 'สินค้า $auctionId',
        'description': '',
        'images': <String>[],
        'ends_at': '2026-12-04T18:00:00+07:00',
        'bid_count': 3,
        'bidder_count': 2,
        'winner': {
          'customer_id': 4101,
          'name': 'สมชาย ใจดี',
          // 8 ธ.ค. 2026: เบอร์ปิดบังจากเซิร์ฟเวอร์ · ดูเต็มที่ reveal-phone
          'phone': '******5678',
          'phone_masked': '******5678',
          'can_reveal_phone': true,
          'email': null,
          'address': '1/2 ถนนสุขุมวิท แขวงคลองเตย เขตคลองเตย กรุงเทพมหานคร 10110',
          'amount': 1500,
          'bid_id': 77,
          'announced_at': '2026-12-04T18:05:00+07:00',
          'result_id': resultId ?? auctionId - 990,
          'status': status,
          if (actions != null) 'actions': actions,
          if (actions != null) 'version': 2,
          'superseded_by_result_id': superseded,
          'erp_po_ref': erp,
          'cancelled_at': status == 'cancelled' ? '2026-12-05T09:00:00+07:00' : null,
          'cancel_reason': reason,
        },
      };

  flowTest(6, 'M3', 'ผู้ชนะ: เลขเอกสาร ERP + ที่อยู่จัดรูปแบบ → ยกเลิกผล (ใส่เหตุผล ยืนยัน) → ย้ายไปแท็บยกเลิกแล้ว', (tester, path) async {
    phoneScreen(tester);
    var cancelled = false;
    be.routes['GET /biddee/admin/winners'] = () => [];
    // ประกาศแล้ว / ยกเลิกแล้ว ตามสถานะ (เส้นทางเดียวกัน ต่างที่ query)
    be.install();
    final announced = [winnerRow(1000, erp: 'PO-2026-0001'), winnerRow(1001)];
    ApiClient.instance = ApiClient(client: MockClient((req) async {
      final path = req.url.path.replaceFirst('/api/v1', '');
      be.calls.add('${req.method} $path${req.url.query.isEmpty ? '' : '?${req.url.query}'}');
      if (req.body.isNotEmpty) be.bodies['${req.method} $path'] = Map<String, dynamic>.from(jsonDecode(req.body) as Map);
      Object? data = <Object>[];
      if (path == '/biddee/admin/winners') {
        final st = req.url.queryParameters['status'];
        if (st == 'announced') data = cancelled ? [announced[1]] : announced;
        if (st == 'cancelled') data = cancelled ? [winnerRow(1000, status: 'cancelled', erp: 'PO-2026-0001', reason: 'ผู้ชนะไม่รับสินค้า')] : [];
      } else if (path == '/biddee/admin/winners/10/reveal-phone') {
        data = {'result_id': 10, 'phone': '0812345678'};
      } else if (path == '/biddee/admin/winners/10/cancel') {
        cancelled = true;
        data = {'result_id': 10, 'auction_id': 1000, 'status': 'cancelled', 'cancelled_at': '2026-12-05T09:00:00+07:00', 'cancel_reason': 'ผู้ชนะไม่รับสินค้า'};
      }
      return AdminBackend._json(200, {'ok': true, 'data': data});
    }));

    await path.step('WE', 'การ์ดผู้ชนะแสดงเลขเอกสาร ERP (ยังไม่ออกแสดง "ยังไม่ออก") · รายละเอียดแสดงที่อยู่ที่เซิร์ฟเวอร์จัดรูปแบบ', () async {
      await tester.pumpWidget(const MaterialApp(home: WinnerManagementPage()));
      await settle(tester);
      expect(find.text('เอกสาร ERP: PO-2026-0001'), findsOneWidget);
      expect(find.text('เอกสาร ERP: ยังไม่ออก'), findsOneWidget);
      expect(find.textContaining('ยกเลิกแล้ว (0)'), findsOneWidget);
      await tester.tap(find.text('สินค้า 1000'));
      await settle(tester);
      expect(find.text('1/2 ถนนสุขุมวิท แขวงคลองเตย เขตคลองเตย กรุงเทพมหานคร 10110'), findsOneWidget);
      expect(find.text('PO-2026-0001'), findsOneWidget);
    });
    await path.step('WP', 'เบอร์ผู้ชนะแสดงแบบปิดบัง · กด "ดูเบอร์" → POST reveal-phone → เบอร์เต็มพร้อมปุ่มคัดลอก/โทร', () async {
      expect(find.text('******5678'), findsOneWidget);
      expect(find.text('0812345678'), findsNothing);
      await tester.tap(find.byKey(const ValueKey('winner-phone-reveal')));
      await settle(tester);
      expect(be.called('POST /biddee/admin/winners/10/reveal-phone'), isTrue);
      expect(find.text('0812345678'), findsOneWidget);
      expect(find.byKey(const ValueKey('winner-phone-copy')), findsOneWidget);
      expect(find.byKey(const ValueKey('winner-phone-call')), findsOneWidget);
      expect(find.byKey(const ValueKey('winner-phone-reveal')), findsNothing);
    });
    await path.step('WX', 'กด "ยกเลิกผลประมูล" → เหตุผลสั้นเกินไม่ส่ง → ใส่เหตุผล ยืนยัน → POST cancel → ย้ายไปแท็บยกเลิกแล้ว', () async {
      await scrollTo(tester, find.text('ยกเลิกผลประมูล'));
      await tester.tap(find.text('ยกเลิกผลประมูล'));
      await settle(tester);
      expect(find.textContaining('คืนผลให้ผู้ชนะเดิมหรือประกาศผู้เสนอถัดไปได้ภายหลัง'), findsOneWidget);
      await tester.enterText(find.byKey(const ValueKey('cancel-reason')), 'ไม');
      await tester.tap(find.text('ยืนยันยกเลิกผล'));
      await settle(tester);
      expect(find.text('กรุณาใส่เหตุผลอย่างน้อย 3 ตัวอักษร'), findsOneWidget);
      expect(be.called('POST /biddee/admin/winners/10/cancel'), isFalse);
      await tester.enterText(find.byKey(const ValueKey('cancel-reason')), 'ผู้ชนะไม่รับสินค้า');
      await tester.tap(find.text('ยืนยันยกเลิกผล'));
      await settle(tester);
      expect(be.bodies['POST /biddee/admin/winners/10/cancel'], {'reason': 'ผู้ชนะไม่รับสินค้า'});
      expect(find.text('รายละเอียดผู้ชนะ'), findsNothing, reason: 'ปิดป๊อปอัปรายละเอียดแล้ว');
      expect(find.byType(WinnerManagementPage), findsOneWidget);
      expect(find.textContaining('ยกเลิกแล้ว (1)'), findsOneWidget);
      await tester.ensureVisible(find.textContaining('ยกเลิกแล้ว (1)'));
      await tester.pump();
      await tester.tap(find.textContaining('ยกเลิกแล้ว (1)'));
      await settle(tester);
      expect(find.text('เหตุผลที่ยกเลิก: ผู้ชนะไม่รับสินค้า'), findsOneWidget);
    });
  });

  flowTest(6, 'M3R', 'ผู้ชนะ (ยกเลิกแบบย้อนได้): แท็บยกเลิกแล้ว → คืนผล (เหตุผลบังคับ) · ประกาศผู้เสนอถัดไป (ยืนยัน เห็นผู้ชนะใหม่) · ประวัติ · AS03 แสดงเหตุผลที่ประกาศถัดไปไม่ได้', (tester, path) async {
    phoneScreen(tester);
    const both = {'can_cancel': false, 'can_restore': true, 'can_announce_next': true, 'next_disabled_reason': null,
      'next_candidate': {'customer_id': 4102, 'bid_id': 55, 'amount': 1200}};
    const as03 = {'can_cancel': false, 'can_restore': true, 'can_announce_next': false, 'next_disabled_reason': 'ประมูลแบบลดจำนวน (AS03) ไม่มีผู้เสนอถัดไป'};
    var restored = false;
    var nexted = false;
    ApiClient.instance = ApiClient(client: MockClient((req) async {
      final path = req.url.path.replaceFirst('/api/v1', '');
      be.calls.add('${req.method} $path');
      if (req.body.isNotEmpty) be.bodies['${req.method} $path'] = Map<String, dynamic>.from(jsonDecode(req.body) as Map);
      Object? data = <Object>[];
      if (path == '/biddee/admin/winners') {
        final st = req.url.queryParameters['status'];
        if (st == 'announced') data = [if (restored) winnerRow(2000), if (nexted) winnerRow(2001, resultId: 77)];
        if (st == 'cancelled') {
          data = [
            if (!restored) winnerRow(2000, status: 'cancelled', reason: 'ติดต่อไม่ได้', actions: both),
            winnerRow(2001, status: 'cancelled', reason: 'ไม่รับของ',
                actions: nexted ? {'can_cancel': false, 'can_restore': false, 'can_announce_next': false} : both, superseded: nexted ? 77 : null),
            winnerRow(2002, status: 'cancelled', reason: 'ยกเลิกทดสอบ', actions: as03),
          ];
        }
      } else if (path == '/biddee/admin/winners/1010/restore') {
        restored = true;
        data = {'result_id': 1010, 'auction_id': 2000, 'status': 'announced', 'version': 3, 'actions': {'can_cancel': true}};
      } else if (path == '/biddee/admin/winners/1011/next') {
        nexted = true;
        data = {'result_id': 77, 'auction_id': 2001, 'status': 'announced', 'version': 1, 'replaces_result_id': 1011};
      } else if (path == '/biddee/admin/winners/1011/history') {
        data = {
          'auction_id': 2001,
          'result': {'result_id': 1011, 'status': 'cancelled', 'version': 3},
          'results': [],
          'events': [
            {'id': 3, 'result_id': 1011, 'event': 'next_announced', 'version': 3, 'actor': {'type': 'account', 'customer_id': 4152, 'name': 'แอดมินแอป'}, 'reason': null, 'meta': {'previous_result_id': 1011}, 'created_at': '2026-12-08T11:00:00+07:00'},
            {'id': 1, 'result_id': 1011, 'event': 'cancelled', 'version': 2, 'actor': {'type': 'admin', 'id': 1, 'name': 'หลังบ้าน'}, 'reason': 'ไม่รับของ', 'meta': {'returned_coupons': [5, 6]}, 'created_at': '2026-12-08T10:00:00+07:00'},
          ],
        };
      }
      return AdminBackend._json(200, {'ok': true, 'data': data});
    }));

    Future<void> openCancelled(String title) async {
      await tester.pumpWidget(const SizedBox());
      await tester.pumpWidget(MaterialApp(key: UniqueKey(), home: const WinnerManagementPage()));
      await settle(tester);
      await tester.ensureVisible(find.textContaining('ยกเลิกแล้ว ('));
      await tester.pump();
      await tester.tap(find.textContaining('ยกเลิกแล้ว ('));
      await settle(tester);
      if (find.text(title).hitTestable().evaluate().isEmpty) {
        await tester.dragUntilVisible(find.text(title), find.byType(ListView).last, const Offset(0, -200));
      }
      await tester.tap(find.text(title).hitTestable());
      await settle(tester);
    }

    await path.step('WR', 'ผลที่ยกเลิก: ไม่มีปุ่มยกเลิก มีปุ่มคืนผล · เหตุผลว่างไม่ส่ง · ใส่เหตุผล → POST restore → ย้ายไปแท็บประกาศแล้ว', () async {
      await openCancelled('สินค้า 2000');
      expect(find.byKey(const ValueKey('result-cancel')), findsNothing);
      await scrollTo(tester, find.byKey(const ValueKey('result-restore')));
      await tester.tap(find.byKey(const ValueKey('result-restore')));
      await settle(tester);
      await tester.tap(find.widgetWithText(TextButton, 'ยืนยันคืนผล'));
      await settle(tester);
      expect(find.text('กรุณาใส่เหตุผลอย่างน้อย 3 ตัวอักษร'), findsOneWidget);
      expect(be.called('POST /biddee/admin/winners/1010/restore'), isFalse);
      await tester.enterText(find.byKey(const ValueKey('admin-prompt-field')), 'ผู้ชนะติดต่อกลับมาแล้ว');
      await tester.tap(find.widgetWithText(TextButton, 'ยืนยันคืนผล'));
      await settle(tester);
      expect(be.bodies['POST /biddee/admin/winners/1010/restore'], {'reason': 'ผู้ชนะติดต่อกลับมาแล้ว'});
      expect(find.text('รายละเอียดผู้ชนะ'), findsNothing);
      expect(find.text('คืนผลประมูลแล้ว'), findsOneWidget);
      expect(find.textContaining('ประกาศแล้ว (1)'), findsOneWidget);
    });
    await path.step('WN', 'ประกาศผู้เสนอถัดไป: ยืนยันเห็น "สมาชิก #4102" และยอด → POST next (เหตุผลว่าง = null) → ผลเดิมขึ้น "ประกาศผู้เสนอถัดไปแทนแล้ว" ไม่มีปุ่มคืนผล', () async {
      await openCancelled('สินค้า 2001');
      await scrollTo(tester, find.byKey(const ValueKey('result-next')));
      await tester.tap(find.byKey(const ValueKey('result-next')));
      await settle(tester);
      expect(find.textContaining('สมาชิก #4102'), findsOneWidget);
      expect(find.textContaining('1,200'), findsOneWidget);
      await tester.tap(find.widgetWithText(TextButton, 'ยืนยันประกาศ'));
      await settle(tester);
      expect(be.bodies['POST /biddee/admin/winners/1011/next'], {'reason': null});
      expect(find.text('ประกาศผู้เสนอถัดไปแล้ว'), findsOneWidget);
      await clearSnack(tester);
      await scrollTo(tester, find.text('สินค้า 2001'));
      await tester.tap(find.text('สินค้า 2001').last);
      await settle(tester);
      expect(find.textContaining('ประกาศผู้เสนอถัดไปแทนแล้ว'), findsOneWidget);
      expect(find.byKey(const ValueKey('result-restore')), findsNothing);
      expect(find.byKey(const ValueKey('result-next')), findsNothing);
    });
    await path.step('WH', 'ประวัติ: ใหม่สุดก่อน · ผู้ทำ เหตุผล คูปองที่คืน', () async {
      await scrollTo(tester, find.byKey(const ValueKey('result-history')));
      await tester.tap(find.byKey(const ValueKey('result-history')));
      await settle(tester);
      expect(be.called('GET /biddee/admin/winners/1011/history'), isTrue);
      expect(find.text('ประกาศผู้เสนอถัดไป · รุ่น 3'), findsOneWidget);
      expect(find.text('ยกเลิกผล · รุ่น 2'), findsOneWidget);
      expect(find.textContaining('แอดมินแอป'), findsOneWidget);
      expect(find.text('เหตุผล: ไม่รับของ'), findsOneWidget);
      expect(find.text('คืนคูปอง 2 ใบ'), findsOneWidget);
      await tester.tap(find.widgetWithText(TextButton, 'ปิด'));
      await settle(tester);
    });
    await path.step('WN', 'AS03: ไม่มีปุ่มประกาศผู้เสนอถัดไป แสดงเหตุผลจากเซิร์ฟเวอร์ · ยังคืนผลได้', () async {
      await openCancelled('สินค้า 2002');
      expect(find.byKey(const ValueKey('result-next')), findsNothing);
      expect(find.textContaining('ประมูลแบบลดจำนวน (AS03) ไม่มีผู้เสนอถัดไป'), findsOneWidget);
      expect(find.byKey(const ValueKey('result-restore')), findsOneWidget);
    });
  });

  flowTest(6, 'M4', 'สินค้าไม่ทราบผู้ขาย: รายการ → ตั้งผู้ขายด้วยเลขสมาชิก · ไม่พบเลข → ข้อความไทย', (tester, path) async {
    phoneScreen(tester);
    var rows = [
      {'id': 300, 'product_id': 301, 'type': 'AS01', 'title': 'โต๊ะไม้เก่า', 'images': [], 'ends_at': '2026-11-01T18:00:00+07:00', 'seller_unresolved': true, 'seller_name': null},
    ];
    be.routes['GET /biddee/admin/products'] = () => rows;
    be.errors['POST /biddee/admin/products/301/seller'] = (404, 'SELLER_NOT_FOUND', 'ไม่พบสมาชิกเลขนี้');
    await path.step('SU', 'เปิดหน้า → GET products?status=approved&seller_unresolved=1 แสดงสินค้า', () async {
      await tester.pumpWidget(const MaterialApp(home: AdminUnresolvedSellerPage()));
      await settle(tester);
      expect(be.calls.first, contains('seller_unresolved=1'));
      expect(be.calls.first, contains('status=approved'));
      expect(find.text('โต๊ะไม้เก่า'), findsOneWidget);
    });
    await path.step('SA', 'ตั้งผู้ขายเลข 9999 → เซิร์ฟเวอร์ไม่พบ แสดงข้อความ · เลข 1795 ผ่าน → แจ้งชื่อผู้ขาย รายการว่าง', () async {
      await tester.tap(find.widgetWithText(TextButton, 'ตั้งผู้ขาย'));
      await settle(tester);
      await tester.enterText(find.byKey(const ValueKey('admin-prompt-field')), '9999');
      await tester.tap(find.widgetWithText(TextButton, 'ตั้งผู้ขาย').last);
      await settle(tester);
      expect(be.bodies['POST /biddee/admin/products/301/seller'], {'customer_no': 9999});
      expect(find.text('ไม่พบสมาชิกเลขนี้'), findsOneWidget);
      be.errors.clear();
      be.routes['POST /biddee/admin/products/301/seller'] = () {
        rows = [];
        return {'id': 300, 'product_id': 301, 'title': 'โต๊ะไม้เก่า', 'seller_name': 'ร้านของเก่า', 'seller_unresolved': false};
      };
      await tester.tap(find.widgetWithText(TextButton, 'ตั้งผู้ขาย'));
      await settle(tester);
      await tester.enterText(find.byKey(const ValueKey('admin-prompt-field')), '1795');
      await tester.tap(find.widgetWithText(TextButton, 'ตั้งผู้ขาย').last);
      await settle(tester);
      expect(be.bodies['POST /biddee/admin/products/301/seller'], {'customer_no': 1795});
      expect(find.textContaining('ร้านของเก่า'), findsOneWidget);
      expect(find.text('ไม่มีสินค้าที่ไม่ทราบผู้ขาย'), findsOneWidget);
    });
  });

  Map<String, Object?> couponRow(int id, {String status = 'active', String type = 'special', String? code}) => {
        'id': id, 'name': 'ลด 10% ต้อนรับ', 'description': null, 'type': type, 'claim_code': code,
        'discount_type': 'percent', 'discount_value': '10.00', 'min_purchase_amount': '500.00', 'max_discount_amount': null,
        'valid_days': 30, 'starts_at': null, 'ends_at': null, 'total_limit': null, 'per_account_limit': 1,
        'status': status, 'available_now': status == 'active', 'issued_count': 4, 'created_at': '2026-12-01T10:00:00+07:00',
      };

  Map<String, Object?> redemptionRow(int id, {String status = 'active'}) => {
        'id': id, 'code': 'CP-$id', 'status': status, 'expires_at': '2026-12-31T23:59:00+07:00', 'used_at': null,
        'used_in_order_ref': null, 'discount_amount': null,
        'coupon': {'id': 7, 'name': 'ลด 10% ต้อนรับ'},
        'account': {'id': 52, 'customer_id': 4152, 'display_name': 'สมาชิก 52', 'phone_masked': '******5252'},
      };

  flowTest(6, 'M5', 'คูปอง: รายการ → ปิดแจก → สร้าง (ตรวจช่องก่อนส่ง) → แจกให้สมาชิก → คูปองที่ออกแล้ว ยกเลิก/บันทึกใช้', (tester, path) async {
    phoneScreen(tester);
    var coupon = couponRow(7);
    be.routes['GET /biddee/admin/coupons'] = () => [coupon];
    be.routes['POST /biddee/admin/coupons/7/status'] = () => coupon = couponRow(7, status: 'inactive');
    be.routes['POST /biddee/admin/coupons'] = () => couponRow(8, type: 'promotion', code: 'NEWYEAR');
    be.routes['POST /biddee/admin/coupons/7/issue'] = {'issued': 2, 'skipped': 1};
    var reds = [redemptionRow(90), redemptionRow(91)];
    be.routes['GET /biddee/admin/coupon-redemptions'] = () => reds;
    be.routes['POST /biddee/admin/coupon-redemptions/90/cancel'] = () {
      reds = [redemptionRow(91)];
      return redemptionRow(90, status: 'cancelled');
    };
    be.routes['POST /biddee/admin/coupon-redemptions/91/use'] = () {
      reds = [];
      return {...redemptionRow(91, status: 'used'), 'discount_amount': '80.00', 'used_in_order_ref': 'POS-1'};
    };

    await path.step('KC', 'รายการคูปองแสดงส่วนลด (ค่าตัวเลขเป็นข้อความก็อ่านได้) · ปิดแจก (ยืนยัน) → status=inactive · สร้างคูปองโปรโมชันต้องมีรหัส', () async {
      await tester.pumpWidget(const MaterialApp(home: AdminCouponsPage()));
      await settle(tester);
      expect(find.text('ลด 10% ต้อนรับ'), findsOneWidget);
      expect(find.text('ลด 10%'), findsOneWidget);
      expect(find.text('เปิดแจก'), findsWidgets);
      await tester.tap(find.byKey(const ValueKey('coupon-actions-7')));
      await settle(tester);
      await tester.tap(find.text('ปิดแจก').last);
      await settle(tester);
      expect(find.textContaining('ใบที่ออกไปแล้วยังใช้ได้'), findsOneWidget);
      await tester.tap(find.widgetWithText(TextButton, 'ปิดแจก'));
      await settle(tester);
      expect(be.bodies['POST /biddee/admin/coupons/7/status'], {'status': 'inactive'});
      expect(find.text('ปิดแจก'), findsWidgets);

      await clearSnack(tester);
      await tester.tap(find.byKey(const ValueKey('coupon-create')));
      await settle(tester);
      expect(find.byType(AdminCouponFormPage), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('coupon-type')));
      await settle(tester);
      await tester.tap(find.text('โปรโมชัน (กรอกรหัส)').last);
      await settle(tester);
      await tester.enterText(find.byKey(const ValueKey('coupon-name')), 'ปีใหม่ลด 120');
      await tester.enterText(find.byKey(const ValueKey('coupon-value')), '120');
      await scrollTo(tester, find.byKey(const ValueKey('coupon-save')));
      await tester.tap(find.byKey(const ValueKey('coupon-save')));
      await settle(tester);
      expect(find.text('คูปองโปรโมชันต้องมีรหัส'), findsOneWidget);
      expect(find.text('เปอร์เซ็นต์ต้องไม่เกิน 100'), findsOneWidget);
      expect(be.called('POST /biddee/admin/coupons '), isFalse);
      await tester.enterText(find.byKey(const ValueKey('coupon-claim-code')), 'newyear');
      await tester.enterText(find.byKey(const ValueKey('coupon-value')), '20');
      // ช่วงเวลาแจก (เท่าเว็บ "เริ่มแจก"/"หยุดแจก"): เลือกวัน → เวลา · หยุดแจกเริ่มที่ 23:59 ของวันเริ่ม
      await scrollTo(tester, find.byKey(const ValueKey('coupon-starts-at')));
      expect(find.text('ไม่กำหนด'), findsNWidgets(2));
      await tester.tap(find.byKey(const ValueKey('coupon-starts-at')));
      await settle(tester);
      await tester.tap(find.text('OK'));
      await settle(tester);
      await tester.tap(find.text('OK'));
      await settle(tester);
      await tester.tap(find.byKey(const ValueKey('coupon-ends-at')));
      await settle(tester);
      await tester.tap(find.text('OK'));
      await settle(tester);
      await tester.tap(find.text('OK'));
      await settle(tester);
      expect(find.text('ไม่กำหนด'), findsNothing);
      await scrollTo(tester, find.byKey(const ValueKey('coupon-save')));
      await tester.tap(find.byKey(const ValueKey('coupon-save')));
      await settle(tester);
      final body = be.bodies['POST /biddee/admin/coupons']!;
      expect(body['name'], 'ปีใหม่ลด 120');
      expect(body['type'], 'promotion');
      expect(body['claim_code'], 'NEWYEAR');
      expect(body['discount_type'], 'percent');
      expect(body['discount_value'], 20);
      expect(body.containsKey('valid_days'), isFalse, reason: 'ไม่กรอก = ไม่ส่ง ให้เซิร์ฟเวอร์ใช้ค่าเริ่มต้น');
      final starts = DateTime.parse(body['starts_at'] as String);
      final ends = DateTime.parse(body['ends_at'] as String);
      expect(starts.isUtc && ends.isUtc, isTrue, reason: 'ส่งเวลาแบบมีเขตเวลา');
      expect(ends.isAfter(starts), isTrue);
      expect(ends.toLocal().hour, 23);
      expect(find.byType(AdminCouponFormPage), findsNothing);
      expect(find.text('สร้างคูปองแล้ว'), findsOneWidget);
    });
    await path.step('KI', 'แจกให้สมาชิก: ค้นด้วยเบอร์บางส่วน (เฉพาะบัญชีใช้งาน) → ติ๊กเลือก/เอาออก → ยืนยัน → account_ids → แจ้งได้/ข้าม', () async {
      coupon = couponRow(7);
      be.routes['GET /biddee/admin/accounts'] = () => [accountRow(52), accountRow(53), accountRow(54)];
      await tester.drag(find.byType(ListView).first, const Offset(0, 300));
      await settle(tester);
      await tester.tap(find.byKey(const ValueKey('coupon-actions-7')));
      await settle(tester);
      await tester.tap(find.text('แจกให้สมาชิก'));
      await settle(tester);
      expect(find.byType(AdminCouponIssuePage), findsOneWidget);
      expect(find.text('ค้นสมาชิกที่จะแจกคูปอง'), findsOneWidget);
      expect(tester.widget<ElevatedButton>(find.byKey(const ValueKey('coupon-issue-send'))).onPressed, isNull);
      await tester.enterText(find.descendant(of: find.byKey(const ValueKey('coupon-issue-search')), matching: find.byType(TextField)), '5252');
      await tester.testTextInput.receiveAction(TextInputAction.search);
      await settle(tester);
      expect(be.calls.any((c) => c.startsWith('GET /biddee/admin/accounts') && c.contains('q=5252') && c.contains('status=active')), isTrue);
      await tester.tap(find.byKey(const ValueKey('coupon-issue-account-52')));
      await tester.tap(find.byKey(const ValueKey('coupon-issue-account-53')));
      await tester.tap(find.byKey(const ValueKey('coupon-issue-account-54')));
      await settle(tester);
      // เอาออกจากชิปด้านบน
      await tester.tap(find.descendant(of: find.byKey(const ValueKey('coupon-issue-chip-54')), matching: find.byTooltip('เอาออก')));
      await settle(tester);
      expect(find.text('แจกให้ 2 คน'), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('coupon-issue-send')));
      await settle(tester);
      await tester.tap(find.widgetWithText(TextButton, 'แจก'));
      await settle(tester);
      expect(be.bodies['POST /biddee/admin/coupons/7/issue'], {'account_ids': [52, 53]});
      expect(find.byType(AdminCouponIssuePage), findsNothing);
      expect(find.text('แจกแล้ว 2 คน · ข้าม 1 คน'), findsOneWidget);
    });
    await path.step('KR', 'แท็บคูปองที่ออกแล้ว (ค่าเริ่มต้น: ใช้ได้) · ยกเลิกใบ 90 (ยืนยัน) · บันทึกใช้ใบ 91 ยอด 800 เอกสาร POS-1', () async {
      await tester.tap(find.text('คูปองที่ออกแล้ว'));
      await settle(tester);
      expect(be.calls.any((c) => c.startsWith('GET /biddee/admin/coupon-redemptions') && c.contains('status=active')), isTrue);
      expect(find.text('CP-90'), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('redemption-actions-90')));
      await settle(tester);
      await tester.tap(find.text('ยกเลิกคูปอง').last);
      await settle(tester);
      await tester.tap(find.widgetWithText(TextButton, 'ยกเลิกคูปอง'));
      await settle(tester);
      expect(be.called('POST /biddee/admin/coupon-redemptions/90/cancel'), isTrue);
      expect(find.text('CP-90'), findsNothing);
      await tester.tap(find.byKey(const ValueKey('redemption-actions-91')));
      await settle(tester);
      await tester.tap(find.text('บันทึกว่าใช้แล้ว'));
      await settle(tester);
      await tester.enterText(find.byKey(const ValueKey('admin-prompt-field')), '800');
      await tester.tap(find.widgetWithText(TextButton, 'ถัดไป'));
      await settle(tester);
      await tester.enterText(find.byKey(const ValueKey('admin-prompt-field')), 'POS-1');
      await tester.tap(find.widgetWithText(TextButton, 'บันทึก'));
      await settle(tester);
      expect(be.bodies['POST /biddee/admin/coupon-redemptions/91/use'], {'amount': 800.0, 'order_ref': 'POS-1'});
      expect(find.text('บันทึกการใช้แล้ว ส่วนลด 80.00 บาท'), findsOneWidget);
      expect(find.text('ไม่พบคูปองที่ออกแล้ว'), findsOneWidget);
    });
  });

  Map<String, Object?> campaignRow(int id, {String status = 'draft', int recipients = 0}) => {
        'id': id, 'name': 'โปรปีใหม่ $id', 'segment': 'members', 'segment_label': 'สมาชิกทั้งหมด',
        'title': 'ลดทั้งร้าน', 'body': 'ประมูลวันนี้ลด 10%', 'auction_id': null, 'status': status,
        'scheduled_at': status == 'scheduled' ? '2026-12-31T09:00:00+07:00' : null,
        'sent_at': status == 'sent' ? '2026-12-05T10:00:00+07:00' : null,
        'recipients_count': recipients, 'failed_count': 0, 'created_at': '2026-12-05T09:00:00+07:00',
      };

  flowTest(6, 'M6', 'แคมเปญ push: สร้างร่าง (เลือกกลุ่มที่นับคนยินยอม) → ส่งทันที (ยืนยัน) → ยกเลิกที่ตั้งเวลา', (tester, path) async {
    phoneScreen(tester);
    var rows = [campaignRow(5, status: 'scheduled')];
    be.routes['GET /biddee/admin/campaigns'] = () => rows;
    be.routes['GET /biddee/admin/campaigns/segments'] = [
      {'key': 'members', 'label': 'สมาชิกทั้งหมด', 'count': 120},
      {'key': 'bidders_30d', 'label': 'เคยประมูลใน 30 วัน', 'count': 40},
    ];
    be.routes['POST /biddee/admin/campaigns'] = () {
      rows = [campaignRow(6), ...rows];
      return campaignRow(6);
    };
    be.routes['POST /biddee/admin/campaigns/6/send'] = () {
      rows = [campaignRow(6, status: 'sent', recipients: 40), rows[1]];
      return rows.first;
    };
    be.routes['POST /biddee/admin/campaigns/5/cancel'] = () {
      rows = [rows.first, campaignRow(5, status: 'cancelled')];
      return rows.last;
    };

    await path.step('PC', 'สร้าง: ช่องว่างไม่ส่ง · เลือก "เคยประมูลใน 30 วัน (40 คน)" ใส่เลขประมูล → POST campaigns ไม่มี scheduled_at = ร่าง', () async {
      await tester.pumpWidget(const MaterialApp(home: AdminCampaignsPage()));
      await settle(tester);
      expect(find.text('โปรปีใหม่ 5'), findsOneWidget);
      expect(find.textContaining('ส่งตามเวลา'), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('campaign-create')));
      await settle(tester);
      expect(find.text('สมาชิกทั้งหมด (120 คน)'), findsOneWidget);
      await scrollTo(tester, find.byKey(const ValueKey('campaign-save')));
      await tester.tap(find.byKey(const ValueKey('campaign-save')));
      await settle(tester);
      expect(find.text('กรุณากรอกหัวข้อ'), findsOneWidget);
      await tester.enterText(find.byKey(const ValueKey('campaign-name')), 'โปรปีใหม่ 6');
      await tester.tap(find.byKey(const ValueKey('campaign-segment')));
      await settle(tester);
      await tester.tap(find.text('เคยประมูลใน 30 วัน (40 คน)').last);
      await settle(tester);
      await tester.enterText(find.byKey(const ValueKey('campaign-title')), ' ลดทั้งร้าน ');
      await tester.enterText(find.byKey(const ValueKey('campaign-body')), 'ประมูลวันนี้ลด 10%');
      await tester.enterText(find.byKey(const ValueKey('campaign-auction')), '1234');
      await scrollTo(tester, find.byKey(const ValueKey('campaign-save')));
      expect(find.text('บันทึกร่าง'), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('campaign-save')));
      await settle(tester);
      expect(be.bodies['POST /biddee/admin/campaigns'], {
        'name': 'โปรปีใหม่ 6', 'segment': 'bidders_30d', 'title': 'ลดทั้งร้าน', 'body': 'ประมูลวันนี้ลด 10%',
        'legacy_quotation_id': 1234, 'scheduled_at': null,
      });
      expect(find.text('บันทึกร่างแล้ว'), findsOneWidget);
      expect(find.text('โปรปีใหม่ 6'), findsOneWidget);
    });
    await path.step('PS', 'ร่าง → "ส่งทันที" ยืนยันเห็นกลุ่มผู้รับและข้อความ → POST send → แจ้งจำนวนผู้รับ', () async {
      await tester.tap(find.byKey(const ValueKey('campaign-actions-6')));
      await settle(tester);
      await tester.tap(find.text('ส่งทันที'));
      await settle(tester);
      expect(find.textContaining('ส่งแล้วเรียกคืนไม่ได้'), findsOneWidget);
      await tester.tap(find.widgetWithText(TextButton, 'ส่งเลย'));
      await settle(tester);
      expect(be.called('POST /biddee/admin/campaigns/6/send'), isTrue);
      expect(find.text('ส่งแล้ว 40 คน'), findsOneWidget);
      expect(find.byKey(const ValueKey('campaign-actions-6')), findsNothing, reason: 'ส่งแล้วแก้/ส่งซ้ำไม่ได้');
    });
    await path.step('PX', 'ที่ตั้งเวลาไว้ → "ยกเลิกแคมเปญ" (ยืนยัน) → POST cancel → สถานะยกเลิก', () async {
      await clearSnack(tester);
      await tester.tap(find.byKey(const ValueKey('campaign-actions-5')));
      await settle(tester);
      await tester.tap(find.text('ยกเลิกแคมเปญ').last);
      await settle(tester);
      await tester.tap(find.widgetWithText(TextButton, 'ยกเลิกแคมเปญ'));
      await settle(tester);
      expect(be.called('POST /biddee/admin/campaigns/5/cancel'), isTrue);
      expect(find.text('ยกเลิก'), findsWidgets);
      expect(find.byKey(const ValueKey('campaign-actions-5')), findsNothing);
    });
  });

  flowTest(6, 'M7', 'ตั้งค่าระบบ: ปิดบริการ + เบอร์ยกเว้น → หยุดส่ง SMS ใส่เหตุผล → เวอร์ชันแอป (ตรวจรูปแบบ/ขั้นต่ำ ≤ ล่าสุด)', (tester, path) async {
    phoneScreen(tester);
    // เบอร์ยกเว้นมี key (HMAC จากเซิร์ฟเวอร์) ไว้ลบทีละเบอร์ · เบอร์เต็มไม่ออกจากเซิร์ฟเวอร์
    var allow = <String>['0811111111', '0822222222'];
    Map<String, Object?> serviceOf(bool open) => {
          'open': open,
          'can_close': true,
          'allow_masked': [for (final p in allow) '******${p.substring(6)}'],
          'allow_items': [for (final p in allow) {'key': 'k$p', 'masked': '******${p.substring(6)}'}],
          'allow_count': allow.length,
        };
    var service = serviceOf(true);
    var sms = <String, Object?>{
      'paused': false, 'reason': null, 'paused_at': null, 'paused_by': null,
      'summary': {'driver': 'log', 'real_sending': false, 'otp_requested_today': 12, 'sms_sent_today': 0},
    };
    var version = <String, Object?>{
      'message': null,
      'ios': {'min': '1.0.0', 'latest': '1.1.0', 'store_url': 'https://apps.apple.com/th/app/id123', 'effective_store_url': 'https://apps.apple.com/th/app/id123'},
      'android': {'min': '1.0.0', 'latest': '1.1.0', 'store_url': null, 'effective_store_url': ''},
    };
    be.routes['GET /biddee/admin/service'] = () => service;
    be.routes['PUT /biddee/admin/service'] = () {
      final b = be.bodies['PUT /biddee/admin/service']!;
      final remove = (b['allow_remove'] as List?)?.cast<String>() ?? const [];
      allow = [
        for (final p in allow)
          if (!remove.contains('k$p')) p,
        for (final p in (b['allow_add'] as List?)?.cast<String>() ?? const <String>[])
          if (!allow.contains(p)) p,
      ];
      return service = serviceOf(b['open'] as bool);
    };
    be.routes['GET /biddee/admin/sms'] = () => sms;
    be.routes['PUT /biddee/admin/sms'] = () => sms = {...sms, 'paused': true, 'reason': 'เครดิตใกล้หมด', 'paused_at': '2026-12-05T10:00:00+07:00', 'paused_by': 'แอดมิน'};
    be.routes['GET /biddee/admin/app-version'] = () => version;
    be.routes['PUT /biddee/admin/app-version'] = () {
      final b = be.bodies['PUT /biddee/admin/app-version']!;
      return version = {'message': b['message'], 'ios': {...(b['ios'] as Map)}, 'android': {...(b['android'] as Map)}};
    };

    await path.step('SV', 'ปิดบริการ (ยืนยัน) → PUT service open=false ไม่ส่ง allow · ลบเบอร์ยกเว้นทีละเบอร์ (ยืนยัน) → allow_remove key · เพิ่มเบอร์ เบอร์ผิดไม่ส่ง → allow_add เบอร์อื่นคงเดิม', () async {
      await tester.pumpWidget(const MaterialApp(home: AdminSystemPage()));
      await settle(tester);
      expect(find.text('เปิดให้บริการ'), findsOneWidget);
      expect(find.text('ไม่ส่งจริง (ทดสอบ)'), findsOneWidget);
      expect(find.text('ขอ OTP วันนี้ 12'), findsOneWidget);
      expect(find.text('******1111'), findsOneWidget);
      expect(find.text('******2222'), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('system-service-open')));
      await settle(tester);
      expect(find.textContaining('หน้าปิดปรับปรุง'), findsWidgets);
      await tester.tap(find.widgetWithText(TextButton, 'ปิดบริการ'));
      await settle(tester);
      expect(be.bodies['PUT /biddee/admin/service'], {'open': false});
      expect(find.text('ปิดปรับปรุงอยู่'), findsOneWidget);
      await clearSnack(tester);
      // ลบ ******1111 อย่างเดียว
      await tester.tap(find.byKey(const ValueKey('system-allow-remove-0')));
      await settle(tester);
      await tester.tap(find.widgetWithText(TextButton, 'ลบเบอร์'));
      await settle(tester);
      expect(be.bodies['PUT /biddee/admin/service'], {'open': false, 'allow_remove': ['k0811111111']});
      expect(find.text('******1111'), findsNothing);
      expect(find.text('******2222'), findsOneWidget);
      await clearSnack(tester);
      // เพิ่มเบอร์ใหม่โดยไม่ต้องพิมพ์เบอร์เดิม
      await tester.tap(find.byKey(const ValueKey('system-allow-add')));
      await settle(tester);
      await tester.enterText(find.byKey(const ValueKey('admin-prompt-field')), '12345');
      await tester.tap(find.widgetWithText(TextButton, 'เพิ่ม'));
      await settle(tester);
      expect(find.text('เบอร์ต้องเป็นตัวเลข 10 หลักขึ้นต้นด้วย 0'), findsOneWidget);
      await tester.enterText(find.byKey(const ValueKey('admin-prompt-field')), '083-333-3333');
      await tester.tap(find.widgetWithText(TextButton, 'เพิ่ม'));
      await settle(tester);
      expect(be.bodies['PUT /biddee/admin/service'], {'open': false, 'allow_add': ['0833333333']});
      expect(find.text('******2222'), findsOneWidget);
      expect(find.text('******3333'), findsOneWidget);
      expect(find.textContaining('เบอร์ยกเว้น 2 เบอร์'), findsOneWidget);
    });
    await path.step('SM', 'ปิดสวิตช์ส่ง SMS → ต้องใส่เหตุผล → PUT sms paused=true + reason → แสดงเหตุผลและผู้หยุด', () async {
      await clearSnack(tester);
      await scrollTo(tester, find.byKey(const ValueKey('system-sms-on')));
      await tester.tap(find.byKey(const ValueKey('system-sms-on')));
      await settle(tester);
      await tester.enterText(find.byKey(const ValueKey('admin-prompt-field')), 'เครดิตใกล้หมด');
      await tester.tap(find.widgetWithText(TextButton, 'หยุดส่ง'));
      await settle(tester);
      expect(be.bodies['PUT /biddee/admin/sms'], {'paused': true, 'reason': 'เครดิตใกล้หมด'});
      expect(find.text('หยุดส่งอยู่'), findsOneWidget);
      expect(find.textContaining('เหตุผล: เครดิตใกล้หมด'), findsOneWidget);
    });
    await path.step('VR', 'เวอร์ชัน: "1.2" ผิดรูปแบบ · ล่าสุดต่ำกว่าขั้นต่ำ ไม่ส่ง · ถูกแล้ว PUT app-version ทั้งชุด · เซิร์ฟเวอร์ปฏิเสธ → ข้อความไทย', () async {
      await clearSnack(tester);
      await scrollTo(tester, find.byKey(const ValueKey('version-save')));
      await tester.enterText(find.byKey(const ValueKey('version-ios-min')), '1.2');
      await tester.enterText(find.byKey(const ValueKey('version-android-min')), '1.3.0');
      await tester.enterText(find.byKey(const ValueKey('version-android-latest')), '1.2.0');
      await scrollTo(tester, find.byKey(const ValueKey('version-save')));
      await tester.tap(find.byKey(const ValueKey('version-save')));
      await settle(tester);
      expect(find.text('รูปแบบ x.y.z เช่น 1.2.0'), findsOneWidget);
      expect(find.text('ต้องไม่ต่ำกว่าเวอร์ชันขั้นต่ำ'), findsWidgets);
      expect(be.called('PUT /biddee/admin/app-version'), isFalse);
      await tester.enterText(find.byKey(const ValueKey('version-ios-min')), '1.1.0');
      await tester.enterText(find.byKey(const ValueKey('version-android-latest')), '1.3.0');
      await tester.enterText(find.byKey(const ValueKey('version-message')), 'มีฟีเจอร์ใหม่');
      await scrollTo(tester, find.byKey(const ValueKey('version-save')));
      await tester.tap(find.byKey(const ValueKey('version-save')));
      await settle(tester);
      // ลิงก์สโตร์ที่ไม่ได้แก้ส่งค่าเดิมกลับ (เซิร์ฟเวอร์บันทึกทั้งชุด ช่องที่ไม่ส่ง = ว่าง)
      expect(be.bodies['PUT /biddee/admin/app-version'], {
        'ios': {'min': '1.1.0', 'latest': '1.1.0', 'store_url': 'https://apps.apple.com/th/app/id123'},
        'android': {'min': '1.3.0', 'latest': '1.3.0', 'store_url': null},
        'message': 'มีฟีเจอร์ใหม่',
      });
      expect(find.text('บันทึกเวอร์ชันแล้ว'), findsOneWidget);
      be.errors['PUT /biddee/admin/app-version'] = (422, 'VERSION_MIN_ABOVE_LATEST', 'เวอร์ชันขั้นต่ำสูงกว่าเวอร์ชันล่าสุด');
      await clearSnack(tester);
      await tester.tap(find.byKey(const ValueKey('version-save')));
      await settle(tester);
      expect(find.text('เวอร์ชันขั้นต่ำสูงกว่าเวอร์ชันล่าสุด'), findsOneWidget);
    });
  });

  flowTest(6, 'M7S', 'ตั้งค่าระบบ (แอดมินปกติ can_close=false): ไม่เห็นสวิตช์ปิดบริการ · ตอนปิดอยู่ เปิดคืนได้', (tester, path) async {
    phoneScreen(tester);
    var open = true;
    Map<String, Object?> svc() => {'open': open, 'can_close': false, 'allow_masked': <String>[], 'allow_items': <Object>[], 'allow_count': 0};
    be.routes['GET /biddee/admin/service'] = svc;
    be.routes['PUT /biddee/admin/service'] = () {
      open = be.bodies['PUT /biddee/admin/service']!['open'] as bool;
      return svc();
    };
    be.routes['GET /biddee/admin/sms'] = {'paused': false, 'summary': {'driver': 'log'}};
    be.routes['GET /biddee/admin/app-version'] = {'message': null, 'ios': {}, 'android': {}};
    await path.step('SV', 'บริการเปิดอยู่: แสดง "ปิดบริการได้เฉพาะ superadmin" ไม่มีสวิตช์ · ปิดอยู่ (superadmin ปิดไว้): สวิตช์เปิดคืนได้ → PUT open=true', () async {
      await tester.pumpWidget(const MaterialApp(home: AdminSystemPage()));
      await settle(tester);
      expect(find.text('ปิดบริการได้เฉพาะ superadmin'), findsOneWidget);
      expect(find.byKey(const ValueKey('system-service-open')), findsNothing);
      open = false;
      await tester.pumpWidget(const MaterialApp(home: AdminSystemPage(key: ValueKey('closed'))));
      await settle(tester);
      expect(find.text('ปิดปรับปรุงอยู่'), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('system-service-open')));
      await settle(tester);
      await tester.tap(find.widgetWithText(TextButton, 'เปิดบริการ'));
      await settle(tester);
      expect(be.bodies['PUT /biddee/admin/service'], {'open': true});
      expect(find.text('ปิดบริการได้เฉพาะ superadmin'), findsOneWidget);
    });
  });

  flowTest(6, 'MI', 'ระบบที่เชื่อมต่อ: เห็นสถานะส่งให้ ERP · กด "ส่งใหม่ตอนนี้" → POST push-retry แล้วแสดงสถานะล่าสุด', (tester, path) async {
    phoneScreen(tester);
    Map<String, Object?> row(String state, int pending) => {
          'id': 3, 'name': 'ERP', 'key_prefix': 'cmk_erp', 'scopes': ['read'], 'status': 'active', 'usable': true,
          'stale_acks': [{'topic': 'auction_result', 'count': 2, 'oldest': '2026-12-08T01:00:00Z'}],
          'push': {'enabled': true, 'state': state, 'host': 'erp.example.test', 'pending': pending, 'failures': state == 'error' ? 2 : 0,
            'last_error': state == 'error' ? 'HTTP 500' : null},
        };
    be.routes['GET /biddee/admin/integrations'] = [row('error', 5)];
    be.routes['POST /biddee/admin/integrations/3/push-retry'] = {'result': {'sent': 5, 'failed': 0, 'state': 'ok', 'message': 'ส่งแล้ว 5 รายการ'}, ...row('ok', 0)};
    await path.step('MI', 'การ์ด ERP แสดง "ส่งล่าสุดไม่สำเร็จ" ค้าง 5 · กดส่งใหม่ → ส่งปกติ ค้าง 0', () async {
      await tester.pumpWidget(const MaterialApp(home: AdminIntegrationsPage()));
      await settle(tester);
      expect(find.text('ส่งล่าสุดไม่สำเร็จ'), findsOneWidget);
      expect(find.text('5 รายการ'), findsOneWidget);
      expect(find.textContaining('auction_result ยังไม่แจ้งรับ 2'), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('integration-retry-3')));
      await settle(tester);
      expect(be.calls, contains('POST /biddee/admin/integrations/3/push-retry'));
      expect(find.text('ส่งปกติ'), findsOneWidget);
      expect(find.text('0 รายการ'), findsOneWidget);
    });
  });

  flowTest(6, 'MS', 'ระบบที่เชื่อมต่อ (รายการที่ข้าม): เห็น "ข้ามแล้ว N รายการ" · ส่งอีกครั้งทีละรายการ · รับทราบต้องใส่เหตุผล · ส่งที่ข้ามทั้งหมด', (tester, path) async {
    phoneScreen(tester);
    Map<String, Object?> skip(int id) => {'id': id, 'outbox_id': 340 + id, 'topic': 'product', 'event': 'upsert', 'attempts': 10,
          'last_status': 422, 'last_error': 'ปลายทางตอบ HTTP 422: ข้อมูลไม่ครบ', 'skipped_at': '2026-12-08T21:00:00+07:00'};
    Map<String, Object?> row(List<int> skips) => {
          'id': 3, 'name': 'ERP', 'key_prefix': 'cmk_erp', 'scopes': ['read'], 'status': 'active', 'usable': true, 'stale_acks': [],
          'push': {'enabled': true, 'state': skips.isEmpty ? 'ok' : 'skipped', 'host': 'erp.example.test', 'pending': 0, 'failures': 0,
            'rejections': 0, 'max_attempts': 10, 'skipped': skips.length, 'skipped_items': [for (final i in skips) skip(i)]},
        };
    be.routes['GET /biddee/admin/integrations'] = [row([11, 12, 13])];
    be.routes['POST /biddee/admin/integrations/3/skips/11/resend'] =
        {'result': {'resent': 1, 'failed': 0, 'state': 'ok', 'message': null}, ...row([12, 13])};
    be.routes['POST /biddee/admin/integrations/3/skips/12/dismiss'] = {'result': {'dismissed': true, 'skip_id': 12}, ...row([13])};
    be.routes['POST /biddee/admin/integrations/3/skips/resend-all'] =
        {'result': {'resent': 1, 'failed': 0, 'state': 'ok', 'message': null}, ...row([])};
    await path.step('MI', 'การ์ดแสดง "มีรายการที่ข้าม" ข้ามแล้ว 3 → ส่ง #351 อีกครั้ง → รับทราบ #352 (เหตุผลห้ามว่าง) → ส่งทั้งหมด → ไม่มีรายการข้าม', () async {
      await tester.pumpWidget(const MaterialApp(home: AdminIntegrationsPage()));
      await settle(tester);
      expect(find.text('มีรายการที่ข้าม'), findsOneWidget);
      expect(find.text('ข้ามแล้ว 3 รายการ (ปลายทางปฏิเสธ)'), findsOneWidget);
      expect(find.text('#351 product upsert'), findsOneWidget);

      await scrollTo(tester, find.byKey(const ValueKey('skip-resend-11')));
      await tester.tap(find.byKey(const ValueKey('skip-resend-11')));
      await settle(tester);
      expect(be.calls, contains('POST /biddee/admin/integrations/3/skips/11/resend'));
      expect(find.text('ข้ามแล้ว 2 รายการ (ปลายทางปฏิเสธ)'), findsOneWidget);
      expect(find.text('#351 product upsert'), findsNothing);

      await clearSnack(tester);
      await scrollTo(tester, find.byKey(const ValueKey('skip-dismiss-12')));
      await tester.tap(find.byKey(const ValueKey('skip-dismiss-12')));
      await settle(tester);
      await tester.tap(find.widgetWithText(TextButton, 'รับทราบ').last);
      await settle(tester);
      expect(find.text('กรุณาใส่เหตุผลอย่างน้อย 3 ตัวอักษร'), findsOneWidget);
      expect(be.called('POST /biddee/admin/integrations/3/skips/12/dismiss'), isFalse, reason: 'เหตุผลว่างไม่ส่ง');
      await tester.enterText(find.byKey(const ValueKey('admin-prompt-field')), 'ERP ยืนยันว่าไม่ต้องใช้รายการนี้');
      await tester.tap(find.widgetWithText(TextButton, 'รับทราบ').last);
      await settle(tester);
      expect(be.bodies['POST /biddee/admin/integrations/3/skips/12/dismiss'], {'reason': 'ERP ยืนยันว่าไม่ต้องใช้รายการนี้'});
      expect(find.text('ข้ามแล้ว 1 รายการ (ปลายทางปฏิเสธ)'), findsOneWidget);

      await clearSnack(tester);
      await scrollTo(tester, find.byKey(const ValueKey('skip-resend-all-3')));
      await tester.tap(find.byKey(const ValueKey('skip-resend-all-3')));
      await settle(tester);
      expect(be.calls, contains('POST /biddee/admin/integrations/3/skips/resend-all'));
      expect(find.byKey(const ValueKey('integration-skips-3')), findsNothing);
      expect(find.text('ส่งปกติ'), findsOneWidget);
    });
  });

  flowTest(6, 'MS', 'ระบบที่เชื่อมต่อ (รายการที่ข้าม): เซิร์ฟเวอร์ไม่ได้ส่ง (busy/nothing) ห้ามขึ้นว่าสำเร็จ · ส่งทั้งหมดแล้วยังเหลือ บอกจำนวนที่เหลือ', (tester, path) async {
    phoneScreen(tester);
    Map<String, Object?> skip(int id) => {'id': id, 'outbox_id': 340 + id, 'topic': 'product', 'event': 'upsert', 'attempts': 10,
          'last_status': 422, 'last_error': 'ปลายทางตอบ HTTP 422', 'skipped_at': '2026-12-08T21:00:00+07:00'};
    Map<String, Object?> row(List<int> skips) => {
          'id': 3, 'name': 'ERP', 'key_prefix': 'cmk_erp', 'scopes': ['read'], 'status': 'active', 'usable': true, 'stale_acks': [],
          'push': {'enabled': true, 'state': skips.isEmpty ? 'ok' : 'skipped', 'host': 'erp.example.test', 'pending': 0, 'failures': 0,
            'rejections': 0, 'max_attempts': 10, 'skipped': skips.length, 'skipped_items': [for (final i in skips) skip(i)]},
        };
    be.routes['GET /biddee/admin/integrations'] = [row([11, 12])];
    be.routes['POST /biddee/admin/integrations/3/skips/11/resend'] =
        {'result': {'resent': 0, 'failed': 0, 'state': 'busy', 'message': 'กำลังส่งอยู่ในอีกรอบ ลองใหม่อีกครั้งภายหลัง', 'remaining': 2}, ...row([11, 12])};
    be.routes['POST /biddee/admin/integrations/3/skips/resend-all'] =
        {'result': {'resent': 1, 'failed': 0, 'state': 'ok', 'message': 'ยังเหลือ 1 รายการ กดส่งอีกครั้ง', 'remaining': 1}, ...row([12])};
    await path.step('MI', 'ส่ง #351 ตอนตัวส่งไม่ว่าง → ข้อความ "กำลังส่งอยู่ในอีกรอบ" ไม่ใช่สำเร็จ → ส่งทั้งหมดได้ 1 เหลือ 1', () async {
      await tester.pumpWidget(const MaterialApp(home: AdminIntegrationsPage()));
      await settle(tester);
      await scrollTo(tester, find.byKey(const ValueKey('skip-resend-11')));
      await tester.tap(find.byKey(const ValueKey('skip-resend-11')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.textContaining('กำลังส่งอยู่ในอีกรอบ'), findsOneWidget);
      expect(find.textContaining('อีกครั้งสำเร็จ'), findsNothing);
      expect(find.text('#351 product upsert'), findsOneWidget);

      await clearSnack(tester);
      await scrollTo(tester, find.byKey(const ValueKey('skip-resend-all-3')));
      await tester.tap(find.byKey(const ValueKey('skip-resend-all-3')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.textContaining('ยังเหลือ 1 รายการ'), findsOneWidget);
      expect(find.text('ข้ามแล้ว 1 รายการ (ปลายทางปฏิเสธ)'), findsOneWidget);
    });
  });

  flowTest(6, 'LG', 'บันทึกระบบ: เมนูแอดมิน → หน้ารวม → การทำงานแอดมิน กรอง/ค้น · เลื่อนถึงท้ายโหลดหน้าถัดไป · แตะดูรายละเอียด', (tester, path) async {
    phoneScreen(tester);
    Map<String, Object?> audit(int id) => {'id': id, 'action': 'account.suspend.$id', 'actor_type': 'admin_user', 'actor_label': 'แอดมินหลังบ้าน',
          'actor_id': 3, 'target_label': 'Account', 'target_id': '52', 'meta': {'phone': '******5678'}, 'ip': '10.0.0.1',
          'created_at': '2026-12-09T10:00:00+07:00'};
    be.routes['GET /biddee/admin/logs/audit'] = () => be.calls.last.contains('page=2')
        ? [audit(1)]
        : [for (var i = 31; i > 1; i--) audit(i)];
    await path.step('DG', 'แดชบอร์ดมีเมนู "บันทึกระบบ" ในกลุ่มตั้งค่า → หน้ารวม 6 ชนิด', () async {
      await tester.pumpWidget(const MaterialApp(home: AdminDashboard()));
      await settle(tester);
      await tapText(tester, 'บันทึกระบบ');
      for (final k in ['audit', 'imports', 'app', 'groups', 'push', 'api']) {
        expect(find.byKey(ValueKey('log-type-$k')), findsOneWidget, reason: k);
      }
    });
    await path.step('LG', 'การทำงานแอดมิน: หน้า 1 (30 แถว) → เลื่อนถึงท้ายโหลดหน้า 2 → ค้น + กรองผู้ทำ ส่ง q/actor_type → แตะดู meta', () async {
      await tester.tap(find.byKey(const ValueKey('log-type-audit')));
      await settle(tester);
      expect(be.calls.last, 'GET /biddee/admin/logs/audit?page=1&per_page=30');
      expect(find.text('account.suspend.31'), findsOneWidget);
      await scrollTo(tester, find.text('account.suspend.1'));
      expect(be.calls, contains('GET /biddee/admin/logs/audit?page=2&per_page=30'));
      expect(find.byKey(const ValueKey('log-load-more')), findsNothing, reason: 'หน้า 2 ได้ไม่ครบ = หน้าสุดท้าย');

      await tester.enterText(find.byType(TextField), 'suspend');
      await tester.testTextInput.receiveAction(TextInputAction.search);
      await settle(tester);
      await tapKey(tester, 'audit-actor-biddee_account');
      await settle(tester);
      expect(be.calls.last, 'GET /biddee/admin/logs/audit?q=suspend&actor_type=biddee_account&page=1&per_page=30');
      await tester.tap(find.byKey(const ValueKey('log-audit-31')));
      await settle(tester);
      expect(find.textContaining('******5678'), findsOneWidget);
      expect(find.textContaining('แอดมินหลังบ้าน #3'), findsWidgets);
      await tester.tap(find.byKey(const ValueKey('log-text-close')));
      await settle(tester);
      expect(tester.takeException(), isNull);
    });
  });

  flowTest(6, 'LI', 'บันทึกระบบ: ผลนำเข้า → รายละเอียดรอบ (จำนวน สรุปปัญหา) → แตะรหัสปัญหา = กรอง issue', (tester, path) async {
    phoneScreen(tester);
    be.routes['GET /biddee/admin/logs/imports'] = [
      {'id': 4, 'mode': 'rehearsal', 'status': 'succeeded', 'issues_count': 3, 'run_by': 'cli', 'started_at': '2026-12-08T22:00:00+07:00',
       'counts': [{'entity': 'accounts', 'inserted': 10, 'updated': 2, 'skipped': 1}]},
    ];
    be.routes['GET /biddee/admin/logs/imports/4'] = () => {
          'id': 4, 'mode': 'rehearsal', 'status': 'succeeded', 'issues_count': 3, 'started_at': '2026-12-08T22:00:00+07:00',
          'counts': [{'entity': 'accounts', 'inserted': 10, 'updated': 2, 'skipped': 1}],
          'issue_summary': [{'entity': 'accounts', 'code': 'bad_phone', 'count': 2}, {'entity': 'products', 'code': 'no_seller', 'count': 1}],
          'issues': be.calls.last.contains('code=no_seller')
              ? [{'id': 3, 'entity': 'products', 'legacy_id': '900', 'code': 'no_seller', 'detail': null}]
              : [
                  {'id': 1, 'entity': 'accounts', 'legacy_id': '77', 'code': 'bad_phone', 'detail': {'phone': '******12'}},
                  {'id': 2, 'entity': 'accounts', 'legacy_id': '78', 'code': 'bad_phone', 'detail': null},
                ],
        };
    await path.step('LI', 'รอบ #4 ซ้อม สำเร็จ เพิ่ม 10 → รายละเอียดมีตารางจำนวน + issue 2 แถว → แตะ products · no_seller → issue #3', () async {
      await tester.pumpWidget(const MaterialApp(home: AdminLogsPage()));
      await settle(tester);
      await tester.tap(find.byKey(const ValueKey('log-type-imports')));
      await settle(tester);
      expect(find.text('#4 · ซ้อม'), findsOneWidget);
      expect(find.text('สำเร็จ'), findsWidgets);
      await tester.tap(find.byKey(const ValueKey('log-import-4')));
      await settle(tester);
      expect(be.calls.last, 'GET /biddee/admin/logs/imports/4?page=1&per_page=30');
      expect(find.text('ปัญหาที่พบ 3 รายการ'), findsOneWidget);
      expect(find.byKey(const ValueKey('log-issue-1')), findsOneWidget);
      expect(be.calls.where((c) => c.startsWith('GET /biddee/admin/logs/imports/4')).length, 1, reason: 'หน้าแรกใช้ผลเดียวกับรายละเอียด');
      await tester.tap(find.byKey(const ValueKey('issue-filter-products-no_seller')));
      await settle(tester);
      expect(be.calls.last, 'GET /biddee/admin/logs/imports/4?entity=products&code=no_seller&page=1&per_page=30');
      expect(find.byKey(const ValueKey('log-issue-3')), findsOneWidget);
      expect(find.byKey(const ValueKey('log-issue-1')), findsNothing);
      expect(tester.takeException(), isNull);
    });
  });

  flowTest(6, 'LA', 'บันทึกระบบ: log จากแอปรวมกลุ่ม → แตะกลุ่ม = รายการในกลุ่ม (fingerprint) → รายละเอียด stack/context', (tester, path) async {
    phoneScreen(tester);
    be.routes['GET /biddee/admin/logs/app/groups'] = [
      {'fingerprint': 'fp1', 'level': 'fatal', 'message': 'Null check operator', 'occurrences': 12, 'devices': 3,
       'last_seen': '2026-12-09T09:00:00+07:00', 'latest_version': '1.2.0'},
    ];
    be.routes['GET /biddee/admin/logs/app'] = [
      {'id': 31, 'level': 'fatal', 'message': 'Null check operator', 'platform': 'android', 'app_version': '1.2.0', 'account_id': 52,
       'fingerprint': 'fp1', 'occurred_at': '2026-12-09T09:00:00+07:00'},
    ];
    be.routes['GET /biddee/admin/logs/app/31'] = {
      'id': 31, 'level': 'fatal', 'message': 'Null check operator', 'platform': 'android', 'os_version': '16', 'app_version': '1.2.0',
      'build': '30', 'stack': '#0 HomePage.build (home.dart:10)', 'context': {'screen': 'home'}, 'fingerprint': 'fp1',
    };
    await path.step('LA', 'กลุ่ม 12 ครั้ง 3 เครื่อง → รายการ ?fingerprint=fp1 → รายละเอียดเห็น stack', () async {
      await tester.pumpWidget(const MaterialApp(home: AdminLogsPage()));
      await settle(tester);
      await tester.tap(find.byKey(const ValueKey('log-type-groups')));
      await settle(tester);
      expect(find.textContaining('12 ครั้ง · 3 เครื่อง'), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('log-group-fp1')));
      await settle(tester);
      expect(be.calls.last, 'GET /biddee/admin/logs/app?fingerprint=fp1&page=1&per_page=30');
      await tapKey(tester, 'app-platform-android');
      await settle(tester);
      expect(be.calls.last, 'GET /biddee/admin/logs/app?platform=android&fingerprint=fp1&page=1&per_page=30');
      await tester.tap(find.byKey(const ValueKey('log-app-31')));
      await settle(tester);
      expect(be.calls.last, 'GET /biddee/admin/logs/app/31');
      expect(find.textContaining('HomePage.build'), findsOneWidget);
      expect(find.textContaining('"screen": "home"'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });

  flowTest(6, 'LP', 'บันทึกระบบ: ประวัติ push กรองสถานะ · บันทึกของ API เลือกไฟล์/ระดับ · ไม่ใช่แอดมิน (403) = ข้อความไทยจากเซิร์ฟเวอร์', (tester, path) async {
    phoneScreen(tester);
    be.routes['GET /biddee/admin/logs/push'] = [
      {'id': 5, 'type': 'won', 'target_kind': 'token', 'target': 'fcmTOKEN1234…', 'account_id': 52, 'title': 'ยินดีด้วย คุณชนะการประมูล',
       'body': 'สินค้า A', 'status': 'failed', 'error': 'UNREGISTERED', 'created_at': '2026-12-09T09:00:00+07:00'},
    ];
    be.routes['GET /biddee/admin/logs/api'] = {
      'files': ['laravel-2026-12-09.log', 'laravel-2026-12-08.log'], 'file': 'laravel-2026-12-09.log',
      'entries': [{'time': '2026-12-09 10:00:01', 'channel': 'production', 'level': 'error', 'text': '[2026-12-09 10:00:01] production.ERROR: boom'}],
    };
    await path.step('LP', 'push: แถวส่งไม่สำเร็จ + error → กด "ไม่สำเร็จ" ส่ง status=failed · API: กด error ส่ง level=error', () async {
      await tester.pumpWidget(const MaterialApp(home: AdminLogsPage()));
      await settle(tester);
      await tester.tap(find.byKey(const ValueKey('log-type-push')));
      await settle(tester);
      expect(find.text('ยินดีด้วย คุณชนะการประมูล'), findsOneWidget);
      expect(find.textContaining('UNREGISTERED'), findsOneWidget);
      await tapKey(tester, 'push-status-failed');
      await settle(tester);
      expect(be.calls.last, 'GET /biddee/admin/logs/push?status=failed&page=1&per_page=30');
      await tester.pageBack();
      await settle(tester);
      await tester.tap(find.byKey(const ValueKey('log-type-api')));
      await settle(tester);
      expect(be.calls.last, 'GET /biddee/admin/logs/api?limit=100');
      expect(find.textContaining('production.ERROR: boom'), findsOneWidget);
      expect(find.byKey(const ValueKey('api-log-file')), findsOneWidget);
      await tapKey(tester, 'api-level-error');
      await settle(tester);
      expect(be.calls.last, 'GET /biddee/admin/logs/api?level=error&limit=100');
    });
    await path.step('LP', 'บัญชีไม่ใช่แอดมิน: เซิร์ฟเวอร์ตอบ 403 → ข้อความไทย + ปุ่มลองใหม่ ไม่พัง', () async {
      be.errors['GET /biddee/admin/logs/audit'] = (403, 'FORBIDDEN', 'เฉพาะผู้ดูแลระบบ');
      await tester.pumpWidget(MaterialApp(key: UniqueKey(), home: const AdminLogsPage()));
      await settle(tester);
      await tester.tap(find.byKey(const ValueKey('log-type-audit')));
      await settle(tester);
      expect(find.text('เฉพาะผู้ดูแลระบบ'), findsOneWidget);
      expect(find.text('ลองใหม่'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });


  flowTest(6, 'MC', 'ตั้งค่าอีเมล SMS Push ERP (superadmin): เห็นเมนู → สถานะทุกกลุ่ม → แก้ค่า (ลับว่าง = ไม่เปลี่ยน) → ทดสอบ → อัปโหลด Firebase JSON', (tester, path) async {
    phoneScreen(tester);
    SharedPreferences.setMockInitialValues(
        {'id': '4152', 'phone_number': '0811111111', 'token_otp': 'cm-api', 'is_admin': true, 'is_superadmin': true});
    var mail = <String, Object?>{};
    var saSource = 'none';
    List<Object?> all() => [for (final g in ['mail', 'sms', 'push', 'erp', 'general']) cfgGroup(g, mail: mail, saSource: saSource)];
    be.routes['GET /biddee/admin/system-settings'] = () => {'groups': all()};
    be.routes['PUT /biddee/admin/system-settings/mail'] = () {
      final b = be.bodies['PUT /biddee/admin/system-settings/mail']!;
      final values = Map<String, Object?>.from(b['values'] as Map);
      final clear = (b['clear'] as List?)?.cast<String>() ?? const <String>[];
      mail = {...mail, ...values, if (clear.contains('password')) 'password': false};
      return {...cfgGroup('mail', mail: mail), 'changed': values.keys.toList(), 'cleared': clear, 'ignored': <String>[]};
    };
    be.routes['POST /biddee/admin/system-settings/push/service-account'] = () {
      saSource = 'database';
      return {...cfgGroup('push', saSource: saSource), 'changed': ['service_account'], 'cleared': <String>[], 'ignored': <String>[]};
    };
    be.routes['POST /biddee/admin/system-settings/mail/test'] = {'group': 'mail', 'ok': true, 'sent': true, 'mailer': 'smtp',
      'message': 'ส่งอีเมลทดสอบไปที่ owner@example.test แล้ว'};
    be.routes['POST /biddee/admin/system-settings/sms/test'] = {'group': 'sms', 'ok': false, 'driver': 'log',
      'message': 'ตั้งค่า ThaiBulkSMS ไม่ครบ: api_key, api_secret'};

    await path.step('CG', 'superadmin เห็นเมนู → หน้าแสดง 5 กลุ่ม · ช่องจาก .env ป้าย "ตั้งใน .env" + เหตุผล · ค่าลับแสดงแค่ตั้งแล้ว/ยังไม่ตั้ง · ข้อมูลลูกค้าไม่มีปุ่มทดสอบ', () async {
      await tester.pumpWidget(const MaterialApp(home: AdminDashboard()));
      await settle(tester);
      await tapText(tester, AdminSystemConfigPage.title);
      expect(find.byType(AdminSystemConfigPage), findsOneWidget);
      expect(be.calls.last, 'GET /biddee/admin/system-settings');
      expect(find.text('อีเมล (SMTP)'), findsOneWidget);
      final host = find.byKey(const ValueKey('config-field-mail-host'));
      expect(find.descendant(of: host, matching: find.text('ตั้งใน .env')), findsOneWidget);
      expect(find.descendant(of: host, matching: find.text('ตั้งใน .env (แก้ที่นี่ไม่ได้)')), findsOneWidget);
      final pw = find.byKey(const ValueKey('config-field-mail-password'));
      expect(find.descendant(of: pw, matching: find.text('ตั้งแล้ว (ซ่อนค่า)')), findsOneWidget);
      expect(find.descendant(of: find.byKey(const ValueKey('config-field-mail-port')), matching: find.text('ค่าเริ่มต้น')), findsOneWidget);
      await revealKey(tester, 'config-field-sms-api_key');
      expect(find.descendant(of: find.byKey(const ValueKey('config-field-sms-api_key')), matching: find.text('ยังไม่ตั้ง')),
          findsOneWidget);
      // SMS: driver กับ sender ล็อก แต่คีย์ยังแก้ได้ → มีปุ่มแก้ไข
      expect(find.byKey(const ValueKey('config-edit-sms')), findsOneWidget);
      // กลุ่มเรียงตามสัญญา: mail sms push erp general
      for (final label in ['Push (Firebase)', 'ส่งข้อมูลให้ ERP', 'ข้อมูลลูกค้า']) {
        await scrollTo(tester, find.text(label));
        expect(find.text(label), findsOneWidget, reason: label);
      }
      await revealKey(tester, 'config-test-erp');
      await revealKey(tester, 'config-edit-general');
      expect(find.byKey(const ValueKey('config-test-general')), findsNothing);
      expect(find.byKey(const ValueKey('config-edit-general')), findsOneWidget);
    });

    await path.step('CE', 'แก้อีเมล: host ล็อก · เปลี่ยนพอร์ต + อีเมลผู้ส่ง รหัสผ่านเว้นว่าง → PUT ส่งเฉพาะ 2 ช่อง · ล้างรหัสผ่าน (ยืนยัน) → clear · เซิร์ฟเวอร์ปฏิเสธ → ข้อความไทย อยู่หน้าเดิม', () async {
      await clearSnack(tester);
      await revealKey(tester, 'config-edit-mail');
      await tester.tap(find.byKey(const ValueKey('config-edit-mail')));
      await settle(tester);
      expect(find.text('แก้ไข: อีเมล (SMTP)'), findsOneWidget);
      expect(tester.widget<TextFormField>(find.byKey(const ValueKey('config-input-host'))).enabled, isFalse);
      // ไม่แก้อะไรเลย → ไม่ส่ง
      await revealKey(tester, 'config-save');
      await tester.tap(find.byKey(const ValueKey('config-save')));
      await settle(tester);
      expect(find.text('ไม่มีค่าที่เปลี่ยน'), findsOneWidget);
      expect(be.called('PUT /biddee/admin/system-settings/mail'), isFalse);
      await tester.enterText(find.byKey(const ValueKey('config-input-port')), '465');
      await tester.enterText(find.byKey(const ValueKey('config-input-from_address')), 'ผิดรูป');
      await revealKey(tester, 'config-save');
      await tester.tap(find.byKey(const ValueKey('config-save')));
      await settle(tester);
      expect(find.text('รูปแบบอีเมลไม่ถูกต้อง'), findsOneWidget);
      expect(be.called('PUT /biddee/admin/system-settings/mail'), isFalse);
      await tester.enterText(find.byKey(const ValueKey('config-input-from_address')), 'shop@example.test');
      await revealKey(tester, 'config-save');
      await tester.tap(find.byKey(const ValueKey('config-save')));
      await settle(tester);
      expect(be.bodies['PUT /biddee/admin/system-settings/mail'], {'values': {'port': 465, 'from_address': 'shop@example.test'}});
      expect(find.byType(AdminSystemConfigEditPage), findsNothing);
      expect(find.text('บันทึกแล้ว: พอร์ต, อีเมลผู้ส่ง'), findsOneWidget);
      expect(find.text('shop@example.test'), findsOneWidget);
      // ล้างรหัสผ่าน
      await clearSnack(tester);
      await revealKey(tester, 'config-edit-mail');
      await tester.tap(find.byKey(const ValueKey('config-edit-mail')));
      await settle(tester);
      await revealKey(tester, 'config-clear-password');
      await tester.tap(find.byKey(const ValueKey('config-clear-password')));
      await settle(tester);
      await revealKey(tester, 'config-save');
      await tester.tap(find.byKey(const ValueKey('config-save')));
      await settle(tester);
      await tester.tap(find.widgetWithText(TextButton, 'ล้างค่า'));
      await settle(tester);
      expect(be.bodies['PUT /biddee/admin/system-settings/mail'], {'values': <String, Object?>{}, 'clear': ['password']});
      expect(find.text('ล้างค่า: รหัสผ่าน SMTP'), findsOneWidget);
      // เซิร์ฟเวอร์ปฏิเสธ
      await clearSnack(tester);
      be.errors['PUT /biddee/admin/system-settings/mail'] = (422, 'MAIL_CONFIG_INCOMPLETE', 'ส่งจริงผ่าน SMTP ต้องตั้ง SMTP host');
      await revealKey(tester, 'config-edit-mail');
      await tester.tap(find.byKey(const ValueKey('config-edit-mail')));
      await settle(tester);
      await tester.enterText(find.byKey(const ValueKey('config-input-port')), '2525');
      await revealKey(tester, 'config-save');
      await tester.tap(find.byKey(const ValueKey('config-save')));
      await settle(tester);
      expect(find.text('ส่งจริงผ่าน SMTP ต้องตั้ง SMTP host'), findsOneWidget);
      expect(find.byType(AdminSystemConfigEditPage), findsOneWidget);
      be.errors.remove('PUT /biddee/admin/system-settings/mail');
      await tester.pageBack();
      await settle(tester);
    });

    await path.step('CT', 'ทดสอบอีเมล: ถามอีเมลผู้รับ (ผิดรูปไม่ส่ง) → POST test {to} → ป๊อปอัป "ทดสอบผ่าน" · ทดสอบ SMS ok=false → "ทดสอบไม่ผ่าน" + ข้อความไทยจากเซิร์ฟเวอร์', () async {
      await clearSnack(tester);
      await revealKey(tester, 'config-test-mail');
      await tester.tap(find.byKey(const ValueKey('config-test-mail')));
      await settle(tester);
      await tester.enterText(find.byKey(const ValueKey('admin-prompt-field')), 'owner');
      await tester.tap(find.widgetWithText(TextButton, 'ส่ง'));
      await settle(tester);
      expect(find.text('รูปแบบอีเมลไม่ถูกต้อง'), findsOneWidget);
      expect(be.called('POST /biddee/admin/system-settings/mail/test'), isFalse);
      await tester.enterText(find.byKey(const ValueKey('admin-prompt-field')), 'owner@example.test');
      await tester.tap(find.widgetWithText(TextButton, 'ส่ง'));
      await settle(tester);
      expect(be.bodies['POST /biddee/admin/system-settings/mail/test'], {'to': 'owner@example.test'});
      expect(find.text('ทดสอบผ่าน'), findsOneWidget);
      expect(find.text('ส่งอีเมลทดสอบไปที่ owner@example.test แล้ว'), findsOneWidget);
      await tester.tap(find.widgetWithText(TextButton, 'ปิด'));
      await settle(tester);
      await revealKey(tester, 'config-test-sms');
      await tester.tap(find.byKey(const ValueKey('config-test-sms')));
      await settle(tester);
      expect(be.called('POST /biddee/admin/system-settings/sms/test'), isTrue);
      expect(find.text('ทดสอบไม่ผ่าน'), findsOneWidget);
      expect(find.text('ตั้งค่า ThaiBulkSMS ไม่ครบ: api_key, api_secret'), findsOneWidget);
      await tester.tap(find.widgetWithText(TextButton, 'ปิด'));
      await settle(tester);
    });

    await path.step('CF', 'Firebase: วาง JSON → POST service-account {json} → แสดง project · ไฟล์ใหญ่เกิน 20KB / ไม่ใช่ข้อความ → ไม่ส่ง · JSON ผิด → ข้อความไทยจากเซิร์ฟเวอร์', () async {
      await clearSnack(tester);
      await revealKey(tester, 'config-sa-paste');
      expect(find.descendant(of: find.byKey(const ValueKey('config-service-account')), matching: find.text('ยังไม่มี')), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('config-sa-paste')));
      await settle(tester);
      await tester.enterText(find.byKey(const ValueKey('config-sa-json')), '{"type":"service_account","project_id":"demo-project"}');
      await tester.tap(find.widgetWithText(TextButton, 'อัปโหลด'));
      await settle(tester);
      expect(be.bodies['POST /biddee/admin/system-settings/push/service-account'],
          {'json': '{"type":"service_account","project_id":"demo-project"}'});
      expect(find.text('project: demo-project'), findsOneWidget);
      expect(find.text('อัปโหลด service account แล้ว (project demo-project)'), findsOneWidget);

      // เลือกไฟล์ (ตัวเลือกไฟล์ปลอม)
      be.calls.clear();
      List<int>? picked = List.filled(AdminSystemConfigService.maxServiceAccountBytes + 1, 32);
      await tester.pumpWidget(MaterialApp(
          key: UniqueKey(), home: AdminSystemConfigPage(pickJsonFile: () async => picked)));
      await settle(tester);
      await revealKey(tester, 'config-sa-file');
      await tester.tap(find.byKey(const ValueKey('config-sa-file')));
      await settle(tester);
      expect(find.text('ไฟล์ใหญ่เกิน 20KB ไม่ใช่ไฟล์ service account'), findsOneWidget);
      picked = [0xff, 0xfe, 0x00];
      await clearSnack(tester);
      await tester.tap(find.byKey(const ValueKey('config-sa-file')));
      await settle(tester);
      expect(find.text('อ่านไฟล์ไม่ได้ ต้องเป็นไฟล์ JSON'), findsOneWidget);
      expect(be.called('POST /biddee/admin/system-settings/push/service-account'), isFalse);
      picked = utf8.encode('{"type":"user"}');
      be.errors['POST /biddee/admin/system-settings/push/service-account'] =
          (422, 'INVALID_SERVICE_ACCOUNT', 'ไฟล์นี้ไม่ใช่ service account (type ต้องเป็น service_account)');
      await clearSnack(tester);
      await tester.tap(find.byKey(const ValueKey('config-sa-file')));
      await settle(tester);
      expect(be.bodies['POST /biddee/admin/system-settings/push/service-account'], {'json': '{"type":"user"}'});
      expect(find.text('ไฟล์นี้ไม่ใช่ service account (type ต้องเป็น service_account)'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });

  flowTest(6, 'MCN', 'ตั้งค่าอีเมล SMS Push ERP: แอดมินปกติไม่เห็นเมนู · เปิดตรงๆ เซิร์ฟเวอร์ตอบ 403 → ข้อความไทย', (tester, path) async {
    phoneScreen(tester);
    await path.step('CN', 'แอดมินปกติ (is_superadmin=false): ไม่มีเมนู · เซิร์ฟเวอร์ตอบ SUPERADMIN_REQUIRED → ข้อความไทย + ปุ่มลองใหม่', () async {
      await tester.pumpWidget(const MaterialApp(home: AdminDashboard()));
      await settle(tester);
      await scrollTo(tester, find.text('ตั้งธีมเริ่มต้นของแอป'));
      expect(find.text('ตั้งค่าระบบ'), findsOneWidget);
      expect(find.text(AdminSystemConfigPage.title), findsNothing);
      be.errors['GET /biddee/admin/system-settings'] = (403, 'SUPERADMIN_REQUIRED', 'คำสั่งนี้ทำได้เฉพาะ superadmin');
      await tester.pumpWidget(MaterialApp(key: UniqueKey(), home: const AdminSystemConfigPage()));
      await settle(tester);
      expect(find.text('คำสั่งนี้ทำได้เฉพาะ superadmin'), findsOneWidget);
      expect(find.text('ลองใหม่'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });
}
