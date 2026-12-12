// ชิ้นส่วนร่วมของหน้าบันทึกระบบ (เมนูแอดมิน → บันทึกระบบ · ทาง cm-api)
// รายการแบ่งหน้าโหลดเพิ่มเมื่อเลื่อนถึงท้าย · ปุ่มเลือกช่วงวันที่ · ป้ายระดับ · ป๊อปอัปข้อความเต็ม
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';

import 'package:e_auction/core/app_error.dart';
import 'package:e_auction/services/admin/admin_log_service.dart';
import 'package:e_auction/theme/bid_palette.dart';
import 'package:e_auction/views/first_page/admin_dashboard/admin_widgets.dart';

/// รายการแบ่งหน้า: โหลดหน้า 1 ตอนเปิด · ดึงลงรีเฟรช · เลื่อนถึงท้ายโหลดหน้าถัดไปเอง
///
/// เปลี่ยนตัวกรอง = ส่ง key ใหม่ (เช่น `ValueKey(ตัวกรอง)`) ให้เริ่มโหลดใหม่จากหน้า 1
class AdminPagedList<T> extends StatefulWidget {
  const AdminPagedList({
    super.key,
    required this.load,
    required this.itemBuilder,
    required this.emptyText,
    this.leading = const [],
    this.emptyIcon = Icons.inbox_outlined,
  });

  final Future<LogPage<T>> Function(int page) load;
  final Widget Function(BuildContext context, T item) itemBuilder;
  final String emptyText;
  final IconData emptyIcon;

  /// แถวบนสุดของรายการ (เช่น สรุปของรอบนำเข้า) เลื่อนไปพร้อมรายการ
  final List<Widget> leading;

  @override
  State<AdminPagedList<T>> createState() => _AdminPagedListState<T>();
}

class _AdminPagedListState<T> extends State<AdminPagedList<T>> {
  final List<T> _rows = [];
  int _page = 0;
  bool _hasMore = false;
  bool _loading = true;
  bool _loadingMore = false;
  Object? _error;
  Object? _moreError;

  /// รอบการโหลด · รีเฟรชแล้วผลของหน้าถัดไปที่ค้างจากรอบก่อนต้องทิ้ง (กันแถวซ้ำ/หน้าเพี้ยน)
  int _generation = 0;

  @override
  void initState() {
    super.initState();
    _reload();
  }

  Future<void> _reload() async {
    final gen = ++_generation;
    setState(() {
      _loading = _rows.isEmpty;
      _loadingMore = false;
      _error = null;
      _moreError = null;
    });
    try {
      final p = await widget.load(1);
      if (!mounted || gen != _generation) return;
      setState(() {
        _rows
          ..clear()
          ..addAll(p.items);
        _page = 1;
        _hasMore = p.hasMore;
      });
    } catch (error) {
      if (!mounted || gen != _generation) return;
      setState(() {
        _error = error;
        _rows.clear();
        _hasMore = false;
      });
    } finally {
      if (mounted && gen == _generation) setState(() => _loading = false);
    }
  }

  Future<void> _loadMore() async {
    if (_loadingMore || !_hasMore || _moreError != null) return;
    final gen = _generation;
    setState(() => _loadingMore = true);
    try {
      final p = await widget.load(_page + 1);
      if (!mounted || gen != _generation) return;
      setState(() {
        _rows.addAll(p.items);
        _page = p.page;
        _hasMore = p.hasMore && p.items.isNotEmpty;
      });
    } catch (error) {
      if (mounted && gen == _generation) setState(() => _moreError = error);
    } finally {
      if (mounted && gen == _generation) setState(() => _loadingMore = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) return const Center(child: CircularProgressIndicator());
    return RefreshIndicator(
      onRefresh: _reload,
      child: _error != null
          ? AdminMessage.error(_error!, onRetry: _reload)
          : _rows.isEmpty && widget.leading.isEmpty
              ? AdminMessage(icon: widget.emptyIcon, text: widget.emptyText)
              : ListView.builder(
                  physics: const AlwaysScrollableScrollPhysics(),
                  padding: const EdgeInsets.only(bottom: 24),
                  itemCount: widget.leading.length + (_rows.isEmpty ? 1 : _rows.length) + (_hasMore ? 1 : 0),
                  itemBuilder: (context, i) {
                    if (i < widget.leading.length) return widget.leading[i];
                    final r = i - widget.leading.length;
                    if (_rows.isEmpty && r == 0) {
                      return Padding(
                        padding: const EdgeInsets.all(32),
                        child: Text(widget.emptyText, textAlign: TextAlign.center, style: TextStyle(color: context.bp.muted)),
                      );
                    }
                    if (r < _rows.length) return widget.itemBuilder(context, _rows[r]);
                    return _footer();
                  },
                ),
    );
  }

  /// ท้ายรายการ: กำลังโหลดเพิ่ม หรือ ปุ่มลองโหลดเพิ่มเมื่อหน้าถัดไปล้ม
  Widget _footer() {
    if (_moreError != null) {
      return Padding(
        key: const ValueKey('log-load-more-retry'),
        padding: const EdgeInsets.all(16),
        child: Column(children: [
          Text(AppError.from(_moreError!).message, textAlign: TextAlign.center, style: TextStyle(color: context.bp.muted)),
          TextButton(
            onPressed: () {
              setState(() => _moreError = null);
              _loadMore();
            },
            child: const Text('ลองโหลดเพิ่ม'),
          ),
        ]),
      );
    }
    // แถวนี้ถูกวาดเมื่อเลื่อนถึงท้าย → โหลดหน้าถัดไป
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _loadMore();
    });
    return Padding(
      key: const ValueKey('log-load-more'),
      padding: const EdgeInsets.symmetric(horizontal: 32, vertical: 16),
      child: Column(children: [
        const LinearProgressIndicator(minHeight: 2),
        const SizedBox(height: 6),
        Text('กำลังโหลดเพิ่ม…', style: TextStyle(fontSize: 12, color: context.bp.muted)),
      ]),
    );
  }
}

/// ปุ่มเลือกช่วงวันที่ (ตามวันในเครื่อง = เวลาไทย) · แตะ × ล้าง
class LogDateRangeButton extends StatelessWidget {
  const LogDateRangeButton({super.key, required this.range, required this.onChanged});

  final DateTimeRange? range;
  final ValueChanged<DateTimeRange?> onChanged;

  @override
  Widget build(BuildContext context) {
    final f = DateFormat('dd/MM/yy');
    final label = range == null ? 'ทุกวัน' : '${f.format(range!.start)} – ${f.format(range!.end)}';
    return InputChip(
      key: const ValueKey('log-date-range'),
      avatar: const Icon(Icons.date_range, size: 18),
      label: Text(label),
      onPressed: () async {
        final now = DateTime.now();
        final picked = await showDateRangePicker(
          context: context,
          firstDate: DateTime(now.year - 2),
          lastDate: DateTime(now.year, now.month, now.day),
          initialDateRange: range,
          helpText: 'เลือกช่วงวันที่',
        );
        if (picked != null) onChanged(picked);
      },
      onDeleted: range == null ? null : () => onChanged(null),
      deleteButtonTooltipMessage: 'ล้างช่วงวันที่',
    );
  }
}

/// สีของระดับ log
AdminTone logLevelTone(String? level) => switch (level) {
      'fatal' || 'error' || 'critical' || 'alert' || 'emergency' => AdminTone.bad,
      'warning' => AdminTone.warn,
      _ => AdminTone.muted,
    };

/// JSON จัดย่อหน้า (ใช้แสดง meta / context / detail)
String prettyJson(Object? value) {
  if (value == null) return '-';
  try {
    return const JsonEncoder.withIndent('  ').convert(value);
  } catch (_) {
    return '$value';
  }
}

/// ข้อความยาวแบบเลือก/คัดลอกได้ ตัวอักษรความกว้างคงที่
class LogMonoText extends StatelessWidget {
  const LogMonoText(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) {
    final bp = context.bp;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(color: bp.line.withValues(alpha: .35), borderRadius: BorderRadius.circular(8)),
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: SelectableText(text, style: TextStyle(fontFamily: 'monospace', fontSize: 12, color: bp.text, height: 1.35)),
      ),
    );
  }
}

/// ป๊อปอัปแสดงข้อความเต็ม พร้อมปุ่มคัดลอก
Future<void> showLogText(BuildContext context, {required String title, required String text}) => showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(title),
        content: SizedBox(width: double.maxFinite, child: SingleChildScrollView(child: LogMonoText(text))),
        actions: [
          TextButton(
            onPressed: () {
              Clipboard.setData(ClipboardData(text: text));
              showAdminDone(context, 'คัดลอกแล้ว');
            },
            child: const Text('คัดลอก'),
          ),
          TextButton(key: const ValueKey('log-text-close'), onPressed: () => Navigator.pop(context), child: const Text('ปิด')),
        ],
      ),
    );
