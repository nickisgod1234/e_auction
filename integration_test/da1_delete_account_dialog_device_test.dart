// DA1 ป๊อปอัปยืนยันลบบัญชีบนเครื่องจริง (patrol) · ไม่ login ไม่ยิงเซิร์ฟเวอร์ ไม่ลบบัญชีจริง
// - ถามยืนยันอย่างเดียว ไม่อ้างว่าลบถาวร
// - ยกเลิก = ไม่เรียกลบ · ลบบัญชี = เรียกลบ 1 ครั้ง (ตัวลบเป็นของจำลอง)

import 'package:e_auction/views/first_page/setting_page/delete_account_dialog.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:patrol/patrol.dart';

import '../test/flows/flow_harness.dart';

void main() {
  patrolTest('DA1 ป๊อปอัปลบบัญชี: ถามยืนยันอย่างเดียว',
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

    final path = FlowPath(9, 'DA1', 'บนเครื่อง: ป๊อปอัปลบบัญชี ถามยืนยันอย่างเดียว (ไม่ลบจริง)');
    await path.step('DT', 'เปิดป๊อปอัป → "คุณแน่ใจหรือไม่ว่าต้องการลบบัญชีของคุณ?" ไม่อ้างว่าลบถาวร', () async {
      await $(const ValueKey('da1-open')).tap();
      await $(DeleteAccountConfirmDialog.title).waitUntilVisible();
      expect(find.text(DeleteAccountConfirmDialog.body), findsOneWidget);
      expect(find.textContaining('ถาวร'), findsNothing);
    });
    await path.step('CA', 'กดยกเลิก → ไม่เรียกลบ', () async {
      await $(const ValueKey('delete-account-cancel')).tap();
      expect(called, 0);
    });
    await path.step('OK', 'เปิดอีกครั้ง → กดลบบัญชี → ปิดป๊อปอัปแล้วเรียกลบ 1 ครั้ง (ตัวลบจำลอง)', () async {
      await $(const ValueKey('da1-open')).tap();
      await $(DeleteAccountConfirmDialog.title).waitUntilVisible();
      await $(const ValueKey('delete-account-confirm')).tap();
      expect(called, 1);
    });
  });
}
