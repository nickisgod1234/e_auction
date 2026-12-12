// flow test ขั้น 4 บนเครื่องจริง (patrol): เปิดหน้าประมูลราคาจากรายการจริงของ ERP
// ห้ามเสนอราคาจริงบน production: ตรวจแค่หน้ารายละเอียด ปุ่ม และข้อตกลง แล้วกดยกเลิก
// ต้องรันด้วย --dart-define=CM_API_BASE=... (login บัญชีทดสอบผ่าน cm-api dev)

import 'package:e_auction/models/auction.dart';
import 'package:e_auction/core/cm_api.dart';
import 'package:e_auction/core/token_store.dart';
import 'package:e_auction/main.dart' as app;
import 'package:e_auction/views/first_page/auction_page/auction_detail_view_page.dart';
import 'package:e_auction/views/first_page/widget_home_cm/current_auction_card.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:patrol/patrol.dart';

import '../test/flows/flow_harness.dart';
import 'support/test_login.dart';

const _wait = Duration(seconds: 20);

void main() {
  patrolTest('ขั้น 4 · D4 บนเครื่อง: เปิดหน้าประมูลจริง ปุ่มลงประมูลตรวจก่อนเปิดช่องกรอก',
      config: const PatrolTesterConfig(settlePolicy: SettlePolicy.trySettle), ($) async {
    final path = FlowPath(4, 'D4', 'บนเครื่อง: หน้าประมูลจริง (ไม่ส่งราคาจริง)');

    await path.step('A', 'login บัญชีทดสอบ แล้วแตะการ์ดประมูลราคาใบแรก', () async {
      expect(CmApi.enabled, isTrue, reason: 'ต้องรันด้วย --dart-define=CM_API_BASE');
      await TokenStore.instance.clear();
      final testOnError = FlutterError.onError;
      app.main();
      await $.pump(const Duration(seconds: 3));
      FlutterError.onError = testOnError;
      await loginTestAccount($, timeout: _wait);
      await $(CurrentAuctionCard).waitUntilVisible(timeout: _wait);
      // หาการ์ดที่ไม่ใช่ AS03 (ประมูลลดจำนวนเป็นขั้น 5)
      final cards = $(CurrentAuctionCard).evaluate().toList();
      final index = cards.indexWhere((e) => (e.widget as CurrentAuctionCard).auction.type != AuctionType.quantity);
      if (index < 0) {
        markTestSkipped('ตอนนี้ไม่มีประมูลราคาที่เปิดอยู่บน production');
        return;
      }
      await $(CurrentAuctionCard).at(index).tap();
      await $(AuctionDetailViewPage).waitUntilVisible(timeout: _wait);
    });
    if (!$(AuctionDetailViewPage).exists) return;
    await path.step('D', 'หน้ารายละเอียดแสดงราคาล่าสุดจากเซิร์ฟเวอร์', () async {
      await $.pump(const Duration(seconds: 4));
      expect($(CircularProgressIndicator).exists, isFalse);
    });
    await path.step('B', 'กดลงประมูล: ยังเปิดอยู่ → ข้อตกลงหรือช่องกรอกราคา · ปิดแล้ว → ปุ่ม ปิดประมูลแล้ว', () async {
      if ($('ปิดประมูลแล้ว').exists) {
        await $('ปิดประมูลแล้ว').tap();
        expect($('ยอมรับและดำเนินการต่อ').exists, isFalse);
        return;
      }
      final label = $('ลงประมูล').exists ? 'ลงประมูล' : 'เสนอราคา';
      await $(label).scrollTo().tap();
      await $.pump(const Duration(seconds: 3));
      expect($('ยอมรับและดำเนินการต่อ').exists || $(Dialog).exists, isTrue);
      // ไม่ส่งราคาจริง: ยกเลิก
      await $('ยกเลิก').first.tap();
    });
  });
}
