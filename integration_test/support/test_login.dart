// ตัวช่วย login บัญชีทดสอบของ device test (ไม่ใช่ไฟล์ test · patrol รวมเฉพาะไฟล์ *_test.dart)
//
// - ทาง cm-api (--dart-define=CM_API_BASE): หน้าเบอร์ + PIN ใช้ DEMO_PHONE / DEMO_PIN จาก build/pin/demo.env
//   (ตั้งแต่รอบ PIN 29 พ.ย. 2026 หน้าแรกของแอปทาง cm-api คือ PinLoginPage ปุ่ม "ล็อกอินด้วยเบอร์โทร" ไม่มีแล้ว)
// - ทางเดิม (build สโตร์): ปุ่ม "ล็อกอินด้วยเบอร์โทร" → เบอร์ทดลอง 0001112345 + OTP 12345 ที่แอปจัดการเองในเครื่อง
//
// จบที่หน้าแรก: ระหว่างรอจะกด "ไม่ใช้" (ถามใช้สแกนนิ้ว/ใบหน้า) และ "ยอมรับ" PDPA ให้
// acceptPdpa = false ให้ test ขั้น 3 กด PDPA เอง · แผ่น "เปิดการแจ้งเตือนไหม" ปิดให้เมื่อ dismissNotificationSheet = true (ขั้น 1 ต้องเห็นแผ่นนี้จึงส่ง false)

import 'package:e_auction/core/cm_api.dart';
import 'package:e_auction/views/first_page/home_screen.dart';
import 'package:e_auction/views/first_page/request_otp_page/pin_login_page.dart';
import 'package:e_auction/views/first_page/request_otp_page/pin_widgets.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:patrol/patrol.dart';

const demoPhone = String.fromEnvironment('DEMO_PHONE', defaultValue: '0001112345');
const demoPin = String.fromEnvironment('DEMO_PIN');

/// หน้าแรกของแอปพร้อมให้ login แล้ว (หน้าเบอร์ + PIN หรือปุ่มล็อกอินด้วยเบอร์โทรของทางเดิม)
Future<void> waitLoginScreen(PatrolIntegrationTester $, {Duration timeout = const Duration(seconds: 25)}) async {
  if (CmApi.enabled) {
    await $(PinLoginPage).waitUntilVisible(timeout: timeout);
  } else {
    await $('ล็อกอินด้วยเบอร์โทร').waitUntilVisible(timeout: timeout);
  }
}

/// login บัญชีทดสอบจากหน้าแรกของแอป แล้วรอจนเข้าหน้าแรก (HomeScreen)
Future<void> loginTestAccount(
  PatrolIntegrationTester $, {
  Duration timeout = const Duration(seconds: 25),
  bool dismissNotificationSheet = true,
  bool acceptPdpa = true,
}) async {
  await waitLoginScreen($, timeout: timeout);
  if (CmApi.enabled) {
    expect(demoPin.length, 6, reason: 'ต้องรันด้วย --dart-define-from-file=build/pin/demo.env');
    await $(PhoneTextField).$(TextField).enterText(demoPhone);
    await $(PinTextField).$(TextField).enterText(demoPin);
    FocusManager.instance.primaryFocus?.unfocus();
    await $.pump(const Duration(milliseconds: 500));
    await $(LoginButton).tap();
  } else {
    await $('ล็อกอินด้วยเบอร์โทร').tap();
    await $(TextField).enterText('0001112345');
    await $('ตกลง').tap();
    // หน้ากรอก OTP เป็นช่องละหลัก 5 ช่อง (5 TextField สุดท้ายบนจอ) ปุ่มยืนยันชื่อ ยืนยันรหัส
    await $('ยืนยันรหัส').waitUntilVisible(timeout: timeout);
    const otp = '12345';
    final first = $(TextField).evaluate().length - otp.length;
    for (var i = 0; i < otp.length; i++) {
      await $(TextField).at(first + i).enterText(otp[i]);
    }
    await $('ยืนยันรหัส').tap();
  }
  final end = DateTime.now().add(timeout);
  while (!$(HomeScreen).exists && DateTime.now().isBefore(end)) {
    if ($('ไม่ใช้').exists) await $('ไม่ใช้').tap();
    if (acceptPdpa && $('นโยบายความเป็นส่วนตัว (PDPA)').exists && $('ยอมรับ').exists) await $('ยอมรับ').tap();
    await $.pump(const Duration(milliseconds: 500));
  }
  // PDPA อาจขึ้นหลังหน้าแรกเปิดแล้ว (ถามเซิร์ฟเวอร์ก่อน) รอสั้นๆ แล้วกดยอมรับ
  for (var i = 0; acceptPdpa && i < 6; i++) {
    await $.pump(const Duration(milliseconds: 500));
    if ($('นโยบายความเป็นส่วนตัว (PDPA)').exists && $('ยอมรับ').exists) {
      await $('ยอมรับ').tap();
      break;
    }
  }
  if (dismissNotificationSheet && $('เปิดการแจ้งเตือนไหม').exists) await $('ไว้ทีหลัง').tap();
  expect($(HomeScreen).exists, isTrue, reason: 'login แล้วไม่เข้าหน้าแรก');
}
