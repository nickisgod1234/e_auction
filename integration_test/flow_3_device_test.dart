// flow test ขั้น 3 บนเครื่องจริง (patrol): login บัญชีทดสอบผ่าน cm-api จริง → PDPA จากเซิร์ฟเวอร์ → หน้าแรกโหลดรายการ
// ต้องรันด้วย --dart-define=CM_API_BASE=... (tool/flow_test.sh ใส่ให้เมื่อเรียก cm-api ได้)
// รายการประมูลอ่านจาก ERP จริง (อ่านอย่างเดียว) · ความยินยอมบันทึกลง cm-api dev

import 'package:e_auction/core/cm_api.dart';
import 'package:e_auction/core/token_store.dart';
import 'package:e_auction/main.dart' as app;
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:patrol/patrol.dart';

import '../test/flows/flow_harness.dart';
import 'support/test_login.dart';

const _wait = Duration(seconds: 20);

void main() {
  patrolTest('ขั้น 3 · D3 บนเครื่อง: PDPA จาก cm-api แล้วหน้าแรกโหลดรายการประมูล',
      config: const PatrolTesterConfig(settlePolicy: SettlePolicy.trySettle), ($) async {
    final path = FlowPath(3, 'D3', 'บนเครื่อง: PDPA จากเซิร์ฟเวอร์ → หน้าแรกโหลดรายการจริง');

    await path.step('A', 'login บัญชีทดสอบผ่าน cm-api จริงแล้วเข้าหน้าแรก', () async {
      expect(CmApi.enabled, isTrue, reason: 'ต้องรันด้วย --dart-define=CM_API_BASE');
      await TokenStore.instance.clear();
      // main() ผูก FlutterError.onError เข้า Crashlytics · คืนของ test ไว้ ไม่งั้น test ที่ล้มจะค้างไม่จบ
      final testOnError = FlutterError.onError;
      app.main();
      await $.pump(const Duration(seconds: 3));
      FlutterError.onError = testOnError;
      await loginTestAccount($, timeout: _wait, acceptPdpa: false);
    });
    var needs = false;
    await path.step('P', 'ถามเซิร์ฟเวอร์ว่ายอมรับ PDPA แล้วหรือยัง', () async {
      final docs = await CmApi.call('GET', '/core/consents') as List;
      expect(docs.map((d) => d['document']), containsAll(['privacy_policy', 'terms']));
      needs = docs.any((d) => d['document'] != 'marketing' && d['needs_action'] == true);
    });
    await path.step('SAVE', 'ถ้ายังไม่เคย ป๊อปอัปขึ้น กดยอมรับแล้วเซิร์ฟเวอร์บันทึกจริง', () async {
      if (needs) {
        await $('นโยบายความเป็นส่วนตัว (PDPA)').waitUntilVisible(timeout: _wait);
        await $('ยอมรับ').tap();
        await $.pump(const Duration(seconds: 3));
      } else {
        await $.pump(const Duration(seconds: 2));
        expect($('นโยบายความเป็นส่วนตัว (PDPA)').exists, isFalse, reason: 'ยอมรับแล้วต้องไม่ถามซ้ำ');
      }
      final docs = await CmApi.call('GET', '/core/consents') as List;
      for (final d in docs.where((d) => d['document'] != 'marketing')) {
        expect(d['needs_action'], isFalse, reason: '${d['document']} ยังไม่ถูกบันทึก');
      }
    });
    await path.step('L', 'หน้าแรกโหลดรายการจาก ERP จริงเสร็จ (มีแท็บและไม่ค้างหมุน)', () async {
      if ($('เปิดการแจ้งเตือนไหม').exists) await $('ไว้ทีหลัง').tap();
      await $('กำลังประมูล').waitUntilVisible(timeout: _wait);
      for (var i = 0; i < 20 && $(CircularProgressIndicator).exists; i++) {
        await $.pump(const Duration(seconds: 1));
      }
      expect($(CircularProgressIndicator).exists, isFalse);
    });
  });
}
