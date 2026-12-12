import 'package:flutter/material.dart';

import 'package:e_auction/core/legal_links.dart';
import 'package:e_auction/theme/bid_palette.dart';

/// ป๊อปอัปยืนยันลบบัญชี (หน้าตั้งค่า)
///
/// ข้อความต้องตรงกับสิ่งที่เซิร์ฟเวอร์ทำจริง: ปิดบัญชี ออกจากระบบทุกเครื่อง ลบ PIN และรูปโปรไฟล์
/// ไม่ใช่ลบข้อมูลทั้งหมดถาวร (รายละเอียดอยู่ในหน้า /legal/delete-account ของ cm-api)
class DeleteAccountConfirmDialog extends StatelessWidget {
  const DeleteAccountConfirmDialog({super.key, required this.onConfirm});

  /// กดยืนยันลบบัญชี (ปิดป๊อปอัปให้แล้วก่อนเรียก)
  final VoidCallback onConfirm;

  static const String title = 'ยืนยันการลบบัญชี';
  static const String body = 'เมื่อลบบัญชี ระบบจะออกจากระบบทุกเครื่อง ลบ PIN และรูปโปรไฟล์ '
      'และคุณจะเข้าสู่ระบบด้วยบัญชีนี้ไม่ได้อีก\n\n'
      'ข้อมูลบางส่วน เช่น ประวัติการประมูลและผลประมูล ต้องเก็บต่อตามกฎหมาย';

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text(title),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(body),
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton(
              key: const ValueKey('delete-account-detail'),
              style: TextButton.styleFrom(padding: EdgeInsets.zero),
              onPressed: () => LegalLinks.open(context, LegalLinks.deleteAccount),
              child: Text('อ่านรายละเอียด: ${LegalLinks.labels[LegalLinks.deleteAccount]}'),
            ),
          ),
        ],
      ),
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
