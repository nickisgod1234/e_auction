// N19 ปุ่ม "เปิด" บนแถบ "การแจ้งเตือนปิดอยู่" เปิดหน้าตั้งค่าแจ้งเตือนของระบบได้จริง (ข้อ 19 ของ gap-audit 5 ธ.ค. 2026)
// ทดสอบช่อง e_auction/push (openNotificationSettings) หลังเปลี่ยน MainActivity เป็น FlutterFragmentActivity บน Android
// และ openNotificationSettingsURLString บน iOS
// ต้องรันด้วย --dart-define=CM_API_BASE=<cm-api ตัว dev> และ --dart-define-from-file=build/pin/demo.env
// (tool/dev_device_tests.sh n19 ใส่ให้ · จับภาพหน้าตั้งค่าของระบบด้วย FLOWSHOT n19_settings)
//
// - แถบนี้ขึ้นเมื่อสิทธิ์แจ้งเตือนถูกปิด · patrol ติดตั้งแอปพร้อมให้สิทธิ์ จึงตั้งสถานะ "ปิด" ในแอปให้แถบขึ้น แล้วกดปุ่มจริงบนจอ
// - กดแล้วแอปต้องถูกพักไว้เบื้องหลัง (หน้าตั้งค่าของระบบขึ้นมาแทน) แล้วเปิดแอปกลับมาได้

import 'package:e_auction/core/cm_api.dart';
import 'package:e_auction/core/token_store.dart';
import 'package:e_auction/main.dart' as app;
import 'package:e_auction/services/notification_permission.dart';
import 'package:e_auction/views/first_page/widget_home_cm/notification_prompt.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:patrol/patrol.dart';

import '../test/flows/flow_harness.dart';
import 'support/test_login.dart';

const _wait = Duration(seconds: 25);

void main() {
  patrolTest('ขั้น 9 · DN19 บนเครื่อง: ปุ่มเปิดหน้าตั้งค่าแจ้งเตือนของระบบ',
      config: const PatrolTesterConfig(settlePolicy: SettlePolicy.trySettle), ($) async {
    final path = FlowPath(9, 'DN19', 'บนเครื่อง: แถบแจ้งเตือนปิดอยู่ → กด "เปิด" → หน้าตั้งค่าแจ้งเตือนของระบบ → กลับเข้าแอป');

    await path.step('NB', 'login บัญชีทดสอบ → แถบ "การแจ้งเตือนปิดอยู่" ขึ้นเมื่อสิทธิ์ถูกปิด', () async {
      expect(CmApi.enabled, isTrue, reason: 'ต้องรันด้วย --dart-define=CM_API_BASE');
      await TokenStore.instance.clear();
      final testOnError = FlutterError.onError;
      app.main();
      await $.pump(const Duration(seconds: 3));
      FlutterError.onError = testOnError;
      await loginTestAccount($, timeout: _wait);
      app.navigatorKey.currentState!.push(MaterialPageRoute(
          builder: (_) => Scaffold(appBar: AppBar(title: const Text('ทดสอบแถบแจ้งเตือน')), body: const Column(children: [NotificationOffBanner()]))));
      await $.pump(const Duration(seconds: 2));
      // หน้าแรกหลัง login อ่านสิทธิ์จริงซ้ำ (status()) ทับค่าที่ตั้ง จึงตั้งซ้ำจนแถบขึ้นและคงอยู่
      final banner = find.text('การแจ้งเตือนปิดอยู่ อาจพลาดเตือนใกล้ปิดประมูล');
      final end = DateTime.now().add(_wait);
      var stable = 0;
      while (stable < 5 && DateTime.now().isBefore(end)) {
        if ($('ไม่ใช้').exists) await $('ไม่ใช้').tap();
        if ($('ไว้ทีหลัง').exists) await $('ไว้ทีหลัง').tap();
        NotificationPermission.instance.latest.value = NotifyStatus.denied;
        await $.pump(const Duration(milliseconds: 500));
        stable = banner.hitTestable().evaluate().isNotEmpty ? stable + 1 : 0;
      }
      expect(banner.hitTestable(), findsOneWidget, reason: 'แถบแจ้งเตือนปิดอยู่ไม่ขึ้น');
    }, note: 'patrol ให้สิทธิ์แจ้งเตือนตอนติดตั้ง จึงตั้งสถานะปิดในแอปเพื่อให้แถบขึ้น ปุ่มที่กดเป็นปุ่มจริงที่เรียกช่อง e_auction/push');

    await path.step('NS', 'กด "เปิด" → หน้าตั้งค่าแจ้งเตือนของระบบขึ้น (แอปถูกพักไว้เบื้องหลัง)', () async {
      await $.tester.tap(find.widgetWithText(TextButton, 'เปิด').hitTestable());
      final end = DateTime.now().add(const Duration(seconds: 10));
      while (WidgetsBinding.instance.lifecycleState == AppLifecycleState.resumed && DateTime.now().isBefore(end)) {
        await Future<void>.delayed(const Duration(milliseconds: 300));
      }
      expect(WidgetsBinding.instance.lifecycleState, isNot(AppLifecycleState.resumed),
          reason: 'กดแล้วไม่มีหน้าตั้งค่าของระบบขึ้นมา (แอปยังอยู่หน้าเดิม)');
      await Future<void>.delayed(const Duration(seconds: 2));
      // ignore: avoid_print
      print('FLOWSHOT n19_settings');
      await Future<void>.delayed(const Duration(seconds: 4));
    });

    await path.step('NR', 'เปิดแอปกลับมาได้ ไม่พัง', () async {
      // Android: หน้าตั้งค่าเปิดซ้อนในงานของแอป กดย้อนกลับก็กลับเข้าแอป (openApp ของ patrol ไม่ดึงแอปกลับมาในกรณีนี้)
      if (defaultTargetPlatform == TargetPlatform.android) {
        await $.native.pressBack();
      } else {
        await $.native.openApp();
      }
      final end = DateTime.now().add(_wait);
      while (WidgetsBinding.instance.lifecycleState != AppLifecycleState.resumed && DateTime.now().isBefore(end)) {
        await Future<void>.delayed(const Duration(milliseconds: 300));
      }
      await $.pump(const Duration(seconds: 2));
      expect(WidgetsBinding.instance.lifecycleState, AppLifecycleState.resumed);
      expect($.tester.takeException(), isNull);
    });
  });
}
