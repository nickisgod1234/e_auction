// ป๊อปอัปยืนยันลบบัญชี: ข้อความต้องตรงกับที่เซิร์ฟเวอร์ทำจริง (ปิดบัญชี ไม่ใช่ลบถาวร) และมีลิงก์หน้าวิธีขอลบบัญชี
import 'package:e_auction/views/first_page/setting_page/delete_account_dialog.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  Future<void> open(WidgetTester tester, VoidCallback onConfirm) async {
    await tester.pumpWidget(MaterialApp(
      home: Builder(
        builder: (context) => Scaffold(
          body: TextButton(
            onPressed: () => showDialog(
              context: context,
              builder: (_) => DeleteAccountConfirmDialog(onConfirm: onConfirm),
            ),
            child: const Text('เปิด'),
          ),
        ),
      ),
    ));
    await tester.tap(find.text('เปิด'));
    await tester.pumpAndSettle();
  }

  testWidgets('บอกสิ่งที่เกิดจริง ไม่อ้างว่าลบถาวร และมีลิงก์รายละเอียด', (tester) async {
    await open(tester, () {});
    expect(find.text(DeleteAccountConfirmDialog.title), findsOneWidget);
    expect(find.textContaining('ออกจากระบบทุกเครื่อง'), findsOneWidget);
    expect(find.textContaining('ต้องเก็บต่อตามกฎหมาย'), findsOneWidget);
    expect(find.textContaining('ถาวร'), findsNothing);
    expect(find.textContaining('ไม่สามารถกู้คืน'), findsNothing);
    expect(find.byKey(const ValueKey('delete-account-detail')), findsOneWidget);
  });

  testWidgets('ยกเลิก = ไม่ลบ · ลบบัญชี = ปิดป๊อปอัปแล้วเรียกลบ', (tester) async {
    var called = 0;
    await open(tester, () => called++);
    await tester.tap(find.byKey(const ValueKey('delete-account-cancel')));
    await tester.pumpAndSettle();
    expect(called, 0);
    expect(find.byType(DeleteAccountConfirmDialog), findsNothing);

    await tester.tap(find.text('เปิด'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('delete-account-confirm')));
    await tester.pumpAndSettle();
    expect(called, 1);
    expect(find.byType(DeleteAccountConfirmDialog), findsNothing);
  });
}
