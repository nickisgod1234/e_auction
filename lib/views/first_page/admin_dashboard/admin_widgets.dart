// ชิ้นส่วนร่วมของหน้าแอดมินในแอป (สมาชิก คูปอง แคมเปญ ตั้งค่าระบบ) · สีจากชุดสีของธีม ใช้ได้ทั้ง 4 ธีม
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';

import 'package:e_auction/core/app_error.dart';
import 'package:e_auction/theme/bid_palette.dart';

/// ป้ายสถานะเล็ก (สีตามความหมาย: ok / warn / bad / muted)
class AdminChip extends StatelessWidget {
  const AdminChip(this.label, {super.key, this.tone = AdminTone.muted});

  final String label;
  final AdminTone tone;

  @override
  Widget build(BuildContext context) {
    final bp = context.bp;
    final color = switch (tone) {
      AdminTone.ok => bp.ok,
      AdminTone.warn => bp.warn,
      AdminTone.bad => bp.bad,
      AdminTone.primary => bp.primary,
      AdminTone.muted => bp.muted,
    };
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(color: color.withValues(alpha: .12), borderRadius: BorderRadius.circular(10)),
      child: Text(label, style: TextStyle(fontSize: 12, color: color, fontWeight: FontWeight.w600)),
    );
  }
}

enum AdminTone { ok, warn, bad, primary, muted }

/// สถานะว่าง / ผิดพลาด + ปุ่มลองใหม่ (ใช้ใน ListView เพื่อให้ดึงลงรีเฟรชได้)
class AdminMessage extends StatelessWidget {
  const AdminMessage({super.key, required this.icon, required this.text, this.onRetry});

  /// สร้างจาก error: ข้อความไทยจาก [AppError]
  factory AdminMessage.error(Object error, {VoidCallback? onRetry}) =>
      AdminMessage(icon: Icons.cloud_off, text: AppError.from(error).message, onRetry: onRetry);

  final IconData icon;
  final String text;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) {
    final bp = context.bp;
    return ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.all(24),
      children: [
        const SizedBox(height: 80),
        Icon(icon, size: 56, color: bp.faint),
        const SizedBox(height: 12),
        Text(text, textAlign: TextAlign.center, style: TextStyle(color: bp.muted, fontSize: 15)),
        if (onRetry != null) ...[
          const SizedBox(height: 12),
          Center(child: ElevatedButton(onPressed: onRetry, child: const Text('ลองใหม่'))),
        ],
      ],
    );
  }
}

/// ช่องค้นหาด้านบนรายการ (กด Enter = ค้น)
class AdminSearchField extends StatelessWidget {
  const AdminSearchField({super.key, required this.controller, required this.hint, required this.onSubmit});

  final TextEditingController controller;
  final String hint;
  final ValueChanged<String> onSubmit;

  @override
  Widget build(BuildContext context) {
    return TextField(
      controller: controller,
      textInputAction: TextInputAction.search,
      onSubmitted: onSubmit,
      decoration: InputDecoration(
        hintText: hint,
        prefixIcon: const Icon(Icons.search),
        isDense: true,
        suffixIcon: IconButton(
          tooltip: 'ล้างคำค้น',
          icon: const Icon(Icons.clear),
          onPressed: () {
            controller.clear();
            onSubmit('');
          },
        ),
      ),
    );
  }
}

/// แถบตัวกรองแบบชิป เลื่อนแนวนอนได้ (จอมือถือแคบไม่ล้น)
class AdminFilterBar<T> extends StatelessWidget {
  const AdminFilterBar({super.key, required this.options, required this.value, required this.onChanged, this.keyPrefix});

  /// ค่า → ป้าย (ค่า null = ทั้งหมด)
  final Map<T?, String> options;
  final T? value;
  final ValueChanged<T?> onChanged;

  /// ใส่ = ชิปแต่ละอันมี key `<keyPrefix>-<ค่า>` (ค่า null = `all`) ไว้ให้ device test แตะ
  final String? keyPrefix;

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(children: [
        for (final e in options.entries)
          Padding(
            padding: const EdgeInsets.only(right: 8),
            child: ChoiceChip(
              key: keyPrefix == null ? null : ValueKey('$keyPrefix-${e.key ?? 'all'}'),
              label: Text(e.value),
              selected: value == e.key,
              onSelected: (_) => onChanged(e.key),
            ),
          ),
      ]),
    );
  }
}

/// ถามยืนยันก่อนทำรายการ · [danger] = ปุ่มสีแดง
Future<bool> confirmAdminAction(BuildContext context,
    {required String title, required String message, required String confirm, bool danger = false}) async {
  final ok = await showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      title: Text(title),
      content: Text(message),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('ยกเลิก')),
        TextButton(
          style: danger ? TextButton.styleFrom(foregroundColor: context.bp.bad) : null,
          onPressed: () => Navigator.pop(context, true),
          child: Text(confirm),
        ),
      ],
    ),
  );
  return ok == true;
}

/// ป๊อปอัปกรอกข้อความ 1 ช่อง · คืน null เมื่อยกเลิก · [validator] คืนข้อความผิด หรือ null เมื่อผ่าน
Future<String?> promptAdminText(
  BuildContext context, {
  required String title,
  required String label,
  String? message,
  String confirm = 'ตกลง',
  String initial = '',
  bool digitsOnly = false,
  int? maxLength,
  String? Function(String value)? validator,
}) async {
  final controller = TextEditingController(text: initial);
  String? error;
  final result = await showDialog<String>(
    context: context,
    builder: (context) => StatefulBuilder(
      builder: (context, setLocal) => AlertDialog(
        title: Text(title),
        content: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
          if (message != null) ...[Text(message, style: TextStyle(color: context.bp.muted)), const SizedBox(height: 12)],
          TextField(
            key: const ValueKey('admin-prompt-field'),
            controller: controller,
            autofocus: true,
            maxLength: maxLength,
            keyboardType: digitsOnly ? TextInputType.number : TextInputType.text,
            inputFormatters: digitsOnly ? [FilteringTextInputFormatter.digitsOnly] : null,
            decoration: InputDecoration(labelText: label, errorText: error),
          ),
        ]),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: const Text('ยกเลิก')),
          TextButton(
            onPressed: () {
              final value = controller.text.trim();
              final problem = validator?.call(value);
              if (problem != null) return setLocal(() => error = problem);
              Navigator.pop(context, value);
            },
            child: Text(confirm),
          ),
        ],
      ),
    ),
  );
  return result;
}

/// วันเวลาแบบไทยย่อ "05/12/2026 14:05" · null = "-"
String adminDate(DateTime? d) => d == null ? '-' : DateFormat('dd/MM/yyyy HH:mm').format(d.toLocal());

/// แสดงผลสำเร็จด้านล่างจอ
void showAdminDone(BuildContext context, String text) {
  ScaffoldMessenger.maybeOf(context)
    ?..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(text), backgroundColor: context.bp.ok));
}
