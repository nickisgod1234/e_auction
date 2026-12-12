// N9 กล่องแจ้งเตือนบนเครื่องจริง (patrol) ทาง cm-api ตัว dev · อ่านอย่างเดียว (ไม่กดอ่านแล้ว ไม่แก้ข้อมูล)
// ต้องรันด้วย --dart-define=CM_API_BASE=<cm-api ตัว dev> และ --dart-define-from-file=build/pin/demo.env
// (tool/dev_device_tests.sh n9 ใส่ให้)
//
// - login บัญชีทดสอบ → กระดิ่งบนหน้าแรก (ตัวเลขยังไม่อ่านตรงกับ GET /biddee/notifications/unread)
// - แตะกระดิ่ง → หน้าการแจ้งเตือน: มีรายการ หรือ "ยังไม่มีการแจ้งเตือน" · ดึงลงรีเฟรชได้ ไม่พัง

import 'package:e_auction/core/cm_api.dart';
import 'package:e_auction/core/token_store.dart';
import 'package:e_auction/main.dart' as app;
import 'package:e_auction/services/notification_inbox_service.dart';
import 'package:e_auction/views/first_page/notification_page/notification_inbox_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:patrol/patrol.dart';

import '../test/flows/flow_harness.dart';
import 'support/test_login.dart';

const _wait = Duration(seconds: 25);

void main() {
  patrolTest('ขั้น 9 · DN9 บนเครื่อง: กระดิ่ง + กล่องแจ้งเตือนอ่านจาก cm-api',
      config: const PatrolTesterConfig(settlePolicy: SettlePolicy.trySettle), ($) async {
    final path = FlowPath(9, 'DN9', 'บนเครื่อง: กระดิ่งตัวเลขยังไม่อ่าน → หน้าการแจ้งเตือน (รายการ/ว่าง) ดึงลงรีเฟรช');
    var unread = 0;

    await path.step('IB', 'login บัญชีทดสอบ → หน้าแรกมีกระดิ่ง · ตัวเลขยังไม่อ่านตรงกับเซิร์ฟเวอร์', () async {
      expect(CmApi.enabled, isTrue, reason: 'ต้องรันด้วย --dart-define=CM_API_BASE');
      await TokenStore.instance.clear();
      final testOnError = FlutterError.onError;
      app.main();
      await $.pump(const Duration(seconds: 3));
      FlutterError.onError = testOnError;
      await loginTestAccount($, timeout: _wait);
      await $(const ValueKey('notification-bell')).waitUntilVisible(timeout: _wait);
      await const NotificationInboxService().refreshUnread();
      unread = NotificationInboxService.unread.value;
      await $.pump(const Duration(seconds: 1));
      final badge = find.byKey(const ValueKey('notification-badge'));
      if (unread > 0) {
        expect(badge, findsOneWidget, reason: 'มี $unread รายการยังไม่อ่าน ต้องมีตัวเลขบนกระดิ่ง');
      } else {
        expect(badge, findsNothing);
      }
    });

    await path.step('IL', 'แตะกระดิ่ง → หน้าการแจ้งเตือน มีรายการ หรือข้อความ "ยังไม่มีการแจ้งเตือน" · ดึงลงรีเฟรชไม่พัง', () async {
      await $.tester.tap(find.byKey(const ValueKey('notification-bell')));
      await $(NotificationInboxPage).waitUntilVisible(timeout: _wait);
      final loaded = find.byWidgetPredicate((w) =>
          (w is ListTile && '${w.key}'.contains('inbox-')) || (w is Text && w.data == 'ยังไม่มีการแจ้งเตือน'));
      final end = DateTime.now().add(_wait);
      while (loaded.evaluate().isEmpty && DateTime.now().isBefore(end)) {
        await $.pump(const Duration(milliseconds: 400));
      }
      expect(loaded, findsWidgets, reason: 'โหลดไม่เสร็จหรือขึ้นข้อผิดพลาด');
      // ignore: avoid_print
      print('FLOWSHOT n9_inbox');
      await $.pump(const Duration(seconds: 2));
      await $.tester.fling(find.byType(Scrollable).first, const Offset(0, 400), 1000);
      // รอเซิร์ฟเวอร์ตอบรอบรีเฟรช (ตัว dev บางครั้งเกิน 3 วินาที)
      final again = DateTime.now().add(_wait);
      await $.pump(const Duration(seconds: 1));
      while ((loaded.evaluate().isEmpty || find.byType(RefreshProgressIndicator).evaluate().isNotEmpty) && DateTime.now().isBefore(again)) {
        await $.pump(const Duration(milliseconds: 400));
      }
      expect(loaded, findsWidgets, reason: 'หลังดึงลงรีเฟรช รายการ/ข้อความว่างต้องกลับมา');
      expect($.tester.takeException(), isNull);
      app.navigatorKey.currentState!.pop();
      await $.pump(const Duration(seconds: 1));
    }, note: 'อ่านอย่างเดียว: ไม่กดรายการ/อ่านทั้งหมด เพื่อไม่เปลี่ยนสถานะแจ้งเตือนของบัญชีทดสอบ');
  });
}
