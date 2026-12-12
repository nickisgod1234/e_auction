// DA1 ป๊อปอัปยืนยันลบบัญชีบนเครื่องจริง (patrol) · ไม่ login ไม่ยิงเซิร์ฟเวอร์ ไม่ลบบัญชีจริง
// - ข้อความบอกสิ่งที่เกิดจริง (ปิดบัญชี ออกจากระบบทุกเครื่อง) ไม่อ้างว่าลบถาวร
// - ปุ่ม "อ่านรายละเอียด" เปิดหน้า /legal/delete-account ในเบราว์เซอร์ของเครื่อง (กลับเข้าแอปได้)
// - ยกเลิก = ไม่เรียกลบ · ลบบัญชี = เรียกลบ 1 ครั้ง (ตัวลบเป็นของจำลอง)

import 'dart:io';

import 'package:e_auction/views/first_page/setting_page/delete_account_dialog.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:patrol/patrol.dart';

import '../test/flows/flow_harness.dart';

void main() {
  patrolTest('DA1 ป๊อปอัปลบบัญชี: ข้อความตรงกับที่ระบบทำ + ลิงก์รายละเอียด',
      config: const PatrolTesterConfig(settlePolicy: SettlePolicy.trySettle), ($) async {
    var called = 0;
    await $.pumpWidgetAndSettle(MaterialApp(
      home: Builder(
        builder: (context) => Scaffold(
          body: Center(
            child: TextButton(
              key: const ValueKey('da1-open'),
              onPressed: () => showDialog(
                context: context,
                builder: (_) => DeleteAccountConfirmDialog(onConfirm: () => called++),
              ),
              child: const Text('เปิดป๊อปอัปลบบัญชี'),
            ),
          ),
        ),
      ),
    ));

    final path = FlowPath(9, 'DA1', 'บนเครื่อง: ป๊อปอัปลบบัญชี ข้อความตรงกับที่ระบบทำ + ลิงก์รายละเอียด (ไม่ลบจริง)');
    await path.step('DT', 'เปิดป๊อปอัป → บอกว่าออกจากระบบทุกเครื่อง ไม่อ้างว่าลบถาวร', () async {
      await $(const ValueKey('da1-open')).tap();
      await $(DeleteAccountConfirmDialog.title).waitUntilVisible();
      expect(find.textContaining('ออกจากระบบทุกเครื่อง'), findsOneWidget);
      expect(find.textContaining('ถาวร'), findsNothing);
    });
    await path.step('CA', 'กดยกเลิก → ไม่เรียกลบ', () async {
      await $(const ValueKey('delete-account-cancel')).tap();
      expect(called, 0);
    });
    await path.step('LK', 'กด "อ่านรายละเอียด" → เปิดเบราว์เซอร์ของเครื่อง → กลับเข้าแอป ป๊อปอัปยังอยู่', () async {
      await $(const ValueKey('da1-open')).tap();
      await $(const ValueKey('delete-account-detail')).waitUntilVisible();
      await $(const ValueKey('delete-account-detail')).tap();
      await Future<void>.delayed(const Duration(seconds: 4));
      await $.native.openApp(appId: Platform.isIOS ? 'com.cloudmate.th.eauction' : 'com.cloudmate.th.e_auction');
      await $(DeleteAccountConfirmDialog.title).waitUntilVisible(timeout: const Duration(seconds: 20));
    });
    await path.step('OK', 'กดลบบัญชี → ปิดป๊อปอัปแล้วเรียกลบ 1 ครั้ง (ตัวลบจำลอง)', () async {
      await $(const ValueKey('delete-account-confirm')).tap();
      expect(called, 1);
    });
  });
}
