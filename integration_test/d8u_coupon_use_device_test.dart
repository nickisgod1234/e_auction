// ขั้น 8 · D8U บนเครื่องจริง (patrol) ทาง cm-api dev: กดใช้คูปองกับประมูลที่ชนะจริงจนสำเร็จ
//
// ต้องรันผ่าน tool/flow_test.sh พร้อม DEVICE_HOOK ให้ออกคูปองใหม่ทุกรอบ (ก่อนแต่ละ OS) และยกเลิกหลังทดสอบ:
//   DEVICE_HOOK=tool/dev_coupon_fixture.sh DEVICE_TEST=integration_test/d8u_coupon_use_device_test.dart tool/flow_test.sh 8 device
//
// ข้อมูลบน cm_erp_dev (fixture เตรียมให้บัญชีทดสอบ = เบอร์ใน OTP_DEMO_PINS ไม่ผูก id ตายตัว):
//   ประมูลที่ชนะ "[TEST-CLAUDE] ประมูลที่ชนะ D8U" ราคา 1,300 และ "[TEST-CLAUDE] ประมูลที่ชนะ D8U-2" ราคา 4,500
//   (test หา id จากชื่อในรายการที่ชนะเอง · id เดิม 416/417 หายไปตอนนำเข้า dev ใหม่ 1 ธ.ค. 2026)
// fixture ออกคูปอง "[TEST-CLAUDE] คูปองใช้จริง D8U" (10% สูงสุด 500) ให้ 2 ใบ:
//   ใบแรกใช้จริงกับประมูล D8U → ลด 130 เหลือ 1,170 · ใบที่สองตรวจว่าใช้ซ้ำกับประมูลเดิมไม่ได้ (ไม่ใช้จริง)
// ทุกเส้นอยู่ใน patrolTest เดียว (Android รันในโปรเซสเดิม เรียก main() ซ้ำไม่ได้) · FLOWSHOT = จุดจับภาพ

import 'package:e_auction/core/app_error.dart';
import 'package:e_auction/core/cm_api.dart';
import 'package:e_auction/core/token_store.dart';
import 'package:e_auction/main.dart' as app;
import 'package:e_auction/models/coupon_model.dart';
import 'package:e_auction/services/coupon_service.dart';
import 'package:e_auction/views/first_page/coupon_page/coupon_detail_page.dart';
import 'package:e_auction/views/first_page/coupon_page/my_coupons_page.dart';
import 'package:e_auction/views/first_page/home_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:patrol/patrol.dart';

import '../test/flows/flow_harness.dart';
import 'support/test_login.dart';

const _wait = Duration(seconds: 25);
const _couponName = '[TEST-CLAUDE] คูปองใช้จริง D8U';
const _wonTitle = '[TEST-CLAUDE] ประมูลที่ชนะ D8U';
const _otherTitle = '[TEST-CLAUDE] ประมูลที่ชนะ D8U-2';

void main() {
  patrolTest('ขั้น 8 · D8U บนเครื่อง: ใช้คูปองกับประมูลที่ชนะจริง',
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

    bool text(String s) => find.text(s).evaluate().isNotEmpty;

    final path = FlowPath(8, 'D8U', 'บนเครื่อง: ใช้คูปองกับประมูลที่ชนะจริง (cm-api dev)');
    late List<Coupon> mine;
    late String auctionId; // ประมูลที่ชนะ 1,300 ที่ใช้คูปองจริง
    late String otherId; // ประมูลที่ชนะอีกรายการ 4,500

    await path.step('A', 'login บัญชีทดสอบ ด้วย PIN ผ่าน cm-api จริง', () async {
      expect(CmApi.enabled, isTrue, reason: 'ต้องรันด้วย --dart-define=CM_API_BASE');
      await TokenStore.instance.clear();
      final testOnError = FlutterError.onError;
      app.main();
      await $.pump(const Duration(seconds: 3));
      FlutterError.onError = testOnError;
      await loginTestAccount($, timeout: _wait);
    });

    await path.step('CL', 'เปิดคูปองของฉัน มีคูปองทดสอบใหม่ 2 ใบในแท็บใช้ได้ (fixture ออกให้ก่อนรอบนี้)', () async {
      mine = (await CouponService.list()).where((c) => c.name == _couponName && c.canUse).toList();
      expect(mine.length, 2, reason: 'ต้องรันพร้อม DEVICE_HOOK=tool/dev_coupon_fixture.sh');
      final won = await CouponService.wonAuctions();
      String idOf(String title) {
        final w = won.where((w) => w.title == title).toList();
        expect(w, isNotEmpty, reason: 'บัญชีทดสอบต้องชนะ "$title" (fixture สร้างให้)');
        return w.first.auctionId;
      }
      auctionId = idOf(_wonTitle);
      otherId = idOf(_otherTitle);
      await until(() => $(HomeScreen).exists);
      await $.tester.tap(find.byTooltip('คูปองของฉัน'));
      await $(MyCouponsPage).waitUntilVisible(timeout: _wait);
      await until(() => $(RegExp(r'^ใช้ได้ \(\d+\)$')).exists || $('โหลดคูปองไม่สำเร็จ').exists);
      expect($('โหลดคูปองไม่สำเร็จ').exists, isFalse);
      expect(find.byKey(ValueKey('coupon-${mine.first.code}')), findsOneWidget);
    });

    await path.step('CDT', 'แตะคูปอง → หน้ารายละเอียด ลด 10% สูงสุด ฿500 มีปุ่มใช้กับประมูลที่ชนะ', () async {
      await $.tester.ensureVisible(find.byKey(ValueKey('coupon-${mine.first.code}')));
      await $.tester.tap(find.byKey(ValueKey('coupon-${mine.first.code}')));
      await $(CouponDetailPage).waitUntilVisible(timeout: _wait);
      await until(() => $('ลดสูงสุด').exists);
      expect($('฿500').exists, isTrue);
      expect(find.byKey(const ValueKey('coupon-use-button')), findsOneWidget);
    });

    await path.step('CW', 'แตะ ใช้กับประมูลที่ชนะ → รายการจาก /me/bids มีประมูล D8U ราคาที่ชนะ ฿1,300 → เลือก', () async {
      await $.tester.tap(find.byKey(const ValueKey('coupon-use-button')));
      await until(() => $('เลือกประมูลที่จะใช้คูปอง').exists || $('ยังไม่มีประมูลที่ชนะ').exists);
      expect($('เลือกประมูลที่จะใช้คูปอง').exists, isTrue, reason: 'บัญชีทดสอบต้องเห็นประมูลที่ชนะ');
      final tile = find.byKey(ValueKey('won-$auctionId'));
      expect(tile, findsOneWidget);
      expect(find.descendant(of: tile, matching: find.text('ราคาที่ชนะ ฿1,300')), findsOneWidget);
      await shot('d8u_won_sheet');
      await $.tester.tap(tile);
    });

    await path.step('CQ', 'ยืนยันใช้คูปองแสดงยอดจาก quote: ยอด ฿1,300 ส่วนลด -฿130 ยอดสุทธิ ฿1,170', () async {
      await until(() => $('ยืนยันใช้คูปอง').exists);
      expect($('ยืนยันใช้คูปอง').exists, isTrue);
      expect(text('฿1,300'), isTrue);
      expect(text('-฿130'), isTrue);
      expect(text('฿1,170'), isTrue);
      await shot('d8u_confirm');
    });

    await path.step('CU', 'กด ใช้คูปอง → POST use สำเร็จ คูปองเป็น ใช้แล้ว ส่วนลดที่ได้ ฿130 ใช้กับประมูล D8U', () async {
      await $.tester.tap(find.byKey(const ValueKey('coupon-use-confirm')));
      await until(() => $('ใช้คูปองแล้ว ลด ฿130').exists || find.byType(SnackBar).evaluate().isNotEmpty);
      expect($('ใช้คูปองแล้ว ลด ฿130').exists, isTrue);
      await until(() => $('ส่วนลดที่ได้').exists);
      expect(text('฿130'), isTrue);
      expect(text('#$auctionId'), isTrue);
      expect(find.byKey(const ValueKey('coupon-use-button')), findsNothing, reason: 'ใช้แล้วต้องไม่มีปุ่มใช้อีก');
      final used = await CouponService.detail(mine.first.code);
      expect([used.status, used.usedAuctionId, used.usedDiscount], ['used', auctionId, 130]);
      await shot('d8u_used');
    });

    await path.step('CH', 'กลับหน้ารายการ: คูปองย้ายไปแท็บใช้แล้ว (ประวัติ) ไม่อยู่ในแท็บใช้ได้', () async {
      await back();
      await $(MyCouponsPage).waitUntilVisible(timeout: _wait);
      // หน้ารายการโหลดใหม่หลังใช้คูปอง: รอจนใบที่ใช้แล้วหายจากแท็บใช้ได้ (แท็บแรก) เหลือใบที่สอง
      final usedCard = find.byKey(ValueKey('coupon-${mine.first.code}'));
      await until(() => $(RegExp(r'^ใช้ได้ \(\d+\)$')).exists && usedCard.evaluate().isEmpty);
      expect(find.byKey(ValueKey('coupon-${mine[1].code}')), findsOneWidget);
      expect(find.byKey(ValueKey('coupon-${mine.first.code}')), findsNothing);
      await $.tester.tap(find.textContaining(RegExp(r'^ใช้แล้ว \(')));
      await $.pump(const Duration(seconds: 2));
      expect(find.byKey(ValueKey('coupon-${mine.first.code}')), findsOneWidget);
      await shot('d8u_history');
    });

    await path.step('CU', 'ใช้ซ้ำกับประมูลเดิมไม่ได้: ใบที่สองไม่เห็นประมูล D8U ในรายการ และเซิร์ฟเวอร์ตอบ COUPON_ALREADY_APPLIED · ใบแรกใช้อีกไม่ได้ทั้งประมูลเดิมและ D8U-2', () async {
      await $.tester.tap(find.textContaining(RegExp(r'^ใช้ได้ \(')));
      await $.pump(const Duration(seconds: 1));
      final second = find.byKey(ValueKey('coupon-${mine[1].code}'));
      await $.tester.ensureVisible(second);
      await $.tester.tap(second);
      await $(CouponDetailPage).waitUntilVisible(timeout: _wait);
      await until(() => find.byKey(const ValueKey('coupon-use-button')).evaluate().isNotEmpty);
      await $.tester.tap(find.byKey(const ValueKey('coupon-use-button')));
      await until(() => $('เลือกประมูลที่จะใช้คูปอง').exists || $('ยังไม่มีประมูลที่ชนะ').exists);
      expect(find.byKey(ValueKey('won-$auctionId')), findsNothing, reason: 'ประมูลที่ใช้คูปองแล้วต้องไม่ให้เลือกซ้ำ');
      await shot('d8u_reuse_sheet');
      await $.tester.tapAt(const Offset(20, 120)); // ปิดแผ่นด้านล่างโดยไม่เลือก
      await $.pump(const Duration(seconds: 1));

      Future<AppError?> useErr(String code) => CouponService.use(code, auctionId)
          .then<AppError?>((_) => null, onError: (Object e) => AppError.from(e));
      final again = await useErr(mine[1].code);
      expect(again?.code, 'COUPON_ALREADY_APPLIED');
      expect(again!.message, isNotEmpty);
      expect((await CouponService.detail(mine[1].code)).canUse, isTrue, reason: 'ใบที่สองต้องไม่ถูกตัด');
      // ใบแรก (ใช้แล้ว) กับประมูลเดิม: เซิร์ฟเวอร์ตรวจประมูลซ้ำก่อน → ALREADY_APPLIED · กับประมูลอื่นที่ชนะ (D8U-2) → NOT_USABLE
      expect((await useErr(mine.first.code))?.code, isIn(['COUPON_ALREADY_APPLIED', 'COUPON_NOT_USABLE']));
      final other = await CouponService.use(mine.first.code, otherId)
          .then<AppError?>((_) => null, onError: (Object e) => AppError.from(e));
      expect(other?.code, 'COUPON_NOT_USABLE');
    });
  });
}
