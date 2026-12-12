// ป๊อปอัปยืนยันลบบัญชี: ถามยืนยันอย่างเดียว ไม่อธิบายวิธีที่ระบบทำ และไม่อ้างว่าลบถาวร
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

  testWidgets('ถามยืนยันอย่างเดียว ไม่อ้างว่าลบถาวร', (tester) async {
    await open(tester, () {});
    expect(find.text(DeleteAccountConfirmDialog.title), findsOneWidget);
    expect(find.text('คุณแน่ใจหรือไม่ว่าต้องการลบบัญชีของคุณ?'), findsOneWidget);
    expect(find.textContaining('ถาวร'), findsNothing);
    expect(find.textContaining('กู้คืน'), findsNothing);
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
