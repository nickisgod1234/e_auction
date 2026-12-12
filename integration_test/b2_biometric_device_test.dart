// BIO ล็อกแอปด้วย Face ID / ลายนิ้วมือ บนเครื่องจำลอง (ทาง cm-api · ขั้น 2 กล่อง BIO)
// ต้องรันผ่าน tool/bio_device_test.sh (หรือ tool/dev_device_tests.sh b2) ซึ่งใช้ DEVICE_HOOK=tool/bio_hook.sh:
//   - ก่อนรัน: ลงทะเบียน Face ID ใน iOS sim และตั้ง PIN ล็อกจอ + ลายนิ้วมือใน Android emulator (ชั่วคราว)
//   - ระหว่างรัน: test พิมพ์ "BIOSCAN match" ลง log → hook บนเครื่อง Mac จำลองการสแกนผ่าน
//     (iOS: notifyutil -p com.apple.BiometricKit_Sim.pearl.match · Android: adb emu finger touch 1)
//   - จบ (แม้ล้ม): ถอด PIN ล็อกจอของ Android และยกเลิก Face ID ของ sim คืน
// ต้องมี --dart-define=CM_API_BASE=<cm-api> และ --dart-define-from-file=build/pin/demo.env
//
// ขั้นตอน: login → ตั้งค่า → เปิดสวิตช์ "เข้าแอปด้วย ..." (สแกนผ่าน) → เปิดหน้าเข้าแอปใหม่แบบเปิดแอป
// (มี token + เปิดล็อกไว้ → ต้องสแกน) → สแกนผ่าน → หน้าแรก → ปิดสวิตช์คืน

import 'package:e_auction/core/biometric_lock.dart';
import 'package:e_auction/core/cm_api.dart';
import 'package:e_auction/core/token_store.dart';
import 'package:e_auction/main.dart' as app;
import 'package:e_auction/views/first_page/home_screen.dart';
import 'package:e_auction/views/first_page/request_otp_page/pin_login_page.dart';
import 'package:e_auction/views/first_page/setting_page/setting_page.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:patrol/patrol.dart';

import '../test/flows/flow_harness.dart';
import 'support/test_login.dart';

const _wait = Duration(seconds: 25);

/// ขอให้ hook บน Mac จำลองสแกนผ่าน แล้วรอจน [done] เป็นจริง (ยิงซ้ำได้ เผื่อหน้าสแกนยังไม่ขึ้นตอนยิงครั้งแรก)
Future<bool> _scanUntil(PatrolIntegrationTester $, Future<bool> Function() done, {int tries = 5}) async {
  for (var i = 0; i < tries; i++) {
    // iOS: ครั้งแรกระบบถาม "อนุญาตให้ BidDee ใช้ Face ID ไหม" ต้องกด OK ก่อนหน้าสแกนจึงขึ้น
    if (defaultTargetPlatform == TargetPlatform.iOS &&
        await $.native.isPermissionDialogVisible(timeout: const Duration(seconds: 2))) {
      await $.native.grantPermissionWhenInUse();
      await Future<void>.delayed(const Duration(seconds: 1));
    }
    await Future<void>.delayed(const Duration(milliseconds: 1500));
    // ignore: avoid_print
    print('BIOSCAN match');
    final end = DateTime.now().add(const Duration(seconds: 4));
    while (DateTime.now().isBefore(end)) {
      await $.pump(const Duration(milliseconds: 400));
      if (await done()) return true;
    }
  }
  return done();
}

Finder _bioSwitch() => find.descendant(of: find.byKey(const ValueKey('setting_biometric')), matching: find.byType(Switch));

void main() {
  patrolTest('ขั้น 2 · BIO บนเครื่อง: เปิดล็อกด้วย Face ID / ลายนิ้วมือ แล้วปลดล็อกตอนเปิดแอป',
      config: const PatrolTesterConfig(settlePolicy: SettlePolicy.trySettle), ($) async {
    final path = FlowPath(2, 'BIOD', 'บนเครื่อง: ตั้งค่า → เปิดล็อกไบโอเมตริก (สแกนผ่าน) → เปิดแอปใหม่ → สแกนผ่าน → หน้าแรก');

    await path.step('LO', 'login บัญชีทดสอบ → หน้าแรก', () async {
      expect(CmApi.enabled, isTrue, reason: 'ต้องรันด้วย --dart-define=CM_API_BASE');
      await TokenStore.instance.clear();
      await BiometricLock.instance.setEnabled(false);
      final testOnError = FlutterError.onError;
      app.main();
      await $.pump(const Duration(seconds: 3));
      FlutterError.onError = testOnError;
      await loginTestAccount($, timeout: _wait);
    });

    await path.step('BS', 'แถบล่าง ตั้งค่า → มีสวิตช์ "เข้าแอปด้วย ..." (เครื่องลงทะเบียนใบหน้า/ลายนิ้วมือไว้แล้ว) ค่าเริ่มต้นปิด',
        () async {
      final nav = find.descendant(of: find.byType(BottomNavigationBar), matching: find.text('ตั้งค่า'));
      await $.tester.tap(nav);
      await $(SettingPage).waitUntilVisible(timeout: _wait);
      expect(await BiometricLock.instance.isAvailable(), isTrue,
          reason: 'เครื่องยังไม่ได้ลงทะเบียน Face ID / ลายนิ้วมือ (รันผ่าน tool/bio_device_test.sh)');
      await $(const ValueKey('setting_biometric')).scrollTo(maxScrolls: 30);
      expect($.tester.widget<Switch>(_bioSwitch()).value, isFalse);
    });

    await path.step('BE', 'แตะเปิดสวิตช์ → ระบบให้สแกน → สแกนผ่าน → สวิตช์เปิด จำค่าในเครื่อง', () async {
      await $.tester.tap(_bioSwitch());
      final ok = await _scanUntil($, () async => $.tester.widget<Switch>(_bioSwitch()).value);
      expect(ok, isTrue, reason: 'สแกนจำลองไม่ผ่าน (hook ไม่ได้ยิงคำสั่ง หรือหน้าสแกนไม่ขึ้น)');
      expect(await BiometricLock.instance.isEnabled(), isTrue);
    });

    await path.step('BU', 'เปิดหน้าเข้าแอปใหม่แบบเปิดแอป (มี token + ล็อกไว้) → ต้องสแกนก่อน → สแกนผ่าน → หน้าแรก', () async {
      app.navigatorKey.currentState!.pushAndRemoveUntil(
        MaterialPageRoute(builder: (_) => const PinLoginPage()),
        (route) => false,
      );
      // รอให้หน้าเดิมที่ถูกเอาออกหายจาก tree (ระหว่าง transition หน้าแรกเดิมยังอยู่ใต้หน้าใหม่) แล้วดูเฉพาะหน้าที่อยู่บนสุด/แตะได้
      await $.pump(const Duration(seconds: 2));
      expect(find.byType(HomeScreen).hitTestable(), findsNothing, reason: 'ต้องยังไม่เข้าหน้าแรกก่อนสแกน');
      final ok = await _scanUntil($, () async => find.byType(HomeScreen).hitTestable().evaluate().isNotEmpty);
      expect(ok, isTrue, reason: 'สแกนผ่านแล้วไม่เข้าหน้าแรก');
      expect(await TokenStore.instance.read(), isNotNull);
    });

    await path.step('BO', 'ปิดสวิตช์ในตั้งค่าได้ทันทีโดยไม่ต้องสแกน (คืนค่าเริ่มต้น)', () async {
      // ปิดแผ่น/ป๊อปอัปที่อาจขึ้นหลังเข้าหน้าแรก
      if ($('ไว้ทีหลัง').exists) await $('ไว้ทีหลัง').tap();
      final nav = find.descendant(of: find.byType(BottomNavigationBar), matching: find.text('ตั้งค่า'));
      await $.tester.tap(nav);
      await $(SettingPage).waitUntilVisible(timeout: _wait);
      await $(const ValueKey('setting_biometric')).scrollTo(maxScrolls: 30);
      expect($.tester.widget<Switch>(_bioSwitch()).value, isTrue);
      await $.tester.tap(_bioSwitch());
      await $.pump(const Duration(seconds: 1));
      expect($.tester.widget<Switch>(_bioSwitch()).value, isFalse);
      expect(await BiometricLock.instance.isEnabled(), isFalse);
    });
  });
}
