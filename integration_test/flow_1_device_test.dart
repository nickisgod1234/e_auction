// flow test ขั้น 1 บนเครื่องจริง (patrol): ตรวจกล่องที่ test ในเครื่องจำลองไม่ได้
// ป๊อปอัปของระบบ (POP) และการเปิดหน้า Settings (SET) ของจริง
//
// ต้องเริ่มจากแอปที่ยังไม่เคยถามสิทธิ์ (tool/flow_test.sh ถอนแอปออกก่อนรันให้)
// login ด้วย support/test_login.dart: ทาง cm-api ใช้เบอร์ + PIN ทดสอบ · ทางเดิมใช้เบอร์ทดลอง 0001112345 ที่แอปจัดการเองในเครื่อง
// เส้นทางเดียว เพราะสิทธิ์ของ iOS ล้างระหว่าง test ไม่ได้

import 'dart:io';

import 'package:e_auction/main.dart' as app;
import 'package:e_auction/core/token_store.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:patrol/patrol.dart';

import '../test/flows/flow_harness.dart';
import 'support/test_login.dart';

const _sheetTitle = 'เปิดการแจ้งเตือนไหม';
const _bannerText = 'การแจ้งเตือนปิดอยู่ อาจพลาดเตือนใกล้ปิดประมูล';
const _wait = Duration(seconds: 20);

void main() {
  patrolTest('ขั้น 1 · D1 เปิดแอป → login → หน้าอธิบาย → ป๊อปอัปจริง → ไม่อนุญาต → แถบเตือน → Settings',
      // หน้าแรกมีตัววิ่งข้อความ รอนิ่งไม่มีวันจบ จึงให้ patrol รอแบบไม่ล้มเมื่อหมดเวลา
      config: const PatrolTesterConfig(settlePolicy: SettlePolicy.trySettle),
      ($) async {
    final path = FlowPath(1, 'D1',
        'บนเครื่อง: เปิดแอป → login → หน้าอธิบาย → ป๊อปอัปจริง → ไม่อนุญาต → แถบเตือน → Settings');

    await path.step('A', 'เปิดแอปจริงได้ ไม่ crash', () async {
      // token ทาง cm-api อยู่ใน keychain ของ iOS ซึ่งไม่หายตอนถอนแอป ล้างก่อนให้เริ่มที่หน้า login
      await TokenStore.instance.clear();
      app.main();
      await $.pump(const Duration(seconds: 3));
    });
    await path.step('M', 'main() จริงไม่ขอสิทธิ์ตอนเปิดแอป', () async {
      expect(await $.native.isPermissionDialogVisible(timeout: const Duration(seconds: 3)), isFalse);
    });
    await path.step('UV', 'ถามเวอร์ชันแอปแล้วไม่บังคับอัปเดต (dev ไม่ได้ตั้งขั้นต่ำ · ทางเดิมไม่ถาม)', () async {
      await $.pump(const Duration(seconds: 2));
      expect($('กรุณาอัปเดตแอป').exists, isFalse);
    });
    await path.step('L', 'หน้า login ขึ้น (ทาง cm-api = หน้าเบอร์ + PIN · ทางเดิม = ปุ่มล็อกอินด้วยเบอร์โทร)', () async {
      await waitLoginScreen($, timeout: _wait);
    });
    await path.step('H', 'login บัญชีทดสอบแล้วเข้าหน้าแรก', () async {
      // แผ่นอธิบายการแจ้งเตือนต้องยังอยู่ ให้กล่อง E ตรวจ
      await loginTestAccount($, timeout: _wait, dismissNotificationSheet: false);
    });
    await path.step('E', 'หน้าอธิบายขึ้นหลังเข้าหน้าแรก', () async {
      await $(_sheetTitle).waitUntilVisible(timeout: _wait);
    });
    await path.step('POP', 'กดเปิดแจ้งเตือนแล้วป๊อปอัปของระบบขึ้นจริง', () async {
      await $('เปิดแจ้งเตือน').tap();
      expect(await $.native.isPermissionDialogVisible(timeout: const Duration(seconds: 10)), isTrue);
    });
    await path.step('NO', 'กดไม่อนุญาตแล้วแถบเตือนขึ้นบนหน้าแรก', () async {
      await $.native.denyPermission();
      await $(_bannerText).waitUntilVisible(timeout: _wait);
    });
    await path.step('SET', 'กดปุ่ม "เปิด" แล้วหน้า Settings ของเครื่องขึ้น แล้วกลับมาที่แอปได้', () async {
      await $('เปิด').tap();
      // ตอนอยู่ใน Settings แอปถูกพักไว้ ห้าม pump ฝั่ง Flutter ให้ถามหน้าจอผ่าน native แทน
      if (Platform.isIOS) {
        await $.native.waitUntilVisible(Selector(text: 'Settings'),
            appId: 'com.apple.Preferences', timeout: _wait);
      } else {
        await $.native.waitUntilVisible(Selector(textContains: 'BidDee'),
            appId: 'com.android.settings', timeout: _wait);
      }
      await $.native.openApp();
      await $(_bannerText).waitUntilVisible(timeout: _wait);
    }, note: 'iOS sim เปิดได้แค่หน้าแรกของ Settings (ข้อจำกัดของ simulator) · Android ตรวจว่าเป็นหน้าของ BidDee');
  });
}
