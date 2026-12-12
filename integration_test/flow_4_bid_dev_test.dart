// ขั้น 4 · D4B บนเครื่อง: เสนอราคาจริงผ่าน cm-api **ฐาน dev เท่านั้น** (ผู้ใช้อนุญาต 22 พ.ย. 2026)
// กันพลาดไปเสนอราคาบน production: ต้องเป็น cm-api บนเครื่องนี้ (localhost / 10.0.2.2) ไม่งั้นข้าม
// เสนอราคาครั้งเดียวในประมูลที่ระบุด้วย --dart-define=DEV_BID_AUCTION=<id> ราคา = ราคาปัจจุบัน + ขั้นต่ำ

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
const _auctionId = String.fromEnvironment('DEV_BID_AUCTION');

bool get _isLocalDev => CmApi.baseUrl.contains('localhost:8088') || CmApi.baseUrl.contains('10.0.2.2:8088');

void main() {
  patrolTest('ขั้น 4 · D4B บนเครื่อง: เสนอราคาจริงผ่าน cm-api ฐาน dev',
      config: const PatrolTesterConfig(settlePolicy: SettlePolicy.trySettle), ($) async {
    if (!_isLocalDev || _auctionId.isEmpty) {
      markTestSkipped('ต้องเป็น cm-api dev บนเครื่องนี้ และระบุ DEV_BID_AUCTION');
      return;
    }
    final path = FlowPath(4, 'D4B', 'บนเครื่อง: เสนอราคาจริงผ่าน cm-api (ฐาน dev)');
    late num amount;

    await path.step('A', 'login บัญชีทดสอบ แล้วเปิดประมูลที่ระบุ', () async {
      await TokenStore.instance.clear();
      final testOnError = FlutterError.onError;
      app.main();
      await $.pump(const Duration(seconds: 3));
      FlutterError.onError = testOnError;
      await loginTestAccount($, timeout: _wait);
      await $(CurrentAuctionCard).waitUntilVisible(timeout: _wait);
      final cards = $(CurrentAuctionCard).evaluate().toList();
      final index = cards.indexWhere(
          (e) => (e.widget as CurrentAuctionCard).auction.infoId == _auctionId);
      expect(index, greaterThanOrEqualTo(0), reason: 'ไม่เจอประมูล $_auctionId ในหน้าแรก');
      await $(CurrentAuctionCard).at(index).scrollTo().tap();
      await $(AuctionDetailViewPage).waitUntilVisible(timeout: _wait);
      final before = await CmApi.call('GET', '/biddee/auctions/$_auctionId') as Map;
      amount = (before['current_price'] as num) + (before['step'] as num);
    });
    await path.step('B', 'กดลงประมูล ผ่านการตรวจ login และเวลา', () async {
      await $.pump(const Duration(seconds: 3));
      await $('ลงประมูล').scrollTo().tap();
      await $.pump(const Duration(seconds: 2));
    });
    await path.step('DIS', 'ยอมรับข้อตกลงก่อนประมูล', () async {
      if ($('ยอมรับและดำเนินการต่อ').exists) await $('ยอมรับและดำเนินการต่อ').tap();
      await $.pump(const Duration(seconds: 3));
    });
    await path.step('CF', 'กรอกราคา = ราคาปัจจุบัน + ขั้นต่ำ แล้วยืนยัน', () async {
      final field = $(Dialog).$(TextField);
      await field.waitUntilVisible(timeout: _wait);
      await field.enterText('$amount');
      await $(Dialog).$('ยืนยัน').tap();
      await $(ElevatedButton).$('ยืนยันการประมูล').waitUntilVisible(timeout: _wait);
    });
    await path.step('POST', 'ส่งราคาไป cm-api (ผู้เสนอมาจาก token)', () async {
      await $(ElevatedButton).$('ยืนยันการประมูล').tap();
      await $.pump(const Duration(seconds: 4));
      final after = await CmApi.call('GET', '/biddee/auctions/$_auctionId') as Map;
      expect(after['current_price'], amount, reason: 'ราคาบนเซิร์ฟเวอร์ต้องเป็นราคาที่เสนอ');
      expect((after['mine'] as Map?)?['best_bid'], amount);
    });
    await path.step('OK', 'ป๊อปอัป ลงประมูลสำเร็จ ขึ้นบนจอ', () async {
      expect($(RegExp('ลงประมูลสำเร็จ')).exists, isTrue);
    });
  });
}
