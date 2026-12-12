// service ตั้งค่าอีเมล SMS Push ERP (superadmin · ทาง cm-api): path/body ตามสัญญา · ส่งเฉพาะช่องที่เปลี่ยน
// ค่าลับว่าง = ไม่เปลี่ยน · ช่องที่ล็อกด้วย .env ไม่ส่ง · ป้ายสถานะ · error เป็นข้อความไทย · ค่าในไฟล์นี้เป็นค่าสมมติ
import 'dart:convert';

import 'package:e_auction/core/api_client.dart';
import 'package:e_auction/core/app_error.dart';
import 'package:e_auction/core/cm_api.dart';
import 'package:e_auction/core/token_store.dart';
import 'package:e_auction/services/admin/admin_system_config_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import '../flows/flow_6_admin_test.dart' show cfgField, cfgGroup;

void main() {
  final calls = <String>[];
  final bodies = <String, Object?>{};
  late Map<String, Object?> routes;
  late Map<String, (int, String, String)> errors;
  const s = AdminSystemConfigService();

  setUp(() {
    calls.clear();
    bodies.clear();
    routes = {};
    errors = {};
    CmApi.baseUrl = 'http://cm.test/api/v1';
    TokenStore.instance = MemoryTokenStore('T');
    ApiClient.instance = ApiClient(client: MockClient((req) async {
      final key = '${req.method} ${req.url.path.replaceFirst('/api/v1', '')}';
      calls.add(key);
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

  test('อ่านทุกกลุ่ม: ป้ายสถานะ ตั้งใน .env / ตั้งแล้ว / ค่าเริ่มต้น / ยังไม่ตั้ง · ค่าลับไม่มีค่า · service account', () async {
    routes['GET /biddee/admin/system-settings'] = {
      'groups': [for (final g in ['mail', 'sms', 'push', 'erp', 'general']) cfgGroup(g, saSource: g == 'push' ? 'file' : 'none')],
    };
    final groups = await s.groups();
    expect(calls.single, 'GET /biddee/admin/system-settings');
    expect(groups.map((g) => g.group), ['mail', 'sms', 'push', 'erp', 'general']);
    final mail = groups.first;
    expect(mail.testable, isTrue);
    expect(mail.updatedAt, isNotNull);
    expect(mail.field('host')!.status, ConfigStatus.env);
    expect(mail.field('host')!.editable, isFalse);
    expect(mail.field('host')!.lockedReason, 'ตั้งใน .env (แก้ที่นี่ไม่ได้)');
    expect(mail.field('mailer')!.status, ConfigStatus.set);
    expect(mail.field('mailer')!.display, 'ตัวเลือก smtp');
    expect(mail.field('port')!.status, ConfigStatus.defaults);
    expect(mail.field('from_address')!.status, ConfigStatus.unset);
    final pw = mail.field('password')!;
    expect((pw.secret, pw.value, pw.status, pw.display), (true, null, ConfigStatus.set, 'ตั้งแล้ว (ซ่อนค่า)'));
    final sms = groups[1];
    expect(sms.field('api_key')!.status, ConfigStatus.unset);
    expect(sms.unsetCount, 2);
    expect(sms.lockedCount, 2);
    final push = groups[2];
    expect(push.serviceAccount!.source, 'file');
    expect(push.serviceAccount!.projectId, 'demo-project');
    expect(push.field('service_account')!.status, ConfigStatus.file);
    expect(push.field('service_account')!.editable, isFalse);
    expect(groups[3].field('enabled')!.display, 'ปิด');
    expect(groups[4].testable, isFalse);
  });

  test('กลุ่มการแจ้งเตือน: มีคำอธิบายกลุ่ม · ไม่มีปุ่มทดสอบ · สวิตช์ค่าเริ่มต้นเปิด · ปิดแล้วส่ง false', () {
    final g = ConfigGroup({
      'group': 'notify',
      'label': 'การแจ้งเตือน',
      'testable': false,
      'help': 'push แจ้งผู้ชนะ แชท และประกาศผลประมูลปิดไม่ได้',
      'fields': [
        {'key': 'campaigns', 'label': 'ส่งแคมเปญ', 'type': 'bool', 'secret': false, 'env': null, 'source': 'default', 'locked': false, 'is_set': true, 'value': true},
      ],
    });
    expect((g.testable, g.help), (false, 'push แจ้งผู้ชนะ แชท และประกาศผลประมูลปิดไม่ได้'));
    final f = g.field('campaigns')!;
    expect((f.display, f.status, f.editable), ('เปิด', ConfigStatus.defaults, true));
    expect(g.diff({'campaigns': true}).values, isEmpty);
    expect(g.diff({'campaigns': false}).values, {'campaigns': false});
    expect(ConfigGroup(cfgGroup('mail')).help, isNull);
  });

  test('diff: ส่งเฉพาะช่องที่เปลี่ยน · int เป็นตัวเลข · ลบจนว่าง = null · ค่าลับว่างไม่ส่ง · ช่องล็อกไม่ส่ง · clear เฉพาะค่าลับที่ตั้งแล้ว', () {
    final mail = ConfigGroup(cfgGroup('mail'));
    var d = mail.diff({'mailer': 'smtp', 'host': 'evil.example.test', 'port': '587', 'username': 'noreply@example.test', 'password': '', 'from_name': 'BidDee'});
    expect(d.values, isEmpty, reason: 'ไม่ได้แก้อะไร · host ล็อกด้วย .env');
    expect(d.clear, isEmpty);
    d = mail.diff({'port': ' 465 ', 'password': 'รหัสใหม่', 'username': '', 'encryption': 'tls', 'from_name': 'BidDee'});
    expect(d.values, {'port': 465, 'password': 'รหัสใหม่', 'username': null, 'encryption': 'tls'});
    d = mail.diff({'password': ''}, clear: {'password', 'host'});
    expect(d.values, isEmpty);
    expect(d.clear, ['password']);
    // ค่าลับที่ยังไม่ตั้ง ล้างไม่ได้ (ไม่มีอะไรให้ล้าง)
    final sms = ConfigGroup(cfgGroup('sms'));
    expect(sms.diff({}, clear: {'api_key'}).clear, isEmpty);
    // bool
    final erp = ConfigGroup(cfgGroup('erp'));
    expect(erp.diff({'enabled': false}).values, isEmpty);
    expect(erp.diff({'enabled': true, 'url': 'https://erp.example.test/hook', 'client': 'cmi_abcd'}).values,
        {'enabled': true, 'url': 'https://erp.example.test/hook', 'client': 'cmi_abcd'});
  });

  test('บันทึก: PUT values + clear · อ่าน changed/cleared/ignored และสรุปเป็นชื่อช่องภาษาไทย', () async {
    routes['PUT /biddee/admin/system-settings/mail'] = {
      ...cfgGroup('mail', mail: {'port': 465}), 'changed': ['port'], 'cleared': ['password'], 'ignored': ['host'],
    };
    final r = await s.save('mail', values: {'port': 465, 'host': 'x'}, clear: ['password']);
    expect(bodies['PUT /biddee/admin/system-settings/mail'], {'values': {'port': 465, 'host': 'x'}, 'clear': ['password']});
    expect(r.group.field('port')!.value, 465);
    expect(r.nothingChanged, isFalse);
    expect(r.summary, 'บันทึกแล้ว: พอร์ต · ล้างค่า: รหัสผ่าน SMTP · ข้าม (ตั้งใน .env): SMTP host');
    // ไม่มี clear = ไม่ส่งช่อง clear
    routes['PUT /biddee/admin/system-settings/general'] = {...cfgGroup('general'), 'changed': <String>[], 'cleared': <String>[], 'ignored': <String>[]};
    final none = await s.save('general', values: {'company_name': 'บริษัท ตัวอย่าง'});
    expect(bodies['PUT /biddee/admin/system-settings/general'], {'values': {'company_name': 'บริษัท ตัวอย่าง'}});
    expect(none.summary, 'ไม่มีค่าที่เปลี่ยน');
  });

  test('อัปโหลด service account เป็นข้อความ JSON · ทดสอบ: อีเมลส่ง to · กลุ่มอื่นไม่มี body · ok=false ยังเป็นผลปกติ', () async {
    routes['POST /biddee/admin/system-settings/push/service-account'] = {
      ...cfgGroup('push', saSource: 'database'), 'changed': ['service_account'],
    };
    final up = await s.uploadServiceAccount('  {"type":"service_account"}\n');
    expect(bodies['POST /biddee/admin/system-settings/push/service-account'], {'json': '{"type":"service_account"}'});
    expect(up.group.serviceAccount!.source, 'database');
    expect(up.group.serviceAccount!.sourceLabel, 'อัปโหลดจากหน้านี้');

    routes['POST /biddee/admin/system-settings/mail/test'] = {'group': 'mail', 'ok': true, 'sent': false, 'mailer': 'log', 'message': 'เขียนลง log แล้ว'};
    final m = await s.test('mail', to: ' owner@example.test ');
    expect(bodies['POST /biddee/admin/system-settings/mail/test'], {'to': 'owner@example.test'});
    expect((m.ok, m.message, m.raw['mailer']), (true, 'เขียนลง log แล้ว', 'log'));

    routes['POST /biddee/admin/system-settings/erp/test'] = {'group': 'erp', 'ok': false, 'host': null, 'http_status': null};
    final e = await s.test('erp');
    expect(bodies.containsKey('POST /biddee/admin/system-settings/erp/test'), isFalse);
    expect((e.ok, e.message), (false, 'ทดสอบไม่ผ่าน'));
  });

  test('error: ไม่ใช่ superadmin / service account ผิด / ค่าไม่ครบ → AppError ข้อความไทยจากเซิร์ฟเวอร์ + code', () async {
    errors['GET /biddee/admin/system-settings'] = (403, 'SUPERADMIN_REQUIRED', 'คำสั่งนี้ทำได้เฉพาะ superadmin');
    await expectLater(s.groups(), throwsA(isA<AppError>()
        .having((e) => e.code, 'code', 'SUPERADMIN_REQUIRED')
        .having((e) => e.message, 'message', 'คำสั่งนี้ทำได้เฉพาะ superadmin')));
    errors['POST /biddee/admin/system-settings/push/service-account'] = (422, 'INVALID_SERVICE_ACCOUNT', 'ไม่มี private_key');
    await expectLater(s.uploadServiceAccount('{}'),
        throwsA(isA<AppError>().having((e) => e.message, 'message', 'ไม่มี private_key')));
    errors['PUT /biddee/admin/system-settings/sms'] = (422, 'SMS_CONFIG_INCOMPLETE', 'ส่งจริงต้องตั้ง API key');
    await expectLater(s.save('sms', values: {'driver': 'thaibulksms'}),
        throwsA(isA<AppError>().having((e) => e.code, 'code', 'SMS_CONFIG_INCOMPLETE')));
  });

  test('ช่องที่ไม่รู้จักชนิด/ข้อมูลไม่ครบ ไม่พัง', () {
    final f = ConfigField(cfgField('x', 'X', 'weird'));
    expect((f.type, f.editable, f.status, f.display), ('weird', true, ConfigStatus.unset, '-'));
    final g = ConfigGroup(<String, dynamic>{'group': 'mail'});
    expect((g.label, g.fields.length, g.serviceAccount, g.updatedAt), ('mail', 0, null, null));
  });
}
