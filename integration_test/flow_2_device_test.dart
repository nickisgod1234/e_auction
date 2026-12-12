// flow test ขั้น 2 บนเครื่องจริง (patrol): login ผ่าน cm-api ตัวจริงที่รันบน Mac (dev)
// ต้องรันด้วย --dart-define=CM_API_BASE=... และ --dart-define-from-file=build/pin/demo.env
// (tool/flow_test.sh ใส่ให้เมื่อเรียก cm-api ได้และมีไฟล์นี้ · ไฟล์เก็บเบอร์และ PIN ทดสอบ ไม่เข้า git)
//
// - D2: เบอร์ทดสอบ + PIN → หน้าแรก (ไม่ใช้ OTP)
// - D2b: ออกจากระบบ → ลืม PIN → OTP ทดสอบ (เบอร์ทดสอบไม่ส่ง SMS และไม่นับโควตา) → ตั้ง PIN ใหม่ → หน้าแรก
//   ตั้ง PIN ใหม่เป็นค่าเดิมใน demo.env เสมอ บัญชีทดสอบจึงยังตรงกับไฟล์ (เซิร์ฟเวอร์รับ PIN ทดสอบอยู่แล้ว)
// - ไม่ทดสอบ PIN ผิดจนล็อก (PIN_LOCKED) บนเครื่อง · ทดสอบใน flow test ที่ใช้ backend ปลอมแทน
// - ทั้งสองเส้นอยู่ใน patrolTest เดียว เพราะ Android ไม่ใช้ orchestrator (test ถัดไปจะรันในโปรเซสเดิม เรียก main() ซ้ำไม่ได้)
// - FLOWSHOT = จุดจับภาพหน้าจอ (สคริปต์นอกแอปดู log แล้วจับภาพ) หยุดรอให้จับภาพ 3 วินาที

import 'package:e_auction/core/cm_api.dart';
import 'package:e_auction/core/token_store.dart';
import 'package:e_auction/main.dart' as app;
import 'package:e_auction/services/auth_service/cm_auth_service.dart';
import 'package:e_auction/views/first_page/home_screen.dart';
import 'package:e_auction/views/first_page/request_otp_page/pin_login_page.dart';
import 'package:e_auction/views/first_page/request_otp_page/pin_widgets.dart';
import 'package:e_auction/views/first_page/request_otp_page/set_pin_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:patrol/patrol.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../test/flows/flow_harness.dart';

const _wait = Duration(seconds: 20);
const _demoPhone = String.fromEnvironment('DEMO_PHONE', defaultValue: '0001112345');
const _demoPin = String.fromEnvironment('DEMO_PIN');

void main() {
  patrolTest('ขั้น 2 · D2/D2b บนเครื่อง: เบอร์ + PIN ผ่าน cm-api จริง และลืม PIN → OTP → ตั้ง PIN ใหม่',
      config: const PatrolTesterConfig(settlePolicy: SettlePolicy.trySettle), ($) async {
    Future<void> shot(String name) async {
      // ignore: avoid_print
      print('FLOWSHOT $name');
      await $.pump(const Duration(seconds: 3));
    }

    void hideKeyboard() => FocusManager.instance.primaryFocus?.unfocus();

    /// รอจนเข้าหน้าแรก ระหว่างทางกดผ่านป๊อปอัปที่อาจขึ้น (ชวนเปิด Face ID, PDPA, ขอเปิดแจ้งเตือน)
    Future<void> waitHome() async {
      final end = DateTime.now().add(_wait);
      while (!$(HomeScreen).exists && DateTime.now().isBefore(end)) {
        if ($('ไม่ใช้').exists) await $('ไม่ใช้').tap();
        if ($('นโยบายความเป็นส่วนตัว (PDPA)').exists) await $('ยอมรับ').tap();
        await $.pump(const Duration(milliseconds: 500));
      }
      await $.pump(const Duration(seconds: 1));
      if ($('นโยบายความเป็นส่วนตัว (PDPA)').exists) await $('ยอมรับ').tap();
      if ($('เปิดการแจ้งเตือนไหม').exists) await $('ไว้ทีหลัง').tap();
      expect($(HomeScreen).exists, isTrue);
    }

    Future<void> expectTokenStored() async {
      final token = await TokenStore.instance.read();
      expect(token, isNotNull);
      expect(token, isNotEmpty);
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getString('token_otp'), 'cm-api');
      expect(int.tryParse(prefs.getString('id') ?? ''), isNotNull, reason: 'ต้องได้ customer_id จากเซิร์ฟเวอร์');
    }

    // ---------- D2: เบอร์ทดสอบ + PIN → หน้าแรก ----------
    final d2 = FlowPath(2, 'D2', 'บนเครื่อง: เบอร์ทดสอบ + PIN ผ่าน cm-api จริง → หน้าแรก (ไม่ใช้ OTP)');

    await d2.step('A', 'เปิดแอปจริงได้ ตั้งให้ใช้ cm-api และมีเบอร์ + PIN ทดสอบ', () async {
      expect(CmApi.enabled, isTrue, reason: 'ต้องรันด้วย --dart-define=CM_API_BASE');
      expect(_demoPin.length, 6, reason: 'ต้องรันด้วย --dart-define-from-file=build/pin/demo.env (DEMO_PIN)');
      await TokenStore.instance.clear(); // เริ่มจากยังไม่ login
      // main() ผูก FlutterError.onError เข้า Crashlytics · คืนของ test ไว้ ไม่งั้น test ที่ล้มจะค้างไม่จบ
      final testOnError = FlutterError.onError;
      app.main();
      await $.pump(const Duration(seconds: 3));
      FlutterError.onError = testOnError;
    });
    await d2.step('T', 'ไม่มี token อยู่หน้าเบอร์ + PIN (มีปุ่มลืม PIN และสมัคร / เข้าด้วย OTP)', () async {
      await $('สมัคร / เข้าด้วย OTP').waitUntilVisible(timeout: _wait);
      expect($(PinLoginPage).exists, isTrue);
      expect($('ลืม PIN').exists, isTrue);
      await shot('pin_login');
    });
    await d2.step('C', 'กรอกเบอร์ทดสอบและ PIN 6 หลัก แล้วกดเข้าสู่ระบบ', () async {
      await $(PhoneTextField).$(TextField).enterText(_demoPhone);
      await $(PinTextField).$(TextField).enterText(_demoPin);
      hideKeyboard();
      await $.pump(const Duration(milliseconds: 500));
      await $(LoginButton).tap();
    });
    await d2.step('PL', 'cm-api รับ PIN (pin/login) ไม่ขึ้นข้อความผิด', () async {
      final end = DateTime.now().add(_wait);
      while ($(PinLoginPage).exists && DateTime.now().isBefore(end)) {
        await $.pump(const Duration(milliseconds: 500));
      }
      expect($(PinLoginPage).exists, isFalse, reason: 'ยังอยู่หน้าเบอร์ + PIN (PIN ไม่ผ่าน หรือเซิร์ฟเวอร์ไม่ตอบ)');
    });
    await d2.step('S', 'token อยู่ใน Keychain/Keystore จริง ไม่อยู่ใน SharedPreferences และจำเบอร์ล่าสุด', () async {
      await expectTokenStored();
      expect(await const CmAuthService().lastPhone(), _demoPhone);
    });
    await d2.step('Z', 'เข้าหน้าแรก', waitHome);

    // ---------- D2b: ลืม PIN → OTP ทดสอบ → ตั้ง PIN ใหม่ ----------
    final d2b = FlowPath(2, 'D2b', 'บนเครื่อง: ลืม PIN → OTP ทดสอบ → ตั้ง PIN ใหม่ → หน้าแรก');

    await d2b.step('LO', 'ออกจากระบบแล้วกลับหน้าเบอร์ + PIN โดยกรอกเบอร์ล่าสุดไว้ให้', () async {
      await const CmAuthService().logout();
      expect(await TokenStore.instance.read(), isNull);
      app.navigatorKey.currentState!.pushAndRemoveUntil(
        MaterialPageRoute(builder: (context) => const PinLoginPage()),
        (route) => false,
      );
      await $('ลืม PIN').waitUntilVisible(timeout: _wait);
      await shot('f2_pin_login'); // หน้า login: ไอคอนแถบสถานะต้องมองเห็น (รายงานไล่ใช้แอปข้อ 14)
      final phone = $(PhoneTextField).$(TextField).evaluate().single.widget as TextField;
      expect(phone.controller?.text, _demoPhone);
    });
    await d2b.step('OC', 'กดลืม PIN ไปหน้าขอ OTP โหมดลืม PIN เบอร์เดิมกรอกไว้ให้ แล้วกดขอรหัส', () async {
      await $('ลืม PIN').tap();
      await $('ขอรหัส OTP').waitUntilVisible(timeout: _wait);
      await shot('f2_forgot_pin'); // ปุ่มปิดต้องอยู่ใต้แถบสถานะ (รายงานไล่ใช้แอปข้อ 10)
      expect(find.byTooltip('ปิด'), findsOneWidget, reason: 'หน้าลืม PIN ต้องมีปุ่มปิด');
      final closeTop = $.tester.getTopLeft(find.byTooltip('ปิด')).dy;
      final safeTop = MediaQuery.of($.tester.element(find.byTooltip('ปิด'))).padding.top;
      expect(closeTop, greaterThanOrEqualTo(safeTop), reason: 'ปุ่มปิดต้องไม่คร่อมแถบสถานะ');
      expect($(TextField).evaluate().any((e) => (e.widget as TextField).controller?.text == _demoPhone), isTrue);
      await $('ขอรหัส OTP').tap();
    });
    await d2b.step('O', 'cm-api ส่งรหัสแล้ว (เบอร์ทดสอบไม่ส่ง SMS) ป๊อปอัป OTP ขึ้น', () async {
      await $('ยืนยันรหัส').waitUntilVisible(timeout: _wait);
    });
    await d2b.step('V', 'กรอกรหัสทดสอบ 5 หลักแล้วยืนยันกับเซิร์ฟเวอร์จริง', () async {
      const otp = '12345';
      final first = $(TextField).evaluate().length - otp.length;
      for (var i = 0; i < otp.length; i++) {
        await $(TextField).at(first + i).enterText(otp[i]);
      }
      hideKeyboard();
      await $('ยืนยันรหัส').tap();
    });
    await d2b.step('NP', 'ไปหน้าตั้ง PIN ใหม่ (โหมดลืม PIN ไม่ต้องใส่ PIN เดิม)', () async {
      await $(SetPinPage).waitUntilVisible(timeout: _wait);
      await $('ตั้ง PIN ใหม่').waitUntilVisible(timeout: _wait);
      expect($('PIN เดิม').exists, isFalse);
      await expectTokenStored();
      await shot('set_pin');
    });
    await d2b.step('NR', 'ตั้ง PIN ใหม่ (ค่าเดิมของบัญชีทดสอบ) สำเร็จ แจ้งผลการออกจากระบบเครื่องอื่น', () async {
      final fields = $(PinTextField).$(TextField);
      await fields.at(0).enterText(_demoPin);
      await fields.at(1).enterText(_demoPin);
      hideKeyboard();
      await $.pump(const Duration(milliseconds: 500));
      await $('บันทึก PIN').tap();
      await $('ตั้ง PIN ใหม่เรียบร้อย').waitUntilVisible(timeout: _wait);
      await $('ตกลง').tap();
    });
    await d2b.step('Z', 'เข้าหน้าแรก', waitHome);
  });
}
