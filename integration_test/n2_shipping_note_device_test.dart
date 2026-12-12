// N2 บนเครื่องจริง (patrol): หน้าลงขายบอกผู้ขายว่า "ราคาสินค้าไม่รวมค่าขนส่ง" ใต้ช่องราคาเริ่มต้น
// ต้องรันด้วย --dart-define=CM_API_BASE=... (login บัญชีทดสอบผ่าน cm-api dev)
// เปิดหน้าลงขายอย่างเดียว ไม่กรอกและไม่กดลงขาย · ค้างหน้าจอไว้ 25 วินาทีให้จับภาพจากนอกแอป

import 'package:e_auction/core/cm_api.dart';
import 'package:e_auction/core/token_store.dart';
import 'package:e_auction/main.dart' as app;
import 'package:e_auction/views/first_page/add_auction_page/add_auction_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:patrol/patrol.dart';

import '../test/flows/flow_harness.dart';
import 'support/test_login.dart';

const _wait = Duration(seconds: 20);

void main() {
  patrolTest('ขั้น 6 · D6N บนเครื่อง: หน้าลงขายบอกว่าราคาไม่รวมค่าขนส่ง',
      config: const PatrolTesterConfig(settlePolicy: SettlePolicy.trySettle), ($) async {
    final path = FlowPath(6, 'D6N', 'บนเครื่อง: หน้าลงขายบอกว่าราคาไม่รวมค่าขนส่ง (N2)');

    await path.step('S', 'login บัญชีทดสอบผ่าน cm-api จริง แล้วเปิดหน้าลงขาย', () async {
      expect(CmApi.enabled, isTrue, reason: 'ต้องรันด้วย --dart-define=CM_API_BASE');
      await TokenStore.instance.clear();
      final testOnError = FlutterError.onError;
      app.main();
      await $.pump(const Duration(seconds: 3));
      FlutterError.onError = testOnError;
      await loginTestAccount($, timeout: _wait);
      app.navigatorKey.currentState!.push(MaterialPageRoute(builder: (_) => const AddAuctionPage()));
      await $('ข้อมูลราคา').waitUntilExists(timeout: _wait);
    });

    await path.step('TY', 'ฟอร์มราคา: ใต้ช่องราคาเริ่มต้นมีแถบ ราคาสินค้าไม่รวมค่าขนส่ง', () async {
      final note = $(const ValueKey('shipping_not_included_note'));
      await note.scrollTo();
      await $.pump(const Duration(seconds: 1));
      // เลื่อนให้แถบอยู่กลางจอ เห็นช่องราคาด้านบนด้วยในภาพ
      await Scrollable.ensureVisible(note.evaluate().first, alignment: 0.5);
      await $.pump(const Duration(seconds: 1));
      expect(note.visible, isTrue);
      expect(find.textContaining('ราคาสินค้าไม่รวมค่าขนส่ง', findRichText: true), findsOneWidget);
      // ค้างไว้ให้จับภาพหน้าจอจากนอกแอป
      debugPrint('N2_READY');
      await $.pump(const Duration(seconds: 25));
    });
  });
}
