// บังคับอัปเดตบนเครื่องจริง (patrol · ทาง cm-api): หลังบ้านตั้งขั้นต่ำสูงกว่าแอป → เปิดแอปแล้วขึ้นหน้าบังคับอัปเดต ย้อนกลับไม่ได้
// ต้องรันกับ cm-api dev พร้อม fixture ที่ตั้งขั้นต่ำ 99.0.0 ไว้ชั่วคราวแล้วคืนค่าเดิม:
//   DEVICE_HOOK=tool/dev_app_version_fixture.sh DEVICE_TEST=integration_test/u1_app_update_device_test.dart tool/flow_test.sh 1 device

import 'package:e_auction/core/cm_api.dart';
import 'package:e_auction/core/token_store.dart';
import 'package:e_auction/main.dart' as app;
import 'package:flutter_test/flutter_test.dart';
import 'package:patrol/patrol.dart';

import '../test/flows/flow_harness.dart';

const _wait = Duration(seconds: 30);

void main() {
  patrolTest('ขั้น 1 · D1U เปิดแอปเวอร์ชันต่ำกว่าขั้นต่ำ → หน้าบังคับอัปเดต ปิดไม่ได้',
      config: const PatrolTesterConfig(settlePolicy: SettlePolicy.trySettle), ($) async {
    final path = FlowPath(1, 'D1U', 'บนเครื่อง: เปิดแอป → ถามเวอร์ชัน → ต่ำกว่าขั้นต่ำ → หน้าบังคับอัปเดต');

    await path.step('A', 'เปิดแอปจริงได้ ไม่ crash', () async {
      expect(CmApi.enabled, isTrue, reason: 'ต้องรันกับ cm-api (CM_API_BASE)');
      await TokenStore.instance.clear();
      app.main();
      await $.pump(const Duration(seconds: 3));
    });
    await path.step('M', 'main() จริงไม่ขอสิทธิ์ตอนเปิดแอป', () async {
      expect(await $.native.isPermissionDialogVisible(timeout: const Duration(seconds: 3)), isFalse);
    });
    await path.step('UV', 'ถาม GET /core/app-version จาก cm-api dev', () async {
      await $('กรุณาอัปเดตแอป').waitUntilVisible(timeout: _wait);
    });
    await path.step('FU', 'หน้าบังคับอัปเดตภาษาไทย มีปุ่มไปสโตร์ ออกจากแอปแล้วเปิดกลับยังอยู่', () async {
      expect($('ไปที่สโตร์เพื่ออัปเดต').exists, isTrue);
      expect($('หน้าแรก').exists, isFalse);
      // ปุ่มย้อนกลับ: flow test P6 ตรวจว่าไม่หลุดเข้าหน้าอื่น · บน Android 16 (target 36 · predictive back) ย้อนกลับที่หน้าแรกสุด
      // ระบบพาแอปไปเบื้องหลังตามปกติ ซึ่ง patrol ต่อแอปไม่ได้ระหว่างนั้น จึงตรวจด้วยการออกไปหน้าแรกของเครื่องแล้วเปิดกลับแทน
      expect($('กรุณาอัปเดตแอป').exists, isTrue);
      // กลับเข้าแอปหลังสลับไปหน้าแรกของเครื่อง ก็ยังอยู่หน้าเดิม
      await $.native.pressHome();
      await $.native.openApp();
      await $.pump(const Duration(seconds: 2));
      expect($('กรุณาอัปเดตแอป').exists, isTrue);
    });
  });
}
