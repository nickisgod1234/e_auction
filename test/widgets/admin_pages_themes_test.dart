// หน้าแอดมินใหม่ (สมาชิก คูปอง แคมเปญ ตั้งค่าระบบ ตั้งค่าอีเมล SMS Push ERP) วาดได้ครบทั้ง 4 ธีม บนจอมือถือแคบ 360 px ไม่ล้นจอ
// backend ปลอมตอบแทน cm-api · ค่าในไฟล์นี้เป็นค่าสมมติ
import 'package:e_auction/core/api_client.dart';
import 'package:e_auction/core/cm_api.dart';
import 'package:e_auction/theme/app_theme.dart';
import 'package:e_auction/views/first_page/admin_dashboard/admin_accounts_page.dart';
import 'package:e_auction/views/first_page/admin_dashboard/admin_campaigns_page.dart';
import 'package:e_auction/services/admin/admin_coupon_service.dart';
import 'package:e_auction/views/first_page/admin_dashboard/admin_coupon_issue_page.dart';
import 'package:e_auction/views/first_page/admin_dashboard/admin_coupons_page.dart';
import 'package:e_auction/views/first_page/admin_dashboard/admin_system_page.dart';
import 'package:e_auction/views/first_page/admin_dashboard/admin_system_config_page.dart';
import 'package:e_auction/services/admin/admin_system_config_service.dart';
import 'package:e_auction/views/first_page/admin_dashboard/admin_integrations_page.dart';
import 'package:e_auction/views/first_page/admin_dashboard/admin_log_app_pages.dart';
import 'package:e_auction/views/first_page/admin_dashboard/admin_logs_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../flows/flow_6_admin_test.dart' show AdminBackend, accountRow, cfgGroup;

void main() {
  late AdminBackend be;

  setUp(() {
    SharedPreferences.setMockInitialValues({'id': '4152', 'token_otp': 'cm-api', 'is_admin': true});
    be = AdminBackend()..install();
    be.routes['GET /biddee/admin/accounts'] = [accountRow(52, locked: true), accountRow(53, status: 'suspended', role: 'admin')];
    be.routes['GET /biddee/admin/coupons'] = [
      {'id': 7, 'name': 'คูปองส่วนลดต้อนรับสมาชิกใหม่ชื่อยาวมากเพื่อทดสอบการตัดคำ', 'type': 'promotion', 'claim_code': 'WELCOMENEWMEMBER2026',
       'discount_type': 'percent', 'discount_value': '12.50', 'status': 'active', 'issued_count': 12345},
    ];
    be.routes['GET /biddee/admin/campaigns'] = [
      {'id': 5, 'name': 'แคมเปญปีใหม่ชื่อยาวมากเพื่อทดสอบการตัดคำบนจอเล็ก', 'segment_label': 'สมาชิกทั้งหมด', 'title': 'ลดทั้งร้าน',
       'body': 'ข้อความ', 'status': 'scheduled', 'scheduled_at': '2026-12-31T09:00:00+07:00'},
    ];
    be.routes['GET /biddee/admin/service'] = {
      'open': false, 'allow_masked': ['******1111', '******2222', '******3333'], 'allow_count': 3,
      'allow_items': [for (final m in ['******1111', '******2222', '******3333']) {'key': m, 'masked': m}],
    };
    be.routes['GET /biddee/admin/sms'] = {
      'paused': true, 'reason': 'เครดิตใกล้หมด', 'paused_at': '2026-12-05T10:00:00+07:00', 'paused_by': 'แอดมิน',
      'summary': {'driver': 'thaibulksms', 'real_sending': true, 'otp_requested_today': 1234, 'sms_sent_today': 1200},
    };
    be.routes['GET /biddee/admin/integrations'] = [
      {
        'id': 3, 'name': 'ERP ระบบบัญชีและจัดซื้อของบริษัท', 'key_prefix': 'cmk_erp_abcdef', 'scopes': ['read', 'ack'], 'usable': true,
        'last_used_at': '2026-12-08T09:00:00+07:00',
        'stale_acks': [{'topic': 'auction_result', 'count': 12, 'oldest': '2026-12-08T01:00:00Z'}],
        'push': {'enabled': true, 'state': 'misconfigured', 'problem': 'ยังไม่ได้ตั้ง INTEGRATION_PUSH_ERP_SECRET ใน .env ของเซิร์ฟเวอร์',
          'host': 'erp.cm-mecustomers.example.test', 'pending': 1234, 'failures': 12, 'last_error': 'HTTP 500 Internal Server Error จากปลายทาง',
          'rejections': 7, 'max_attempts': 10, 'skipped': 25,
          'skipped_items': [
            for (final i in [1, 2])
              {'id': i, 'outbox_id': 123450 + i, 'topic': 'auction_result_long_topic_name', 'event': 'upsert', 'attempts': 10,
               'last_status': 422, 'last_error': 'ปลายทางตอบ HTTP 422: ข้อมูลผู้ขายไม่ครบถ้วนตามรูปแบบที่ระบบบัญชีกำหนดไว้ยาวมาก',
               'skipped_at': '2026-12-08T21:00:00+07:00'},
          ]},
      },
    ];
    // บันทึกระบบ: ข้อความยาวเพื่อดูว่าตัดคำ/ไม่ล้นจอ
    const long = 'ข้อความยาวมากเพื่อทดสอบการตัดคำบนจอเล็ก ข้อความยาวมากเพื่อทดสอบการตัดคำบนจอเล็ก ข้อความยาวมากเพื่อทดสอบการตัดคำบนจอเล็ก ข้อความยาวมากเพื่อทดสอบการตัดคำบนจอเล็ก';
    be.routes['GET /biddee/admin/logs/audit'] = [
      {'id': 9, 'action': 'account.suspend_with_a_very_long_action_name', 'actor_label': 'แอดมินหลังบ้าน', 'actor_id': 3,
       'target_label': 'Account', 'target_id': '123456', 'meta': {'reason': long}, 'created_at': '2026-12-09T10:00:00+07:00'},
    ];
    be.routes['GET /biddee/admin/logs/imports/4'] = {
      'id': 4, 'mode': 'rehearsal', 'status': 'failed', 'issues_count': 12345, 'run_by': 'cli ผู้ดูแลระบบชื่อยาว',
      'counts': [{'entity': 'technician_portfolio_images_long', 'inserted': 1234567, 'updated': 123456, 'skipped': 12345}],
      'issue_summary': [for (final c in ['bad_phone_number_format', 'missing_seller', 'image_not_found']) {'entity': 'products', 'code': c, 'count': 1234}],
      'issues': [{'id': 1, 'entity': 'products', 'legacy_id': '1234567890', 'code': 'image_not_found', 'detail': {'path': long}}],
    };
    be.routes['GET /biddee/admin/logs/app/groups'] = [
      {'fingerprint': 'fp1', 'level': 'fatal', 'message': long, 'occurrences': 123456, 'devices': 12345,
       'last_seen': '2026-12-09T09:00:00+07:00', 'latest_version': '10.20.30'},
    ];
    be.routes['GET /biddee/admin/logs/app/31'] = {
      'id': 31, 'level': 'fatal', 'message': long, 'platform': 'android', 'os_version': '16', 'app_version': '1.2.0', 'build': '30',
      'device_model': 'Galaxy S26 Ultra รุ่นยาวมาก', 'stack': '#0 ' * 80, 'context': {'screen': long}, 'fingerprint': 'f' * 40,
    };
    be.routes['GET /biddee/admin/logs/push'] = [
      {'id': 5, 'type': 'campaign', 'target_kind': 'token', 'target': 'fcmTOKEN1234…', 'account_id': 52, 'title': long, 'body': long,
       'status': 'logged', 'error': long, 'created_at': '2026-12-09T09:00:00+07:00'},
    ];
    be.routes['GET /biddee/admin/logs/api'] = {
      'files': ['laravel-2026-12-09-with-a-very-long-file-name.log'], 'file': 'laravel-2026-12-09-with-a-very-long-file-name.log',
      'entries': [{'time': '2026-12-09 10:00:01', 'channel': 'production', 'level': 'emergency', 'text': long}],
    };
    be.routes['GET /biddee/admin/system-settings'] = {
      'groups': [
        for (final g in ['mail', 'sms', 'push', 'erp', 'general'])
          cfgGroup(g, saSource: 'database', mail: {'from_address': 'notification-sender-with-a-very-long-name@example.test'}),
      ],
    };
    be.routes['GET /biddee/admin/app-version'] = {
      'message': null, 'ios': {'min': '1.0.0', 'latest': '1.10.0'}, 'android': {'min': '1.0.0', 'latest': '1.10.0'},
    };
  });

  tearDown(() {
    CmApi.baseUrl = const String.fromEnvironment('CM_API_BASE');
    ApiClient.instance = ApiClient();
  });

  final pages = <String, Widget Function()>{
    'สมาชิก': () => const AdminAccountsPage(),
    'คูปอง': () => const AdminCouponsPage(),
    'ฟอร์มคูปอง (ช่วงเวลาแจก)': () => AdminCouponFormPage(
        coupon: AdminCoupon({'id': 7, 'name': 'คูปองชื่อยาวมากเพื่อทดสอบการตัดคำบนจอเล็ก', 'type': 'special', 'discount_type': 'amount',
          'discount_value': 100, 'starts_at': '2026-12-01T00:00:00+07:00', 'ends_at': '2026-12-31T23:59:00+07:00'})),
    'แจกคูปอง': () => AdminCouponIssuePage(coupon: AdminCoupon({'id': 7, 'name': 'คูปองชื่อยาวมากเพื่อทดสอบการตัดคำบนจอเล็กมากๆ'})),
    'แคมเปญ': () => const AdminCampaignsPage(),
    'ตั้งค่าระบบ': () => const AdminSystemPage(),
    'ตั้งค่าอีเมล SMS Push ERP': () => const AdminSystemConfigPage(),
    'แก้ค่าอีเมล': () => AdminSystemConfigEditPage(group: ConfigGroup(cfgGroup('mail'))),
    'ระบบที่เชื่อมต่อ': () => const AdminIntegrationsPage(),
    'บันทึกระบบ': () => const AdminLogsPage(),
    'การทำงานของแอดมิน': () => const AdminAuditLogPage(),
    'รายละเอียดรอบนำเข้า': () => const AdminImportRunPage(id: 4),
    'บันทึกจากแอป (รวมกลุ่ม)': () => const AdminAppLogGroupsPage(),
    'บันทึกจากแอป (รายละเอียด)': () => const AdminAppLogDetailPage(id: 31),
    'ประวัติ push': () => const AdminPushLogsPage(),
    'บันทึกของ API': () => const AdminApiLogsPage(),
  };

  for (final id in AppThemeId.values) {
    for (final page in pages.entries) {
      testWidgets('ธีม ${id.label}: หน้า${page.key} วาดได้ไม่ล้นจอ (จอ 360 px)', (tester) async {
        tester.view.physicalSize = const Size(1080, 2340);
        tester.view.devicePixelRatio = 3;
        addTearDown(tester.view.reset);
        await tester.pumpWidget(MaterialApp(theme: AppTheme.build(id), home: page.value()));
        for (var i = 0; i < 5; i++) {
          await tester.pump(const Duration(milliseconds: 100));
        }
        expect(tester.takeException(), isNull);
        expect(find.byType(CircularProgressIndicator), findsNothing, reason: 'โหลดเสร็จแล้ว');
      });
    }
  }
}
