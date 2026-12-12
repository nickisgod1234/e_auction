// flow test ขั้น 7 บนเครื่องจริง (patrol): แท็บบริการโหลดช่างจาก cm-api จริง (dev)
// ไม่สมัคร/ไม่แชทจริง ตรวจแค่ว่าเปิดหน้าและโหลดรายการได้โดยไม่มี error
// ต้องรันด้วย --dart-define=CM_API_BASE=... (login บัญชีทดสอบผ่าน cm-api dev)

import 'package:e_auction/core/cm_api.dart';
import 'package:e_auction/core/token_store.dart';
import 'package:e_auction/main.dart' as app;
import 'package:e_auction/views/first_page/service_page/service_products_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:patrol/patrol.dart';

import '../test/flows/flow_harness.dart';
import 'support/test_login.dart';

const _wait = Duration(seconds: 20);

void main() {
  patrolTest('ขั้น 7 · D7 บนเครื่อง: แท็บบริการโหลดช่างจาก cm-api',
      config: const PatrolTesterConfig(settlePolicy: SettlePolicy.trySettle), ($) async {
    final path = FlowPath(7, 'D7', 'บนเครื่อง: แท็บบริการโหลดช่างจาก cm-api');

    await path.step('A', 'login บัญชีทดสอบ แล้วแตะแท็บ บริการ', () async {
      expect(CmApi.enabled, isTrue, reason: 'ต้องรันด้วย --dart-define=CM_API_BASE');
      await TokenStore.instance.clear();
      final testOnError = FlutterError.onError;
      app.main();
      await $.pump(const Duration(seconds: 3));
      FlutterError.onError = testOnError;
      await loginTestAccount($, timeout: _wait);
      await $('บริการ').last.tap();
      await $(ServiceProductsPage).waitUntilVisible(timeout: _wait);
      // บริการเป็นแท็บในหน้าแรก แถบล่างยังอยู่
      expect(find.byType(BottomNavigationBar), findsOneWidget);
    });
    await path.step('L', 'โหลดรายชื่อช่างจาก cm-api เสร็จ ไม่มีข้อความเชื่อมต่อไม่ได้', () async {
      await $.pump(const Duration(seconds: 5));
      expect($(RegExp('เชื่อมต่อ.*ไม่ได้|ตอบช้า|ผิดพลาด')).exists, isFalse);
    });
  });
}
