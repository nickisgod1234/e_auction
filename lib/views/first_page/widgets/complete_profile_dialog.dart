// ฟอร์มกรอกชื่อ-นามสกุลก่อนเสนอราคา/จอง/ลงขาย (ทาง cm-api · เซิร์ฟเวอร์ตอบ 403 PROFILE_INCOMPLETE เมื่อยังไม่มีชื่อ)
// สมัครด้วย OTP ไม่บังคับกรอกชื่อ แต่ผู้ขายต้องติดต่อผู้ชนะได้ จึงถามตอนจะร่วมประมูลครั้งแรก
import 'package:flutter/material.dart';

import '../../../core/app_error.dart';
import '../../../services/auth_service/cm_auth_service.dart';

/// เปิดฟอร์มกรอกชื่อ · คืน true เมื่อบันทึกสำเร็จ (โปรไฟล์ครบแล้ว ทำต่อได้)
Future<bool> showCompleteProfileDialog(BuildContext context, {String action = 'ร่วมประมูล'}) async {
  final saved = await showDialog<bool>(
    context: context,
    barrierDismissible: false,
    builder: (_) => _CompleteProfileDialog(action: action),
  );
  return saved == true;
}

class _CompleteProfileDialog extends StatefulWidget {
  const _CompleteProfileDialog({required this.action});

  final String action;

  @override
  State<_CompleteProfileDialog> createState() => _CompleteProfileDialogState();
}

class _CompleteProfileDialogState extends State<_CompleteProfileDialog> {
  final _first = TextEditingController();
  final _last = TextEditingController();
  bool _saving = false;
  String? _error;

  @override
  void dispose() {
    _first.dispose();
    _last.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (_first.text.trim().isEmpty) {
      setState(() => _error = 'กรุณากรอกชื่อ');
      return;
    }
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await const CmAuthService().saveName(_first.text, _last.text);
      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _saving = false;
        _error = AppError.from(e).message;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      key: const Key('complete-profile-dialog'),
      title: Text('กรอกชื่อก่อน${widget.action}'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('ผู้ขายต้องติดต่อผู้ชนะได้ กรุณากรอกชื่อ-นามสกุลจริง (กรอกครั้งเดียว)'),
            const SizedBox(height: 12),
            TextField(
              key: const Key('profile-first-name'),
              controller: _first,
              enabled: !_saving,
              textInputAction: TextInputAction.next,
              decoration: const InputDecoration(labelText: 'ชื่อ *', border: OutlineInputBorder()),
            ),
            const SizedBox(height: 10),
            TextField(
              key: const Key('profile-last-name'),
              controller: _last,
              enabled: !_saving,
              onSubmitted: (_) => _save(),
              decoration: const InputDecoration(labelText: 'นามสกุล', border: OutlineInputBorder()),
            ),
            if (_error != null) ...[
              const SizedBox(height: 10),
              Text(_error!, style: TextStyle(color: Theme.of(context).colorScheme.error)),
            ],
          ],
        ),
      ),
      actions: [
        TextButton(onPressed: _saving ? null : () => Navigator.pop(context, false), child: const Text('ยกเลิก')),
        FilledButton(
          onPressed: _saving ? null : _save,
          child: _saving
              ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
              : const Text('บันทึก'),
        ),
      ],
    );
  }
}
