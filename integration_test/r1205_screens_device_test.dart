// R1205 จับภาพหน้าจองานรอบ 5 ธ.ค. 2026 บนเครื่องจริง (patrol) ทาง cm-api ตัว dev · อ่านอย่างเดียว (ไม่กดบันทึก/แจก/ส่ง)
// ต้องรันด้วย --dart-define=CM_API_BASE=<cm-api ตัว dev> และ --dart-define-from-file=build/pin/demo.env
// (tool/dev_device_tests.sh r1205 ใส่ให้ · ภาพ FLOWSHOT อยู่ build/verify/prd_report_r1205/shots)
//
// หน้า login แท็บเบอร์ (ล้างเบอร์ที่จำไว้ก่อน ภาพจะไม่มีเบอร์ทดสอบ) / แท็บอีเมล · อีเมลของฉัน · รายการแจ้งเตือน
// สวิตช์รับข่าวสาร · เมนูแอดมิน สมาชิก คูปอง แจกคูปอง แคมเปญ ตั้งค่าระบบ ผู้ชนะ
// บัญชีทดสอบที่ไม่ใช่แอดมิน หน้าแอดมินจะแสดงข้อความ "ผู้ดูแลระบบ" ตามที่เซิร์ฟเวอร์ปฏิเสธ

import 'package:e_auction/core/cm_api.dart';
import 'package:e_auction/core/token_store.dart';
import 'package:e_auction/main.dart' as app;
import 'package:e_auction/services/admin/admin_coupon_service.dart';
import 'package:e_auction/services/auth_service/cm_auth_service.dart';
import 'package:e_auction/views/first_page/admin_dashboard/admin_accounts_page.dart';
import 'package:e_auction/views/first_page/admin_dashboard/admin_campaigns_page.dart';
import 'package:e_auction/views/first_page/admin_dashboard/admin_coupon_issue_page.dart';
import 'package:e_auction/views/first_page/admin_dashboard/admin_coupons_page.dart';
import 'package:e_auction/views/first_page/admin_dashboard/admin_dashboard.dart';
import 'package:e_auction/views/first_page/admin_dashboard/admin_system_page.dart';
import 'package:e_auction/views/first_page/admin_dashboard/winner_management_page.dart';
import 'package:e_auction/views/first_page/notification_page/notification_inbox_page.dart';
import 'package:e_auction/views/first_page/setting_page/email_settings_page.dart';
import 'package:e_auction/views/first_page/setting_page/setting_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:patrol/patrol.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../test/flows/flow_harness.dart';
import 'support/test_login.dart';

const _wait = Duration(seconds: 25);

void main() {
  patrolTest('รอบ 5 ธ.ค. · R1205 บนเครื่อง: จับภาพหน้าจอใหม่ (login อีเมล อีเมลของฉัน แจ้งเตือน รับข่าวสาร เมนูแอดมิน)',
      config: const PatrolTesterConfig(settlePolicy: SettlePolicy.trySettle), ($) async {
    final path = FlowPath(9, 'R1205', 'บนเครื่อง: จับภาพหน้าจองานรอบ 5 ธ.ค.');

    Future<void> shot(String name) async {
      await $.pump(const Duration(seconds: 1));
      // ignore: avoid_print
      print('FLOWSHOT r_$name');
      await $.pump(const Duration(seconds: 3));
    }

    /// รอวงโหลดหาย (หน้าที่อ่านจากเซิร์ฟเวอร์)
    Future<void> settle() async {
      await $.pump(const Duration(seconds: 2));
      final end = DateTime.now().add(_wait);
      bool busy() =>
          find.byType(CircularProgressIndicator).evaluate().isNotEmpty ||
          find.byType(RefreshProgressIndicator).evaluate().isNotEmpty ||
          find.byType(LinearProgressIndicator).evaluate().isNotEmpty;
      while (busy() && DateTime.now().isBefore(end)) {
        await $.pump(const Duration(milliseconds: 400));
      }
      await $.pump(const Duration(seconds: 1));
    }

    Future<void> page(String name, Widget Function() build) async {
      app.navigatorKey.currentState!.push(MaterialPageRoute(builder: (_) => build()));
      await settle();
      await shot(name);
      app.navigatorKey.currentState!.pop();
      await $.pump(const Duration(seconds: 1));
    }

    await path.step('LP', 'หน้า login แท็บเบอร์ (ไม่มีเบอร์ที่จำไว้) และแท็บอีเมล', () async {
      expect(CmApi.enabled, isTrue, reason: 'ต้องรันด้วย --dart-define=CM_API_BASE');
      await TokenStore.instance.clear();
      await (await SharedPreferences.getInstance()).remove(CmAuthService.lastPhoneKey);
      final testOnError = FlutterError.onError;
      app.main();
      await $.pump(const Duration(seconds: 3));
      FlutterError.onError = testOnError;
      await waitLoginScreen($, timeout: _wait);
      await shot('login_phone');
      await $.tester.tap(find.byKey(const ValueKey('login-method-email')));
      await shot('login_email');
      await $.tester.tap(find.byKey(const ValueKey('login-method-phone')));
      await $.pump(const Duration(seconds: 1));
    });

    await path.step('LG', 'login บัญชีทดสอบ', () async {
      await loginTestAccount($, timeout: _wait);
    });

    await path.step('EM', 'หน้าอีเมลของฉัน · รายการแจ้งเตือน · สวิตช์รับข่าวสาร', () async {
      await page('email_settings', () => const EmailSettingsPage());
      await page('inbox', () => const NotificationInboxPage());
      app.navigatorKey.currentState!.push(MaterialPageRoute(builder: (_) => const SettingPage()));
      await settle();
      await $(const ValueKey('setting_marketing')).scrollTo(maxScrolls: 30);
      await shot('marketing');
      app.navigatorKey.currentState!.pop();
      await $.pump(const Duration(seconds: 1));
    });

    await path.step('AD', 'เมนูแอดมิน: แดชบอร์ด สมาชิก คูปอง แจกคูปอง แคมเปญ ตั้งค่าระบบ ผู้ชนะ', () async {
      await page('admin_dashboard', () => const AdminDashboard());
      await page('admin_accounts', () => const AdminAccountsPage());
      await page('admin_coupons', () => const AdminCouponsPage());
      await page(
          'admin_coupon_issue',
          () => AdminCouponIssuePage(
              coupon: AdminCoupon(const {'id': 0, 'name': 'คูปองตัวอย่าง (ภาพหน้าจอ)', 'type': 'special', 'discount_type': 'percent', 'discount_value': 10, 'status': 'active'})));
      await page('admin_campaigns', () => const AdminCampaignsPage());
      await page('admin_system', () => const AdminSystemPage());
      await page('admin_winners', () => const WinnerManagementPage());
      expect($.tester.takeException(), isNull);
    });
  });
}
