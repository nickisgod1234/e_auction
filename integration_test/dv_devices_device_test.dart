// DV หน้า "เครื่องที่เข้าสู่ระบบ" บนเครื่องจริง (ทาง cm-api · ขั้น 2)
// ต้องรันด้วย --dart-define=CM_API_BASE=<cm-api> และ --dart-define-from-file=build/pin/demo.env
// (tool/dev_device_tests.sh dv ใส่ให้ · จับภาพด้วย FLOWSHOT dv_list / dv_confirm)
//
// อ่านอย่างเดียว: บัญชีทดสอบอาจ login อยู่ในเครื่องอื่น (ผู้ทดสอบ / test ที่รันซ้อน) จึงไม่กดยืนยัน
// "ออกจากระบบทุกเครื่อง" หรือยกเลิกเครื่องอื่นจริง · เปิดกล่องยืนยันแล้วกด "ยกเลิก" ต้องยังอยู่ในระบบ
// (การยกเลิกจริงตรวจด้วย widget test test/widgets/device_sessions_page_test.dart และ test ของ cm-api)

import 'package:e_auction/core/cm_api.dart';
import 'package:e_auction/core/token_store.dart';
import 'package:e_auction/main.dart' as app;
import 'package:e_auction/views/first_page/setting_page/device_sessions_page.dart';
import 'package:e_auction/views/first_page/setting_page/setting_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:patrol/patrol.dart';

import '../test/flows/flow_harness.dart';
import 'support/test_login.dart';

const _wait = Duration(seconds: 25);

Future<void> _shot(PatrolIntegrationTester $, String name) async {
  // ignore: avoid_print
  print('FLOWSHOT $name');
  await $.pump(const Duration(seconds: 3));
}

void main() {
  patrolTest('ขั้น 2 · DV บนเครื่อง: หน้าเครื่องที่เข้าสู่ระบบ',
      config: const PatrolTesterConfig(settlePolicy: SettlePolicy.trySettle), ($) async {
    final path = FlowPath(2, 'DV', 'บนเครื่อง: ตั้งค่า → เครื่องที่เข้าสู่ระบบ → เห็นเครื่องนี้ → กล่องยืนยันออกทุกเครื่อง (กดยกเลิก)');

    await path.step('LO', 'login บัญชีทดสอบ → หน้าแรก', () async {
      expect(CmApi.enabled, isTrue, reason: 'ต้องรันด้วย --dart-define=CM_API_BASE');
      await TokenStore.instance.clear();
      final testOnError = FlutterError.onError;
      app.main();
      await $.pump(const Duration(seconds: 3));
      FlutterError.onError = testOnError;
      await loginTestAccount($, timeout: _wait);
    });

    await path.step('DV', 'แถบล่าง ตั้งค่า → เมนู "เครื่องที่เข้าสู่ระบบ" → เห็นเครื่องนี้ (ใช้อยู่ตอนนี้)', () async {
      final nav = find.descendant(of: find.byType(BottomNavigationBar), matching: find.text('ตั้งค่า'));
      expect(nav, findsOneWidget, reason: 'แถบล่างต้องมีเมนูตั้งค่า');
      await $.tester.tap(nav);
      await $(SettingPage).waitUntilVisible(timeout: _wait);
      await $(const ValueKey('setting_devices_menu')).scrollTo(maxScrolls: 30).tap();
      await $(DeviceSessionsPage).waitUntilVisible(timeout: _wait);
      await $(const ValueKey('device_current')).waitUntilVisible(timeout: _wait);
      expect($('เครื่องนี้ · ใช้อยู่ตอนนี้').exists, isTrue);
      expect($(const ValueKey('devices_logout_all')).exists, isTrue);
      await _shot($, 'dv_list');
    });

    await path.step('DA', 'กด "ออกจากระบบทุกเครื่อง" → กล่องยืนยันขึ้น → กดยกเลิก → ยังอยู่หน้าเดิม ยังอยู่ในระบบ', () async {
      await $(const ValueKey('devices_logout_all')).tap();
      await $(const ValueKey('devices_logout_all_confirm')).waitUntilVisible(timeout: _wait);
      await _shot($, 'dv_confirm');
      await $('ยกเลิก').tap();
      await $.pump(const Duration(seconds: 1));
      expect($(const ValueKey('devices_logout_all_confirm')).exists, isFalse);
      expect($(DeviceSessionsPage).exists, isTrue);
      expect(await TokenStore.instance.read(), isNotNull, reason: 'กดยกเลิกแล้ว token ต้องยังอยู่');
      // ยังเรียก API ด้วย token เดิมได้: ดึงรายการใหม่ (ลากลง) แล้วยังเห็นเครื่องนี้
      await $.tester.fling(find.byKey(const ValueKey('devices_list')), const Offset(0, 400), 1200);
      await $.pump(const Duration(seconds: 3));
      await $(const ValueKey('device_current')).waitUntilVisible(timeout: _wait);
    }, note: 'ไม่กดยืนยันจริง: บัญชีทดสอบอาจใช้อยู่ในเครื่องอื่น');
  });
}
