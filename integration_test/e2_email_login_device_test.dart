// E2 เข้าสู่ระบบด้วยอีเมล + ลืม PIN ทางอีเมล บนเครื่องจริง (patrol) ทาง cm-api ตัว dev
// ต้องรันด้วย --dart-define=CM_API_BASE=<cm-api ตัว dev> และ --dart-define-from-file=build/pin/demo.env
// (tool/dev_device_tests.sh e2 ใส่ให้)
//
// - อีเมลที่ไม่มีบัญชี + PIN → เซิร์ฟเวอร์ตอบข้อความเดียวกับ PIN ผิด (ไม่บอกว่ามีบัญชีหรือไม่) หน้าจอยังอยู่หน้า login
// - ลืม PIN ทางอีเมลด้วยอีเมลที่ไม่มีบัญชี → ข้อความกลาง "ถ้าอีเมล ... ยืนยันกับบัญชีไว้" (ไม่ส่งอีเมลจริงเพราะไม่มีบัญชี)
// - ถ้ามี DEMO_EMAIL + DEMO_EMAIL_PIN (บัญชีทดสอบที่ยืนยันอีเมลแล้ว ใส่ใน build/pin/demo.env ไม่เข้า git) → login สำเร็จเข้าหน้าแรก
//   ไม่มี = ข้ามขั้นนั้นพร้อมบอกเหตุผล
// อีเมลในไฟล์นี้เป็นโดเมนตัวอย่าง (example.com) ไม่ใช่บัญชีจริง

import 'package:e_auction/core/cm_api.dart';
import 'package:e_auction/core/token_store.dart';
import 'package:e_auction/main.dart' as app;
import 'package:e_auction/views/first_page/home_screen.dart';
import 'package:e_auction/views/first_page/request_otp_page/email_pin_reset_page.dart';
import 'package:e_auction/views/first_page/request_otp_page/pin_login_page.dart';
import 'package:e_auction/views/first_page/request_otp_page/pin_widgets.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:patrol/patrol.dart';

import '../test/flows/flow_harness.dart';
import 'support/test_login.dart';

const _wait = Duration(seconds: 25);
// อีเมลใหม่ทุกรอบ: เซิร์ฟเวอร์นับ PIN ผิดต่ออีเมลและล็อกเมื่อครบ 5 ครั้ง (ตอบ "กรอก PIN ผิดหลายครั้ง" แทน "ไม่ถูกต้อง")
// ถ้าใช้อีเมลเดิมทุกรอบ รันซ้ำหลายรอบในวันเดียวจะล้มเพราะล็อก ไม่ใช่เพราะแอปผิด
final _nobody = 'biddee-dt-${DateTime.now().millisecondsSinceEpoch}@example.com';
const _demoEmail = String.fromEnvironment('DEMO_EMAIL');
const _demoEmailPin = String.fromEnvironment('DEMO_EMAIL_PIN');

Future<void> _waitFor(PatrolIntegrationTester $, Finder f) async {
  final end = DateTime.now().add(_wait);
  while (f.evaluate().isEmpty && DateTime.now().isBefore(end)) {
    await $.pump(const Duration(milliseconds: 400));
  }
  expect(f, findsWidgets);
}

Future<void> _useEmailTab(PatrolIntegrationTester $) async {
  await waitLoginScreen($, timeout: _wait);
  await _waitFor($, find.byKey(const ValueKey('login-method-email')));
  await $.tester.tap(find.byKey(const ValueKey('login-method-email')));
  await $.pump(const Duration(milliseconds: 500));
  expect(find.byType(EmailTextField), findsOneWidget);
}

void main() {
  patrolTest('ขั้น 2 · DE2 บนเครื่อง: เข้าสู่ระบบด้วยอีเมล + ลืม PIN ทางอีเมล',
      config: const PatrolTesterConfig(settlePolicy: SettlePolicy.trySettle), ($) async {
    final path = FlowPath(2, 'DE2', 'บนเครื่อง: แท็บอีเมล · อีเมลไม่มีบัญชีได้ข้อความกลาง · ลืม PIN ทางอีเมล · (มีบัญชีอีเมลทดสอบ) เข้าหน้าแรก');

    await path.step('EL', 'แท็บอีเมล: อีเมลที่ไม่มีบัญชี + PIN → ข้อความ "ไม่ถูกต้อง" จากเซิร์ฟเวอร์ ยังอยู่หน้า login', () async {
      expect(CmApi.enabled, isTrue, reason: 'ต้องรันด้วย --dart-define=CM_API_BASE');
      await TokenStore.instance.clear();
      final testOnError = FlutterError.onError;
      app.main();
      await $.pump(const Duration(seconds: 3));
      FlutterError.onError = testOnError;
      await _useEmailTab($);
      await $(EmailTextField).$(TextField).enterText(_nobody);
      await $(PinTextField).$(TextField).enterText('480135');
      FocusManager.instance.primaryFocus?.unfocus();
      await $.pump(const Duration(milliseconds: 500));
      await $(LoginButton).tap();
      await _waitFor($, find.textContaining('ไม่ถูกต้อง'));
      expect(find.byType(PinLoginPage), findsOneWidget);
      expect(find.byType(HomeScreen), findsNothing);
      // ignore: avoid_print
      print('FLOWSHOT e2_email_wrong');
      await $.pump(const Duration(seconds: 2));
    });

    await path.step('EF', 'ลืม PIN (แท็บอีเมล) → หน้าลืม PIN ทางอีเมล อีเมลกรอกให้แล้ว → ส่งรหัส → ข้อความกลาง ไม่บอกว่ามีบัญชีหรือไม่', () async {
      await $('ลืม PIN').tap();
      await $(EmailPinResetPage).waitUntilVisible(timeout: _wait);
      expect(find.text(_nobody), findsOneWidget, reason: 'อีเมลจากหน้า login กรอกให้แล้ว');
      await $('ส่งรหัสทางอีเมล').tap();
      await _waitFor($, find.textContaining('ยืนยันกับบัญชีไว้'));
      // ignore: avoid_print
      print('FLOWSHOT e2_email_reset_sent');
      await $.pump(const Duration(seconds: 2));
      app.navigatorKey.currentState!.pop();
      await $.pump(const Duration(seconds: 1));
    });

    await path.step('EM', 'บัญชีทดสอบที่ยืนยันอีเมลแล้ว (DEMO_EMAIL + DEMO_EMAIL_PIN) → เข้าหน้าแรก', () async {
      if (_demoEmail.isEmpty || _demoEmailPin.length != 6) {
        // ignore: avoid_print
        print('ข้าม EM: ไม่มี DEMO_EMAIL / DEMO_EMAIL_PIN ใน build/pin/demo.env');
        return;
      }
      await waitLoginScreen($, timeout: _wait);
      if (find.byType(EmailTextField).evaluate().isEmpty) {
        await $.tester.tap(find.byKey(const ValueKey('login-method-email')));
        await $.pump(const Duration(milliseconds: 500));
      }
      await $(EmailTextField).$(TextField).enterText(_demoEmail);
      await $(PinTextField).$(TextField).enterText(_demoEmailPin);
      FocusManager.instance.primaryFocus?.unfocus();
      await $.pump(const Duration(milliseconds: 500));
      await $(LoginButton).tap();
      final end = DateTime.now().add(_wait);
      while (!$(HomeScreen).exists && DateTime.now().isBefore(end)) {
        if ($('ไม่ใช้').exists) await $('ไม่ใช้').tap();
        if ($('นโยบายความเป็นส่วนตัว (PDPA)').exists && $('ยอมรับ').exists) await $('ยอมรับ').tap();
        await $.pump(const Duration(milliseconds: 500));
      }
      expect($(HomeScreen).exists, isTrue, reason: 'login ด้วยอีเมลแล้วไม่เข้าหน้าแรก');
    }, note: 'ไม่มีบัญชีอีเมลทดสอบ = ข้าม (ใส่ DEMO_EMAIL / DEMO_EMAIL_PIN ใน build/pin/demo.env เอง)');
  });
}
