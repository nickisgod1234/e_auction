// SC1 ตั้งค่าอีเมล SMS Push ERP บนเครื่องจริง (patrol) ทาง cm-api ตัว dev · อ่านอย่างเดียว (ไม่บันทึก ไม่กดทดสอบ ไม่อัปโหลด)
// ต้องรันด้วย --dart-define=CM_API_BASE=<cm-api ตัว dev> และ --dart-define-from-file=build/pin/demo.env
// (tool/dev_device_tests.sh sc1 ใส่ให้)
//
// - บัญชีทดสอบไม่ใช่ superadmin → แดชบอร์ดแอดมินไม่มีเมนูนี้ · เปิดหน้าตรงๆ เซิร์ฟเวอร์ปฏิเสธ (403) แสดงข้อความไทย ไม่พัง
// - ถ้ารันด้วยบัญชี superadmin → เห็นเมนู · หน้าโหลดครบ 5 กลุ่ม ไม่มีข้อผิดพลาด
// - หน้าแก้ค่าอีเมล (ข้อมูลตัวอย่างในเครื่อง ไม่ยิงเซิร์ฟเวอร์): เลือกค่าย Gmail → เติม host พอร์ต การเข้ารหัส (ไม่บันทึก)

import 'package:e_auction/core/cm_api.dart';
import 'package:e_auction/core/token_store.dart';
import 'package:e_auction/main.dart' as app;
import 'package:e_auction/views/first_page/admin_dashboard/admin_dashboard.dart';
import 'package:e_auction/services/admin/admin_system_config_service.dart';
import 'package:e_auction/views/first_page/admin_dashboard/admin_system_config_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:patrol/patrol.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../test/flows/flow_harness.dart';
import 'support/test_login.dart';

const _wait = Duration(seconds: 25);

void main() {
  patrolTest('ขั้น 6 · D6SC บนเครื่อง: ตั้งค่าอีเมล SMS Push ERP เห็นเฉพาะ superadmin (สิทธิ์ตามเซิร์ฟเวอร์)',
      config: const PatrolTesterConfig(settlePolicy: SettlePolicy.trySettle), ($) async {
    final path = FlowPath(6, 'D6SC', 'บนเครื่อง: ตั้งค่าอีเมล SMS Push ERP · ไม่ใช่ superadmin = ไม่เห็นเมนู + ข้อความไทย');
    var superAdmin = false;
    var admin = false;

    await path.step('CG', 'login บัญชีทดสอบผ่าน cm-api จริง · อ่านสิทธิ์ที่ได้จากเซิร์ฟเวอร์ (is_superadmin)', () async {
      expect(CmApi.enabled, isTrue, reason: 'ต้องรันด้วย --dart-define=CM_API_BASE');
      await TokenStore.instance.clear();
      final testOnError = FlutterError.onError;
      app.main();
      await $.pump(const Duration(seconds: 3));
      FlutterError.onError = testOnError;
      await loginTestAccount($, timeout: _wait);
      final prefs = await SharedPreferences.getInstance();
      admin = prefs.getBool('is_admin') ?? false;
      superAdmin = prefs.getBool('is_superadmin') ?? false;
      // ignore: avoid_print
      print('SC1 admin=$admin superadmin=$superAdmin');
    });

    await path.step('CN', 'แดชบอร์ดแอดมิน: เมนู "${AdminSystemConfigPage.title}" มีเฉพาะ superadmin', () async {
      app.navigatorKey.currentState!.push(MaterialPageRoute(builder: (_) => const AdminDashboard()));
      await $(AppBar).$('แดชบอร์ดแอดมิน').waitUntilVisible(timeout: _wait);
      final spinner = find.byType(CircularProgressIndicator);
      final end = DateTime.now().add(_wait);
      while (spinner.evaluate().isNotEmpty && DateTime.now().isBefore(end)) {
        await $.pump(const Duration(milliseconds: 400));
      }
      await $('ตั้งธีมเริ่มต้นของแอป').scrollTo();
      expect(find.text(AdminSystemConfigPage.title), superAdmin ? findsOneWidget : findsNothing);
      expect($.tester.takeException(), isNull);
      // ignore: avoid_print
      print('FLOWSHOT sc1_menu');
      await $.pump(const Duration(seconds: 2));
      app.navigatorKey.currentState!.pop();
      await $.pump(const Duration(seconds: 1));
    });

    await path.step('CE', 'เปิดหน้าตรงๆ → superadmin: โหลดครบไม่มีข้อผิดพลาด · ไม่ใช่: ข้อความไทยจากเซิร์ฟเวอร์ (ไม่บันทึกอะไร)', () async {
      app.navigatorKey.currentState!.push(MaterialPageRoute(builder: (_) => const AdminSystemConfigPage()));
      await $(AppBar).$(AdminSystemConfigPage.title).waitUntilVisible(timeout: _wait);
      // แอดมินปกติ: SUPERADMIN_REQUIRED · ไม่ใช่แอดมิน: FORBIDDEN (ข้อความ "ผู้ดูแลระบบ")
      final denied = find.byWidgetPredicate(
          (w) => w is Text && ((w.data ?? '').contains('superadmin') || (w.data ?? '').contains('ผู้ดูแลระบบ')) && w.data != AdminSystemConfigPage.title);
      final spinner = find.byType(CircularProgressIndicator);
      final end = DateTime.now().add(_wait);
      while ((spinner.evaluate().isNotEmpty || (!superAdmin && find.text('ลองใหม่').evaluate().isEmpty)) &&
          DateTime.now().isBefore(end)) {
        await $.pump(const Duration(milliseconds: 400));
      }
      expect(spinner, findsNothing, reason: 'โหลดไม่เสร็จ');
      if (superAdmin) {
        expect(find.text('ลองใหม่'), findsNothing, reason: 'superadmin ต้องโหลดได้');
        expect(find.byKey(const ValueKey('config-group-mail')), findsOneWidget);
      } else {
        expect(find.text('ลองใหม่'), findsOneWidget);
        expect(denied, findsWidgets, reason: 'ต้องแสดงข้อความไทยว่าไม่มีสิทธิ์');
        expect(find.byKey(const ValueKey('config-group-mail')), findsNothing);
      }
      expect($.tester.takeException(), isNull);
      // ignore: avoid_print
      print('FLOWSHOT sc1_page');
      await $.pump(const Duration(seconds: 2));
      app.navigatorKey.currentState!.pop();
      await $.pump(const Duration(seconds: 1));
    });

    await path.step('CP', 'หน้าแก้ค่าอีเมล (ข้อมูลตัวอย่างในเครื่อง): เลือกค่าย Gmail → เติม host พอร์ต การเข้ารหัส + คำแนะนำ · ไม่บันทึก', () async {
      Map<String, Object?> field(String key, String type, Object? value, [List<String>? options]) => {
            'key': key, 'label': key, 'type': type, 'secret': false, 'env': null, 'source': 'default', 'locked': false,
            'is_set': value != null, 'value': value,
            if (options != null) 'options': [for (final o in options) {'value': o, 'label': o}],
          };
      final g = ConfigGroup({
        'group': 'mail', 'label': 'อีเมล (SMTP)', 'testable': true, 'preset': null,
        'presets': [
          {'key': 'gmail', 'label': 'Gmail / Google Workspace', 'host': 'smtp.gmail.com', 'port': 587, 'encryption': 'tls', 'help': 'ใช้ App Password 16 ตัว'},
          {'key': 'custom', 'label': 'เมลโฮสติ้งของบริษัท / ค่ายอื่น', 'host': null, 'port': null, 'encryption': null, 'help': 'กรอกเอง'},
        ],
        'fields': [field('host', 'text', '127.0.0.1'), field('port', 'int', 2525), field('encryption', 'select', null, ['tls', 'ssl'])],
      });
      app.navigatorKey.currentState!.push(MaterialPageRoute(builder: (_) => AdminSystemConfigEditPage(group: g)));
      // รอปุ่มเลือกค่าย (ไม่รอ AppBar: บน iOS ระหว่างเลื่อนหน้าเข้า AppBar ยังไม่นับว่ามองเห็น)
      await $(const ValueKey('config-input-preset')).waitUntilVisible(timeout: _wait);
      await $(const ValueKey('config-input-preset')).tap();
      await $('Gmail / Google Workspace').last.tap();
      await $.pump(const Duration(seconds: 1));
      String text(String key) => $.tester
          .widget<TextField>(find.descendant(of: find.byKey(ValueKey('config-input-$key')), matching: find.byType(TextField)))
          .controller!
          .text;
      expect((text('host'), text('port')), ('smtp.gmail.com', '587'));
      expect(find.text('ใช้ App Password 16 ตัว'), findsOneWidget);
      expect($.tester.takeException(), isNull);
      // ignore: avoid_print
      print('FLOWSHOT sc1_mail_preset');
      await $.pump(const Duration(seconds: 2));
      app.navigatorKey.currentState!.pop();
      await $.pump(const Duration(seconds: 1));
    });
  });
}
