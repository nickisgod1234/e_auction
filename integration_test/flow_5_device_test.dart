// flow test ขั้น 5 บนเครื่องจริง (patrol): เปิดหน้าประมูลลดจำนวน AS03 จากรายการจริงของ ERP
// ห้ามจองจริงบน production: ตรวจจำนวนที่เหลือ ปุ่ม และหน้าต่างจอง แล้วกดยกเลิก
// ต้องรันด้วย --dart-define=CM_API_BASE=... (login บัญชีทดสอบผ่าน cm-api dev)

import 'package:e_auction/models/auction.dart';
import 'package:e_auction/core/cm_api.dart';
import 'package:e_auction/core/token_store.dart';
import 'package:e_auction/main.dart' as app;
import 'package:e_auction/views/first_page/auction_page/quantity_reduction_auction_detail_page.dart';
import 'package:e_auction/views/first_page/widget_home_cm/current_auction_card.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:patrol/patrol.dart';

import '../test/flows/flow_harness.dart';
import 'support/test_login.dart';

const _wait = Duration(seconds: 20);

void main() {
  patrolTest('ขั้น 5 · D5 บนเครื่อง: เปิดหน้าประมูลลดจำนวนจริง (ไม่จองจริง)',
      config: const PatrolTesterConfig(settlePolicy: SettlePolicy.trySettle), ($) async {
    final path = FlowPath(5, 'D5', 'บนเครื่อง: หน้าประมูลลดจำนวนจริง (ไม่จองจริง)');
    var found = false;

    await path.step('A', 'login บัญชีทดสอบ แล้วแตะการ์ด AS03', () async {
      expect(CmApi.enabled, isTrue, reason: 'ต้องรันด้วย --dart-define=CM_API_BASE');
      await TokenStore.instance.clear();
      final testOnError = FlutterError.onError;
      app.main();
      await $.pump(const Duration(seconds: 3));
      FlutterError.onError = testOnError;
      await loginTestAccount($, timeout: _wait);
      await $(CurrentAuctionCard).waitUntilVisible(timeout: _wait);
      final cards = $(CurrentAuctionCard).evaluate().toList();
      final index = cards.indexWhere((e) => (e.widget as CurrentAuctionCard).auction.type == AuctionType.quantity);
      if (index < 0) return; // ตอนนี้ไม่มี AS03 เปิดอยู่บน production
      found = true;
      await $(CurrentAuctionCard).at(index).scrollTo().tap();
      await $(QuantityReductionAuctionDetailPage).waitUntilVisible(timeout: _wait);
    });
    if (!found) {
      markTestSkipped('ตอนนี้ไม่มีประมูลลดจำนวนที่เปิดอยู่บน production');
      return;
    }
    await path.step('R', 'แสดงจำนวนที่เหลือจากเซิร์ฟเวอร์', () async {
      await $.pump(const Duration(seconds: 4));
      expect($(RegExp('เหลือ')).exists, isTrue);
    });
    await path.step('BT', 'ยังเปิด → กดเข้าร่วมการจอง เปิดหน้าต่างจอง · ปิดแล้ว → สิ้นสุดการประมูล', () async {
      if ($('สิ้นสุดการประมูล').exists) return;
      await $(RegExp('เข้าร่วมการจอง|จองเพิ่ม')).tap();
      await $('จองเลย').waitUntilVisible(timeout: _wait);
      await $('ยกเลิก').tap(); // ไม่จองจริง
    });
  });
}
