// service ของเมนูแอดมินในแอป (gaps ข้อ 8): ส่งคำขอถูก path/body · อ่านแถวจาก cm-api · error เป็นข้อความไทย
import 'dart:convert';

import 'package:e_auction/core/api_client.dart';
import 'package:e_auction/core/app_error.dart';
import 'package:e_auction/core/cm_api.dart';
import 'package:e_auction/core/token_store.dart';
import 'package:e_auction/services/admin/admin_account_service.dart';
import 'package:e_auction/services/admin/admin_api.dart';
import 'package:e_auction/services/admin/admin_campaign_service.dart';
import 'package:e_auction/services/admin/admin_coupon_service.dart';
import 'package:e_auction/services/admin/admin_log_service.dart';
import 'package:e_auction/services/admin/admin_system_service.dart';
import 'package:e_auction/views/first_page/admin_dashboard/admin_system_page.dart' show compareVersions, parsePhones;
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

void main() {
  final calls = <String>[];
  final bodies = <String, Object?>{};
  late Map<String, Object?> routes;
  late Map<String, (int, String, String)> errors;

  setUp(() {
    calls.clear();
    bodies.clear();
    routes = {};
    errors = {};
    CmApi.baseUrl = 'http://cm.test/api/v1';
    TokenStore.instance = MemoryTokenStore('T');
    ApiClient.instance = ApiClient(client: MockClient((req) async {
      final key = '${req.method} ${req.url.path.replaceFirst('/api/v1', '')}';
      calls.add('$key${req.url.query.isEmpty ? '' : '?${req.url.query}'}');
      expect(req.headers['Authorization'], 'Bearer T');
      if (req.body.isNotEmpty) bodies[key] = jsonDecode(req.body);
      final err = errors[key];
      final body = err != null
          ? {'ok': false, 'error': {'code': err.$2, 'message': err.$3}}
          : {'ok': true, 'data': routes[key]};
      return http.Response.bytes(utf8.encode(jsonEncode(body)), err?.$1 ?? 200,
          headers: {'content-type': 'application/json; charset=utf-8'});
    }));
  });

  tearDown(() {
    CmApi.baseUrl = const String.fromEnvironment('CM_API_BASE');
    ApiClient.instance = ApiClient();
  });

  test('ต่อ query เฉพาะค่าที่ไม่ว่าง และเข้ารหัสภาษาไทย/อักขระพิเศษ', () {
    expect(AdminApi.query({'q': 'สมชาย a@b', 'status': null, 'role': '', 'page': 2}), '?q=%E0%B8%AA%E0%B8%A1%E0%B8%8A%E0%B8%B2%E0%B8%A2+a%40b&page=2');
    expect(AdminApi.query({}), '');
  });

  test('อ่านตัวเลขที่มาเป็นข้อความ (decimal ของ Laravel) ไม่พัง', () {
    final j = <String, dynamic>{'a': '10.00', 'b': 3, 'c': null, 'd': 'x', 'e': '7'};
    expect(j.number('a'), 10.0);
    expect(j.integer('a'), 10);
    expect(j.integer('b'), 3);
    expect(j.intOrNull('c'), isNull);
    expect(j.numberOrNull('d'), isNull);
    expect(j.integer('e'), 7);
  });

  group('คูปอง', () {
    test('รายการ · เปิด/ปิด · แจก · ที่ออกแล้ว ยกเลิก/ใช้ ส่ง path/body ถูก', () async {
      const s = AdminCouponService();
      routes['GET /biddee/admin/coupons'] = [
        {'id': 7, 'name': 'ลด', 'type': 'promotion', 'claim_code': 'NY', 'discount_type': 'amount', 'discount_value': '100.00', 'status': 'active', 'issued_count': 2},
      ];
      final c = (await s.list(q: ' NY ', status: 'active')).single;
      expect(calls.last, 'GET /biddee/admin/coupons?q=NY&status=active&per_page=100');
      expect(c.discountLabel, 'ลด 100 บาท');
      expect(c.typeLabel, 'โปรโมชัน (กรอกรหัส)');
      routes['POST /biddee/admin/coupons/7/status'] = {'id': 7, 'status': 'inactive'};
      expect((await s.setStatus(7, 'inactive')).isActive, isFalse);
      routes['POST /biddee/admin/coupons/7/issue'] = {'issued': 2, 'skipped': 0};
      final r = await s.issue(7, [52, 53]);
      expect((r.issued, r.skipped), (2, 0));
      expect(bodies['POST /biddee/admin/coupons/7/issue'], {'account_ids': [52, 53]});
      routes['GET /biddee/admin/coupon-redemptions'] = [
        {'id': 90, 'code': 'CP-90', 'status': 'active', 'coupon': {'name': 'ลด'}, 'account': {'customer_id': 4152, 'phone_masked': '******5252'}},
      ];
      final red = (await s.redemptions(q: '5252')).single;
      expect(red.accountName, 'สมาชิก #4152');
      expect(red.statusLabel, 'ใช้ได้');
      routes['POST /biddee/admin/coupon-redemptions/90/use'] = {'id': 90, 'status': 'used', 'discount_amount': '80.00'};
      expect((await s.useRedemption(90, amount: 800, orderRef: 'POS-1')).discountAmount, 80);
      expect(bodies['POST /biddee/admin/coupon-redemptions/90/use'], {'amount': 800.0, 'order_ref': 'POS-1'});
    });

    test('ยกเลิกใบที่ใช้แล้ว → COUPON_NOT_USABLE ข้อความไทยจากเซิร์ฟเวอร์', () async {
      errors['POST /biddee/admin/coupon-redemptions/9/cancel'] = (409, 'COUPON_NOT_USABLE', 'คูปองนี้ใช้ไม่ได้แล้ว');
      await expectLater(const AdminCouponService().cancelRedemption(9),
          throwsA(isA<AppError>().having((e) => e.code, 'code', 'COUPON_NOT_USABLE')));
    });
  });

  group('แคมเปญ', () {
    test('กลุ่มผู้รับ · สร้างตั้งเวลา (ส่งเวลาเป็น UTC) · ส่ง · ยกเลิก', () async {
      const s = AdminCampaignService();
      routes['GET /biddee/admin/campaigns/segments'] = [
        {'key': 'members', 'label': 'สมาชิกทั้งหมด', 'count': 120},
      ];
      final seg = (await s.segments()).single;
      expect((seg.key, seg.label, seg.count), ('members', 'สมาชิกทั้งหมด', 120));
      routes['POST /biddee/admin/campaigns'] = {'id': 6, 'status': 'scheduled'};
      final c = await s.create(
          name: ' ก ', segment: 'members', title: 'ห', body: 'ข', scheduledAt: DateTime.utc(2026, 12, 31, 2));
      expect(c.canCancel, isTrue);
      expect(bodies['POST /biddee/admin/campaigns'], {
        'name': 'ก', 'segment': 'members', 'title': 'ห', 'body': 'ข', 'legacy_quotation_id': null,
        'scheduled_at': '2026-12-31T02:00:00.000Z',
      });
      routes['POST /biddee/admin/campaigns/6/send'] = {'id': 6, 'status': 'sent', 'recipients_count': '40'};
      final sent = await s.send(6);
      expect((sent.statusLabel, sent.recipients, sent.editable), ('ส่งแล้ว', 40, false));
      errors['POST /biddee/admin/campaigns/7/cancel'] = (409, 'CAMPAIGN_NOT_SCHEDULED', 'แคมเปญนี้ไม่ได้ตั้งเวลาไว้');
      await expectLater(s.cancel(7), throwsA(isA<AppError>().having((e) => e.code, 'code', 'CAMPAIGN_NOT_SCHEDULED')));
    });
  });

  group('ตั้งค่าระบบ', () {
    test('บริการ: ไม่ส่ง allow = คงเดิม · SMS · เวอร์ชัน ส่งช่องว่างเป็น null', () async {
      const s = AdminSystemService();
      routes['PUT /biddee/admin/service'] = {'open': false, 'allow_masked': ['******1111'], 'allow_count': 1};
      final st = await s.setService(open: false);
      expect(bodies['PUT /biddee/admin/service'], {'open': false});
      expect((st.open, st.allowCount), (false, 1));
      expect(st.allowMasked, ['******1111']);
      // เซิร์ฟเวอร์รุ่นเก่า (ไม่มี allow_items) แก้ทีละเบอร์ไม่ได้
      expect(st.supportsItemEdit, isFalse);
      routes['PUT /biddee/admin/service'] = {
        'open': false, 'allow_masked': ['******2222'], 'allow_count': 1,
        'allow_items': [{'key': 'k2', 'masked': '******2222'}],
      };
      final st2 = await s.setService(open: false, add: ['0822222222'], remove: ['k1']);
      expect(bodies['PUT /biddee/admin/service'], {'open': false, 'allow_add': ['0822222222'], 'allow_remove': ['k1']});
      expect(st2.supportsItemEdit, isTrue);
      expect(st2.allowItems.single, (key: 'k2', masked: '******2222'));
      // ส่ง allow (แทนทั้งหมด) แล้วไม่ส่ง add/remove ปน · รายการว่างไม่ส่ง
      await s.setService(open: true, allow: ['0811111111'], add: ['0822222222']);
      expect(bodies['PUT /biddee/admin/service'], {'open': true, 'allow': ['0811111111']});
      await s.setService(open: true, add: const [], remove: const []);
      expect(bodies['PUT /biddee/admin/service'], {'open': true});
      routes['PUT /biddee/admin/sms'] = {'paused': false, 'summary': {'real_sending': true, 'otp_requested_today': 3}};
      final sms = await s.setSms(paused: false, reason: '  ');
      expect(bodies['PUT /biddee/admin/sms'], {'paused': false, 'reason': null});
      expect((sms.realSending, sms.otpToday), (true, 3));
      routes['PUT /biddee/admin/app-version'] = {'ios': {'min': '1.0.0'}, 'android': {}};
      await s.setAppVersion(iosMin: '1.0.0', iosLatest: ' ', androidMin: '', androidLatest: '1.2.0', message: '',
          iosStoreUrl: 'https://apps.apple.com/th/app/id123');
      // ลิงก์สโตร์เดิมส่งกลับ ไม่ให้กลายเป็น null (เซิร์ฟเวอร์บันทึกทั้งชุด)
      expect(bodies['PUT /biddee/admin/app-version'], {
        'ios': {'min': '1.0.0', 'latest': null, 'store_url': 'https://apps.apple.com/th/app/id123'},
        'android': {'min': null, 'latest': '1.2.0', 'store_url': null},
        'message': null,
      });
    });

    test('ตัวช่วย: แยกเบอร์ยกเว้น · เทียบเวอร์ชัน', () {
      expect(parsePhones('0811111111, 082-222-2222 0811111111'), ['0811111111', '0822222222']);
      expect(parsePhones(''), isEmpty);
      expect(parsePhones('12345'), isNull);
      expect(compareVersions('1.10.0', '1.9.9') > 0, isTrue);
      expect(compareVersions('1.2.0', '1.2.0'), 0);
      expect(compareVersions('1.1.0', '1.2.0') < 0, isTrue);
    });
  });

  group('สมาชิก', () {
    const row = {
      'id': 52, 'customer_id': 4101, 'display_name': '', 'phone_masked': '******5678', 'email_masked': 'so***@gmail.com',
      'email_verified': true, 'role': 'admin', 'status': 'suspended',
      'pin': {'set': true, 'locked': true, 'locked_until': '2026-12-05T10:15:00+07:00', 'failed_count': 5},
      'marketing_opt_in': true, 'is_self': false,
    };

    test('รายการ: ส่งตัวกรอง · อ่านแถว (ไม่มีชื่อใช้ "สมาชิก #เลข")', () async {
      routes['GET /biddee/admin/accounts'] = [row];
      final rows = await const AdminAccountService().list(q: ' 5678 ', status: 'suspended', pinLocked: true);
      expect(calls.single, 'GET /biddee/admin/accounts?q=5678&status=suspended&pin_locked=1&page=1&per_page=30');
      final a = rows.single;
      expect(a.label, 'สมาชิก #4101');
      expect(a.isAdmin, isTrue);
      expect(a.isActive, isFalse);
      expect(a.statusLabel, 'ระงับ');
      expect(a.pinLocked, isTrue);
      expect(a.pinFailed, 5);
      expect(a.marketingOptIn, isTrue);
    });

    test('คำสั่ง: ระงับ · ปลดล็อก · ตั้งบทบาท · ดูเบอร์/อีเมลเต็ม · ล้างอีเมล', () async {
      const s = AdminAccountService();
      routes['POST /biddee/admin/accounts/52/status'] = row;
      routes['POST /biddee/admin/accounts/52/unlock-pin'] = row;
      routes['PUT /biddee/admin/accounts/52/role'] = row;
      routes['POST /biddee/admin/accounts/52/reveal-phone'] = {'phone': '0812345678'};
      routes['POST /biddee/admin/accounts/52/reveal-email'] = {'email': 'somchai@gmail.com', 'email_verified': true};
      routes['POST /biddee/admin/accounts/52/clear-email'] = row;
      await s.setStatus(52, 'suspended');
      await s.unlockPin(52);
      await s.setRole(52, 'customer');
      expect(await s.revealPhone(52), '0812345678');
      expect(await s.revealEmail(52), 'somchai@gmail.com');
      await s.clearEmail(52);
      expect(bodies['POST /biddee/admin/accounts/52/status'], {'status': 'suspended'});
      expect(bodies['PUT /biddee/admin/accounts/52/role'], {'role': 'customer'});
    });

    test('ระงับตัวเอง → AppError ข้อความจากเซิร์ฟเวอร์', () async {
      errors['POST /biddee/admin/accounts/1/status'] = (422, 'CANNOT_SUSPEND_SELF', 'ระงับบัญชีของตัวเองไม่ได้');
      await expectLater(const AdminAccountService().setStatus(1, 'suspended'),
          throwsA(isA<AppError>().having((e) => e.code, 'code', 'CANNOT_SUSPEND_SELF').having((e) => e.message, 'm', 'ระงับบัญชีของตัวเองไม่ได้')));
    });

    test('superadmin: role superadmin นับเป็นแอดมิน · บัญชีลบเอง · กรอง role=superadmin · 403 SUPERADMIN_REQUIRED', () async {
      routes['GET /biddee/admin/accounts'] = [
        {...row, 'role': 'superadmin', 'status': 'active'},
        {...row, 'id': 53, 'role': 'customer', 'status': 'deleted'},
      ];
      final rows = await const AdminAccountService().list(role: 'superadmin');
      expect(calls.single, contains('role=superadmin'));
      expect(rows[0].isAdmin, isTrue);
      expect(rows[0].isSuperAdmin, isTrue);
      expect(rows[0].roleLabel, 'superadmin');
      expect(rows[1].isDeleted, isTrue);
      expect(rows[1].isAdmin, isFalse);
      expect(rows[1].roleLabel, 'สมาชิก');
      errors['PUT /biddee/admin/accounts/53/role'] = (403, 'SUPERADMIN_REQUIRED', 'ต้องเป็น superadmin');
      await expectLater(const AdminAccountService().setRole(53, 'admin'),
          throwsA(isA<AppError>().having((e) => e.code, 'code', 'SUPERADMIN_REQUIRED').having((e) => e.message, 'm', 'ต้องเป็น superadmin')));
    });

    test('ตั้งค่าบริการ: can_close จากเซิร์ฟเวอร์ · ไม่มีช่องนี้ (เซิร์ฟเวอร์รุ่นก่อน) ถือว่าปิดได้', () async {
      routes['GET /biddee/admin/service'] = {'open': true, 'can_close': false, 'allow_count': 0};
      expect((await const AdminSystemService().service()).canClose, isFalse);
      routes['GET /biddee/admin/service'] = {'open': true, 'allow_count': 0};
      expect((await const AdminSystemService().service()).canClose, isTrue);
    });
  });

  group('บันทึกระบบ', () {
    const s = AdminLogService(perPage: 2);

    test('audit: ส่งตัวกรอง + ช่วงวันที่ Y-m-d + page/per_page · ได้ครบ per_page = มีหน้าถัดไป', () async {
      routes['GET /biddee/admin/logs/audit'] = [
        {'id': 9, 'action': 'account.suspend', 'actor_type': 'admin_user', 'actor_label': 'แอดมินหลังบ้าน', 'actor_id': 3,
         'target_type': 'App\\Models\\Biddee\\Account', 'target_label': 'Account', 'target_id': '52', 'meta': {'phone': '******5678'},
         'ip': '10.0.0.1', 'created_at': '2026-12-09T10:00:00+07:00'},
        {'id': 8, 'action': 'system.boot', 'actor_type': null, 'actor_label': 'ระบบ', 'actor_id': null, 'target_label': null, 'meta': null},
      ];
      final p = await s.audit(q: ' suspend ', actorType: 'admin_user', from: DateTime(2026, 12, 1), until: DateTime(2026, 12, 9), page: 2);
      expect(calls.last,
          'GET /biddee/admin/logs/audit?q=suspend&actor_type=admin_user&from=2026-12-01&until=2026-12-09&page=2&per_page=2');
      expect(p.hasMore, isTrue);
      expect(p.items[0].actor, 'แอดมินหลังบ้าน #3');
      expect(p.items[0].target, 'Account #52');
      expect(p.items[0].meta, {'phone': '******5678'});
      expect(p.items[1].actor, 'ระบบ');
      expect(p.items[1].target, '');
      routes['GET /biddee/admin/logs/audit'] = [
        {'id': 7, 'action': 'x'},
      ];
      expect((await s.audit()).hasMore, isFalse, reason: 'ได้น้อยกว่า per_page = หน้าสุดท้าย');
      expect(calls.last, 'GET /biddee/admin/logs/audit?page=1&per_page=2');
    });

    test('นำเข้า: รายการ + รวมจำนวน · รายละเอียดมีสรุปตามรหัสและ issue กรอง entity/code', () async {
      routes['GET /biddee/admin/logs/imports'] = [
        {'id': 4, 'mode': 'rehearsal', 'status': 'succeeded', 'issues_count': 3, 'run_by': 'cli', 'started_at': '2026-12-08T22:00:00+07:00',
         'counts': [{'entity': 'accounts', 'inserted': 10, 'updated': 2, 'skipped': 1}, {'entity': 'products', 'inserted': 5, 'updated': 0, 'skipped': 0}]},
      ];
      final r = (await s.imports(mode: 'rehearsal', status: 'succeeded')).items.single;
      expect(calls.last, 'GET /biddee/admin/logs/imports?mode=rehearsal&status=succeeded&page=1&per_page=2');
      expect((r.modeLabel, r.statusLabel, r.totalInserted, r.totalUpdated, r.totalSkipped), ('ซ้อม', 'สำเร็จ', 15, 2, 1));
      routes['GET /biddee/admin/logs/imports/4'] = {
        'id': 4, 'mode': 'final', 'status': 'failed', 'issues_count': 3, 'counts': [],
        'issue_summary': [{'entity': 'accounts', 'code': 'bad_phone', 'count': 2}, {'entity': 'products', 'code': 'no_seller', 'count': 1}],
        'issues': [{'id': 1, 'entity': 'accounts', 'legacy_id': '77', 'code': 'bad_phone', 'detail': {'phone': '******12'}}],
      };
      final d = await s.importRun(4, entity: 'accounts', code: 'bad_phone', page: 3);
      expect(calls.last, 'GET /biddee/admin/logs/imports/4?entity=accounts&code=bad_phone&page=3&per_page=2');
      expect(d.run.modeLabel, 'รอบจริง');
      expect(d.run.statusLabel, 'ล้มเหลว');
      expect(d.summary.first, (entity: 'accounts', code: 'bad_phone', count: 2));
      expect(d.issues.single.legacyId, '77');
    });

    test('log จากแอป: รายการ/กลุ่ม/รายละเอียด (stack context) · push · API ไม่แบ่งหน้า', () async {
      routes['GET /biddee/admin/logs/app'] = [
        {'id': 31, 'level': 'error', 'message': 'พัง ******5678', 'platform': 'ios', 'app_version': '1.2.0', 'account_id': 52, 'fingerprint': 'abc'},
      ];
      final a = (await s.appLogs(q: 'พัง', level: 'error', platform: 'ios', fingerprint: 'abc')).items.single;
      expect(calls.last, startsWith('GET /biddee/admin/logs/app?q=%E0%B8%9E'));
      expect(calls.last, endsWith('&level=error&platform=ios&fingerprint=abc&page=1&per_page=2'));
      expect((a.id, a.accountId, a.stack), (31, 52, null));
      routes['GET /biddee/admin/logs/app/31'] = {'id': 31, 'level': 'error', 'message': 'พัง', 'stack': '#0 main', 'context': {'screen': 'home'}, 'os_version': '18.1'};
      final detail = await s.appLog(31);
      expect((detail.stack, detail.osVersion), ('#0 main', '18.1'));
      expect(detail.context, {'screen': 'home'});
      routes['GET /biddee/admin/logs/app/groups'] = [
        {'fingerprint': 'abc', 'level': 'fatal', 'message': 'พัง', 'occurrences': '12', 'devices': 3, 'last_seen': '2026-12-09T09:00:00+07:00'},
      ];
      final g = (await s.appGroups(level: 'fatal')).items.single;
      expect(calls.last, 'GET /biddee/admin/logs/app/groups?level=fatal&page=1&per_page=2');
      expect((g.occurrences, g.devices), (12, 3));
      routes['GET /biddee/admin/logs/push'] = [
        {'id': 5, 'type': 'won', 'target_kind': 'token', 'target': 'fcmTOKEN1234…', 'account_id': 52, 'title': 'ชนะ', 'body': '', 'status': 'logged'},
      ];
      final push = (await s.push(status: 'logged', q: '  ')).items.single;
      expect(calls.last, 'GET /biddee/admin/logs/push?status=logged&page=1&per_page=2');
      expect(push.statusLabel, 'จดไว้ (ไม่ได้ส่งจริง)');
      expect(push.target, 'fcmTOKEN1234…');
      routes['GET /biddee/admin/logs/push'] = [
        {'id': 6, 'type': 'won', 'target_kind': 'account', 'target': 'customer:52', 'account_id': 52, 'title': 'ชนะ', 'body': '', 'status': 'no_device'},
      ];
      expect((await s.push(status: 'no_device')).items.single.statusLabel, 'ไม่มีเครื่องรับ');
      routes['GET /biddee/admin/logs/api'] = {
        'files': ['laravel-2026-12-09.log', 'laravel-2026-12-08.log'], 'file': 'laravel-2026-12-09.log',
        'entries': [{'time': '2026-12-09 10:00:01', 'channel': 'production', 'level': 'error', 'text': '[..] production.ERROR: x'},
                    {'time': null, 'channel': null, 'level': null, 'text': 'ต่อบรรทัด'}],
      };
      final api = await s.api(file: 'laravel-2026-12-08.log', level: 'error', limit: 300);
      expect(calls.last, 'GET /biddee/admin/logs/api?file=laravel-2026-12-08.log&level=error&limit=300');
      expect(api.files, hasLength(2));
      expect(api.entries[1].level, isNull);
    });

    test('ไม่ใช่แอดมิน → 403 เป็น AppError ข้อความไทยจากเซิร์ฟเวอร์', () async {
      errors['GET /biddee/admin/logs/push'] = (403, 'FORBIDDEN', 'เฉพาะผู้ดูแลระบบ');
      await expectLater(s.push(), throwsA(isA<AppError>().having((e) => e.message, 'm', 'เฉพาะผู้ดูแลระบบ')));
    });
  });
}
