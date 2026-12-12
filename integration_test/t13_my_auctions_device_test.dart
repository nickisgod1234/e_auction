// T13 บนเครื่องจริง (patrol): ประมูลของฉันบอกสถานะจริง (กำลังชนะ / ถูกแซง) ไม่ใช่ "กำลังประมูล" ทุกแถว
// ต้องรันด้วย --dart-define=CM_API_BASE=... (บัญชีทดสอบมีราคาที่เสนอไว้ในฐาน dev)
// อ่านอย่างเดียว ไม่เสนอราคา · ตรวจอันดับ (my.rank) และแท็บชนะ (my.won) ทาง cm-api ด้วย (30 พ.ย. 2026)

import 'package:e_auction/core/cm_api.dart';
import 'package:e_auction/core/token_store.dart';
import 'package:e_auction/main.dart' as app;
import 'package:e_auction/views/first_page/auction_page/my_auctions_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:patrol/patrol.dart';

import '../test/flows/flow_harness.dart';
import 'support/test_login.dart';

const _wait = Duration(seconds: 20);

void main() {
  patrolTest('ขั้น 4 · D4M บนเครื่อง: ประมูลของฉันบอกสถานะจริง',
      config: const PatrolTesterConfig(settlePolicy: SettlePolicy.trySettle), ($) async {
    final path = FlowPath(4, 'D4M', 'บนเครื่อง: ประมูลของฉันบอกสถานะจริง (T13)');

    await path.step('A', 'login บัญชีทดสอบผ่าน cm-api จริง', () async {
      expect(CmApi.enabled, isTrue, reason: 'ต้องรันด้วย --dart-define=CM_API_BASE');
      await TokenStore.instance.clear();
      final testOnError = FlutterError.onError;
      app.main();
      await $.pump(const Duration(seconds: 3));
      FlutterError.onError = testOnError;
      await loginTestAccount($, timeout: _wait);
    });

    await path.step('MY', 'เปิดประมูลของฉัน: แถวที่ยังเปิดบอก กำลังชนะ หรือ ถูกแซง', () async {
      app.navigatorKey.currentState!.push(MaterialPageRoute(builder: (_) => const MyAuctionsPage()));
      await $.pump(const Duration(seconds: 2));
      final status = find.byWidgetPredicate((w) => w is Text && (w.data == 'กำลังชนะ' || w.data == 'ถูกแซง'));
      final end = DateTime.now().add(_wait);
      while (status.evaluate().isEmpty && DateTime.now().isBefore(end)) {
        await $.pump(const Duration(milliseconds: 500));
      }
      expect(status, findsWidgets, reason: 'บัญชีทดสอบมีราคาในประมูลที่ยังเปิด (412) ต้องเห็นสถานะจริง');
      expect(find.text('ไม่ทราบสถานะ'), findsNothing);
      // อันดับมากับ /me/bids (my.rank) ไม่เรียก user_bid_ranking ของ ERP เดิม
      final rank = find.byWidgetPredicate((w) => w is Text && RegExp(r'อันดับที่ \d').hasMatch(w.data ?? ''));
      final rankEnd = DateTime.now().add(_wait);
      while (rank.evaluate().isEmpty && DateTime.now().isBefore(rankEnd)) {
        await $.pump(const Duration(milliseconds: 500));
      }
      expect(rank, findsWidgets, reason: 'แถวที่ยังเปิดต้องบอกอันดับเป็นตัวเลข');
    });

    await path.step('WIN', 'แท็บชนะ: ประมูลที่ชนะจาก cm-api (/me/bids แถว won) ไม่เรียก get_all_winners ของ ERP เดิม', () async {
      await $(find.textContaining('ชนะ\n')).tap();
      final won = find.text('ชนะการประมูล');
      final end = DateTime.now().add(_wait);
      while (won.evaluate().isEmpty && DateTime.now().isBefore(end)) {
        await $.pump(const Duration(milliseconds: 500));
      }
      expect(won, findsWidgets, reason: 'บัญชีทดสอบชนะประมูล 416 / 417 บน dev');
      expect(find.textContaining('เชื่อมต่อ'), findsNothing);
    });
  });
}
