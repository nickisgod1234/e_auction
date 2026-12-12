// flow test ขั้น 8 บนเครื่องจริง (patrol) ทาง cm-api dev: แชทกับเจ้าหน้าที่ + คูปองของฉัน (T6)
// ต้องรันด้วย --dart-define=CM_API_BASE=... และ --dart-define-from-file=build/pin/demo.env (tool/flow_test.sh 8 device ใส่ให้)
//
// - แชท: ไม่ส่งข้อความ ตรวจแค่ว่าเปิดห้องและโหลดข้อความได้ (สร้าง/ใช้ห้องเดิมในฐาน dev)
// - คูปอง: ใช้แม่แบบโปรโมชันทดสอบบน cm_erp_dev รหัส TESTCLAUDE8 ("[TEST-CLAUDE] คูปองทดสอบ D8" สร้างไว้ 30 พ.ย. 2026)
//   รับได้ 1 ใบต่อบัญชี: รอบแรกได้คูปอง รอบถัดไปเซิร์ฟเวอร์ตอบ "รับแล้ว" (ตรวจทั้ง 2 แบบ)
//   ไม่ตัดคูปองจริง: quote ไม่ตัด · use ส่งประมูลที่ไม่ได้ชนะ เซิร์ฟเวอร์ต้องปฏิเสธ
// - ทุกเส้นอยู่ใน patrolTest เดียว (Android รันในโปรเซสเดิม เรียก main() ซ้ำไม่ได้)
// - FLOWSHOT = จุดจับภาพหน้าจอ หยุดรอ 3 วินาที

import 'package:e_auction/core/app_error.dart';
import 'package:e_auction/core/cm_api.dart';
import 'package:e_auction/core/token_store.dart';
import 'package:e_auction/main.dart' as app;
import 'package:e_auction/services/coupon_service.dart';
import 'package:e_auction/views/first_page/chat_page/chat_page.dart';
import 'package:e_auction/views/first_page/coupon_page/coupon_detail_page.dart';
import 'package:e_auction/views/first_page/coupon_page/my_coupons_page.dart';
import 'package:e_auction/views/first_page/home_screen.dart';
import 'package:e_auction/views/first_page/request_otp_page/pin_login_page.dart';
import 'package:e_auction/views/first_page/request_otp_page/pin_widgets.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:patrol/patrol.dart';

import '../test/flows/flow_harness.dart';

const _wait = Duration(seconds: 25);
const _demoPhone = String.fromEnvironment('DEMO_PHONE', defaultValue: '0001112345');
const _demoPin = String.fromEnvironment('DEMO_PIN');
const _claimCode = 'TESTCLAUDE8';
final _errorText = RegExp('เชื่อมต่อ.*ไม่ได้|ตอบช้า|ผิดพลาด|ไม่สำเร็จ');

void main() {
  patrolTest('ขั้น 8 · D8 บนเครื่อง: แชทและคูปองของฉันผ่าน cm-api จริง',
      config: const PatrolTesterConfig(settlePolicy: SettlePolicy.trySettle), ($) async {
    Future<void> shot(String name) async {
      // ignore: avoid_print
      print('FLOWSHOT $name');
      await $.pump(const Duration(seconds: 3));
    }

    Future<void> until(bool Function() done, {Duration timeout = _wait}) async {
      final end = DateTime.now().add(timeout);
      while (!done() && DateTime.now().isBefore(end)) {
        await $.pump(const Duration(milliseconds: 400));
      }
    }

    Future<void> back() async {
      await app.navigatorKey.currentState!.maybePop();
      await $.pump(const Duration(seconds: 1));
    }

    final chat = FlowPath(8, 'D8', 'บนเครื่อง: หน้าแชทเปิดห้องกับ cm-api');

    await chat.step('A', 'เปิดแอป login เบอร์ทดสอบ + PIN ผ่าน cm-api จริง แล้วแตะแท็บ แชทกับเจ้าหน้าที่', () async {
      expect(CmApi.enabled, isTrue, reason: 'ต้องรันด้วย --dart-define=CM_API_BASE');
      expect(_demoPin.length, 6, reason: 'ต้องรันด้วย --dart-define-from-file=build/pin/demo.env');
      await TokenStore.instance.clear();
      final testOnError = FlutterError.onError;
      app.main();
      await $.pump(const Duration(seconds: 3));
      FlutterError.onError = testOnError;
      await $(PinLoginPage).waitUntilVisible(timeout: _wait);
      await $(PhoneTextField).$(TextField).enterText(_demoPhone);
      await $(PinTextField).$(TextField).enterText(_demoPin);
      FocusManager.instance.primaryFocus?.unfocus();
      await $.pump(const Duration(milliseconds: 500));
      await $(LoginButton).tap();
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
      await $('แชท').last.tap();
      await $(ChatPage).waitUntilVisible(timeout: _wait);
    });
    await chat.step('SES', 'เปิดห้องและโหลดข้อความจาก cm-api ไม่มีข้อความผิดพลาด', () async {
      await $.pump(const Duration(seconds: 5));
      expect($(_errorText).exists, isFalse);
      await shot('d8_chat');
    });
    // กลับแท็บหน้าแรก (แชทเป็นแท็บในหน้าแรก ปุ่มย้อนกลับของระบบพากลับแท็บหน้าแรก)
    await back();
    await $.pump(const Duration(seconds: 1));

    final coupon = FlowPath(8, 'D8C', 'บนเครื่อง: คูปองของฉันกับ cm-api จริง');

    await coupon.step('CICON', 'หน้าแรกมีไอคอน คูปองของฉัน (ทาง cm-api)', () async {
      await until(() => $(HomeScreen).exists);
      expect(find.byTooltip('คูปองของฉัน'), findsOneWidget);
      await shot('d8c_home_icon');
    });
    await coupon.step('CL', 'แตะไอคอน → หน้าคูปองของฉันโหลดจาก GET /coupons ไม่มีข้อผิดพลาด แท็บมีตัวเลข', () async {
      await $.tester.tap(find.byTooltip('คูปองของฉัน'));
      await $(MyCouponsPage).waitUntilVisible(timeout: _wait);
      await until(() => $(RegExp(r'^ใช้ได้ \(\d+\)$')).exists || $('โหลดคูปองไม่สำเร็จ').exists);
      expect($('โหลดคูปองไม่สำเร็จ').exists, isFalse);
      expect($(RegExp(r'^ใช้แล้ว \(\d+\)$')).exists, isTrue);
    });
    await coupon.step('CCL', 'กรอกรหัสโปรโมชันทดสอบ → ได้คูปอง (รอบแรก) หรือเซิร์ฟเวอร์ตอบ รับแล้ว (รอบถัดไป) · คูปองอยู่ในแท็บใช้ได้', () async {
      await $.tester.enterText(find.byKey(const ValueKey('coupon-claim-field')), _claimCode);
      FocusManager.instance.primaryFocus?.unfocus();
      await $.pump(const Duration(milliseconds: 500));
      await $.tester.tap(find.byKey(const ValueKey('coupon-claim-button')));
      await until(() => $(RegExp('ได้รับคูปอง|รับคูปองนี้แล้ว')).exists);
      expect($(RegExp('ได้รับคูปอง|รับคูปองนี้แล้ว')).exists, isTrue);
      await shot('d8c_claimed');
      await until(() => $(RegExp(r'\[TEST-CLAUDE\] คูปองทดสอบ D8')).exists);
      expect($(RegExp(r'\[TEST-CLAUDE\] คูปองทดสอบ D8')).exists, isTrue);
    });

    // คูปองทดสอบของบัญชีนี้ (จากเซิร์ฟเวอร์)
    final mine = (await CouponService.list()).where((c) => c.name == '[TEST-CLAUDE] คูปองทดสอบ D8').toList();

    await coupon.step('CDT', 'แตะคูปองทดสอบ → หน้ารายละเอียดจาก GET /coupons/{code} แสดงส่วนลด 10% สูงสุด ฿500', () async {
      expect(mine, isNotEmpty);
      await $.tester.tap(find.byKey(ValueKey('coupon-${mine.first.code}')));
      await $(CouponDetailPage).waitUntilVisible(timeout: _wait);
      await until(() => $('ลดสูงสุด').exists);
      expect($('ลด 10%').exists, isTrue);
      expect($('฿500').exists, isTrue);
      await shot('d8c_detail');
    });
    await coupon.step('CW', 'แตะ ใช้กับประมูลที่ชนะ → รายการประมูลที่ชนะจาก /me/bids หรือแจ้งว่ายังไม่มี (ไม่เลือก ไม่ตัดคูปอง)', () async {
      if (!mine.first.canUse) {
        expect($(const ValueKey('coupon-use-button')).exists, isFalse, reason: 'คูปองที่ใช้ไม่ได้ต้องไม่มีปุ่มใช้');
        return;
      }
      await $.tester.tap(find.byKey(const ValueKey('coupon-use-button')));
      await until(() => $('ยังไม่มีประมูลที่ชนะ').exists || $('เลือกประมูลที่จะใช้คูปอง').exists || $(_errorText).exists);
      expect($('ยังไม่มีประมูลที่ชนะ').exists || $('เลือกประมูลที่จะใช้คูปอง').exists, isTrue);
      await shot('d8c_won_sheet');
      await $.tester.tapAt(const Offset(20, 120)); // ปิดแผ่นด้านล่างโดยไม่เลือก
      await $.pump(const Duration(seconds: 1));
    });
    await coupon.step('CQ', 'quote กับยอด 2,000 บาท เซิร์ฟเวอร์คำนวณ ลด 200 เหลือ 1,800 (ยังไม่ตัดคูปอง)', () async {
      if (!mine.first.canUse) return;
      final q = await CouponService.quote(mine.first.code, 2000);
      expect([q.amount, q.discount, q.total], [2000, 200, 1800]);
    });
    await coupon.step('CU', 'ใช้กับประมูลที่ไม่ได้ชนะ → เซิร์ฟเวอร์ปฏิเสธเป็นข้อความไทย คูปองยังใช้ได้', () async {
      if (!mine.first.canUse) return;
      final err = await CouponService.use(mine.first.code, '1')
          .then<AppError?>((_) => null, onError: (Object e) => AppError.from(e));
      expect(err, isNotNull, reason: 'ต้องไม่ตัดคูปองกับประมูลที่ไม่ได้ชนะ');
      expect(['AUCTION_NOT_WON', 'NOT_FOUND'], contains(err!.code));
      expect(err.message, isNotEmpty);
      expect((await CouponService.detail(mine.first.code)).canUse, isTrue);
    });
    await coupon.step('CH', 'กลับหน้ารายการ แท็บใช้แล้ว (ประวัติ) โหลดได้ไม่มีข้อผิดพลาด', () async {
      await back();
      await $(MyCouponsPage).waitUntilVisible(timeout: _wait);
      await $.tester.tap(find.textContaining(RegExp(r'^ใช้แล้ว \(')));
      await $.pump(const Duration(seconds: 2));
      expect($('โหลดคูปองไม่สำเร็จ').exists, isFalse);
      expect($('ยังไม่เคยใช้คูปอง').exists || find.textContaining('ใช้เมื่อ').evaluate().isNotEmpty, isTrue);
      await shot('d8c_history');
    });
  });
}
