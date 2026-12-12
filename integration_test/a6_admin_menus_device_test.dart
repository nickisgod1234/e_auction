// A6 เมนูแอดมินใหม่บนเครื่องจริง (patrol) ทาง cm-api ตัว dev · อ่านอย่างเดียว (ไม่กดคำสั่งใดๆ)
// ต้องรันด้วย --dart-define=CM_API_BASE=<cm-api ตัว dev> และ --dart-define-from-file=build/pin/demo.env
// (tool/dev_device_tests.sh a6 ใส่ให้)
//
// เปิดหน้า สมาชิก · คูปอง · แคมเปญ push · ตั้งค่าระบบ · สินค้าไม่ทราบผู้ขาย
// และบันทึกระบบ (9 ธ.ค.): การทำงานแอดมิน · ผลนำเข้า · บันทึกจากแอป (รายการ/รวมกลุ่ม) · push · API
// - บัญชีทดสอบไม่ใช่แอดมิน → เซิร์ฟเวอร์ปฏิเสธ (403) ทุกหน้าแสดงข้อความไทย "ผู้ดูแลระบบ" ไม่พัง
// - ถ้ารันด้วยบัญชีแอดมิน → ทุกหน้าโหลดเสร็จ (รายการ/ว่าง) ไม่มีข้อผิดพลาด

import 'package:e_auction/core/app_error.dart';
import 'package:e_auction/core/cm_api.dart';
import 'package:e_auction/core/token_store.dart';
import 'package:e_auction/main.dart' as app;
import 'package:e_auction/services/admin/admin_account_service.dart';
import 'package:e_auction/views/first_page/admin_dashboard/admin_accounts_page.dart';
import 'package:e_auction/views/first_page/admin_dashboard/admin_campaigns_page.dart';
import 'package:e_auction/views/first_page/admin_dashboard/admin_coupons_page.dart';
import 'package:e_auction/views/first_page/admin_dashboard/admin_log_app_pages.dart';
import 'package:e_auction/views/first_page/admin_dashboard/admin_logs_page.dart';
import 'package:e_auction/views/first_page/admin_dashboard/admin_system_page.dart';
import 'package:e_auction/views/first_page/admin_dashboard/admin_unresolved_seller_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:patrol/patrol.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../test/flows/flow_harness.dart';
import 'support/test_login.dart';

const _wait = Duration(seconds: 25);

void main() {
  patrolTest('ขั้น 6 · D6ADM บนเครื่อง: เมนูแอดมินใหม่อ่านจาก cm-api (สิทธิ์ตามเซิร์ฟเวอร์)',
      config: const PatrolTesterConfig(settlePolicy: SettlePolicy.trySettle), ($) async {
    final path = FlowPath(6, 'D6ADM', 'บนเครื่อง: สมาชิก คูปอง แคมเปญ ตั้งค่าระบบ สินค้าไม่ทราบผู้ขาย บันทึกระบบ · ไม่ใช่แอดมิน = ข้อความไทย');
    var isAdmin = false;

    await path.step('DG', 'login บัญชีทดสอบผ่าน cm-api จริง · ถามสิทธิ์จากเซิร์ฟเวอร์ (GET /biddee/admin/accounts)', () async {
      expect(CmApi.enabled, isTrue, reason: 'ต้องรันด้วย --dart-define=CM_API_BASE');
      await TokenStore.instance.clear();
      final testOnError = FlutterError.onError;
      app.main();
      await $.pump(const Duration(seconds: 3));
      FlutterError.onError = testOnError;
      await loginTestAccount($, timeout: _wait);
      final localAdmin = (await SharedPreferences.getInstance()).getBool('is_admin') ?? false;
      try {
        await const AdminAccountService().list();
        isAdmin = true;
      } catch (e) {
        expect(e, isA<AppError>());
        expect(AppError.from(e).message, contains('ผู้ดูแลระบบ'), reason: 'ไม่ใช่แอดมินต้องได้ข้อความไทยจากเซิร์ฟเวอร์');
      }
      expect(isAdmin, localAdmin, reason: 'สิทธิ์ในเครื่องต้องตรงกับเซิร์ฟเวอร์');
    });

    final pages = <String, (String, Widget Function())>{
      'AM': ('สมาชิก', () => const AdminAccountsPage()),
      'KC': ('คูปอง', () => const AdminCouponsPage()),
      'PC': ('แคมเปญ push', () => const AdminCampaignsPage()),
      'SV': ('ตั้งค่าระบบ', () => const AdminSystemPage()),
      'SU': ('สินค้าไม่ทราบผู้ขาย', () => const AdminUnresolvedSellerPage()),
      // บันทึกระบบ (อ่านอย่างเดียว · GET /biddee/admin/logs/*)
      'LG': ('การทำงานของแอดมิน', () => const AdminAuditLogPage()),
      'LI': ('ผลนำเข้าข้อมูลเดิม', () => const AdminImportRunsPage()),
      'LA': ('บันทึกจากแอป', () => const AdminAppLogsPage()),
      'LAG': ('บันทึกจากแอป (รวมกลุ่ม)', () => const AdminAppLogGroupsPage()),
      'LP': ('ประวัติแจ้งเตือน push', () => const AdminPushLogsPage()),
      'LAPI': ('บันทึกของ API', () => const AdminApiLogsPage()),
    };
    for (final e in pages.entries) {
      final (title, build) = e.value;
      await path.step(e.key, 'เปิดหน้า "$title" → แอดมิน: โหลดเสร็จไม่มีข้อผิดพลาด · ไม่ใช่แอดมิน: ข้อความ "ผู้ดูแลระบบ"', () async {
        app.navigatorKey.currentState!.push(MaterialPageRoute(builder: (_) => build()));
        await $(AppBar).$(title).waitUntilVisible(timeout: _wait);
        final denied = find.textContaining('ผู้ดูแลระบบ');
        final spinner = find.byType(CircularProgressIndicator);
        final end = DateTime.now().add(_wait);
        while ((spinner.evaluate().isNotEmpty || (!isAdmin && denied.evaluate().isEmpty)) && DateTime.now().isBefore(end)) {
          await $.pump(const Duration(milliseconds: 400));
        }
        expect(spinner, findsNothing, reason: 'โหลดไม่เสร็จ');
        if (isAdmin) {
          expect(denied, findsNothing);
          expect(find.text('ลองใหม่'), findsNothing, reason: 'แอดมินต้องโหลดได้ ไม่ขึ้นข้อผิดพลาด');
        } else {
          expect(denied, findsWidgets);
        }
        expect($.tester.takeException(), isNull);
        // ignore: avoid_print
        print('FLOWSHOT a6_${e.key.toLowerCase()}');
        await $.pump(const Duration(seconds: 2));
        app.navigatorKey.currentState!.pop();
        await $.pump(const Duration(seconds: 1));
      });
    }
  });
}
