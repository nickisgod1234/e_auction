import 'package:flutter/material.dart';

import 'package:e_auction/theme/bid_palette.dart';

/// ป๊อปอัปยืนยันลบบัญชี (หน้าตั้งค่า) · ถามยืนยันอย่างเดียว ไม่อธิบายวิธีที่ระบบทำ (ผู้ใช้ตัดสิน 12 ธ.ค. 2026)
class DeleteAccountConfirmDialog extends StatelessWidget {
  const DeleteAccountConfirmDialog({super.key, required this.onConfirm});

  /// กดยืนยันลบบัญชี (ปิดป๊อปอัปให้แล้วก่อนเรียก)
  final VoidCallback onConfirm;

  static const String title = 'ยืนยันการลบบัญชี';
  static const String body = 'คุณแน่ใจหรือไม่ว่าต้องการลบบัญชีของคุณ?';

  /// บรรทัดใต้เมนู "ลบบัญชี" ในหน้าตั้งค่า
  static const String menuSubtitle = 'ลบบัญชีของคุณ';

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text(title),
      content: const Text(body),
      actions: <Widget>[
        TextButton(
          key: const ValueKey('delete-account-cancel'),
          child: const Text('ยกเลิก'),
          onPressed: () => Navigator.of(context).pop(),
        ),
        TextButton(
          key: const ValueKey('delete-account-confirm'),
          style: TextButton.styleFrom(foregroundColor: context.bp.bad),
          child: const Text('ลบบัญชี'),
          onPressed: () {
            Navigator.of(context).pop();
            onConfirm();
          },
        ),
      ],
    );
  }
}
