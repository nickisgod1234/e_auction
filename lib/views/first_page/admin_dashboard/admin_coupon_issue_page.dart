// แอดมิน: แจกคูปองให้สมาชิก (กล่อง KI ของ flow ขั้น 6)
// ค้นสมาชิกด้วยชื่อ / เบอร์บางส่วน (3 ตัวขึ้นไป) / อีเมล / เลขสมาชิก ผ่าน GET /biddee/admin/accounts (ตัวเดียวกับเมนูสมาชิก)
// แล้วติ๊กเลือก (สูงสุด 100 คน) → POST /biddee/admin/coupons/{id}/issue · เดิมต้องกรอกเลขบัญชีเอง
import 'package:flutter/material.dart';

import 'package:e_auction/core/app_error.dart';
import 'package:e_auction/services/admin/admin_account_service.dart';
import 'package:e_auction/services/admin/admin_coupon_service.dart';
import 'package:e_auction/theme/bid_palette.dart';
import 'package:e_auction/views/first_page/admin_dashboard/admin_widgets.dart';

/// ผลการแจก (ปิดหน้าแล้วคืนให้หน้ารายการแสดงข้อความ)
typedef CouponIssueResult = ({int issued, int skipped});

class AdminCouponIssuePage extends StatefulWidget {
  const AdminCouponIssuePage({
    super.key,
    required this.coupon,
    this.service = const AdminCouponService(),
    this.accounts = const AdminAccountService(),
  });

  final AdminCoupon coupon;
  final AdminCouponService service;
  final AdminAccountService accounts;

  /// แจกได้ครั้งละไม่เกิน (ตรงกับ maxItems ของ API)
  static const maxPerIssue = 100;

  @override
  State<AdminCouponIssuePage> createState() => _AdminCouponIssuePageState();
}

class _AdminCouponIssuePageState extends State<AdminCouponIssuePage> {
  final _search = TextEditingController();

  /// คนที่เลือกแล้ว (คงไว้ข้ามการค้นหลายรอบ) เรียงตามลำดับที่เลือก
  final _selected = <int, AdminAccount>{};
  List<AdminAccount> _results = [];
  bool _searched = false;
  bool _loading = false;
  bool _sending = false;
  Object? _error;

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  Future<void> _find() async {
    final q = _search.text.trim();
    if (q.isEmpty) {
      setState(() {
        _results = [];
        _searched = false;
        _error = null;
      });
      return;
    }
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      // เฉพาะบัญชีที่ใช้งานอยู่ (ระงับ/ลบแล้ว เซิร์ฟเวอร์ข้ามอยู่แล้ว ไม่ต้องให้เลือก)
      final rows = await widget.accounts.list(q: q, status: 'active');
      if (mounted) {
        setState(() {
          _results = rows;
          _searched = true;
        });
      }
    } catch (error) {
      if (mounted) setState(() => _error = error);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  void _toggle(AdminAccount a) {
    if (!_selected.containsKey(a.id) && _selected.length >= AdminCouponIssuePage.maxPerIssue) {
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text('แจกได้ครั้งละไม่เกิน ${AdminCouponIssuePage.maxPerIssue} คน')));
      return;
    }
    setState(() => _selected.containsKey(a.id) ? _selected.remove(a.id) : _selected[a.id] = a);
  }

  Future<void> _issue() async {
    final ok = await confirmAdminAction(
      context,
      title: 'แจกคูปอง',
      message: '${widget.coupon.name}\nแจกให้ ${_selected.length} คน',
      confirm: 'แจก',
    );
    if (!ok || !mounted) return;
    setState(() => _sending = true);
    try {
      final r = await widget.service.issue(widget.coupon.id, _selected.keys.toList());
      if (mounted) Navigator.pop<CouponIssueResult>(context, r);
    } catch (error) {
      if (mounted) showAppError(context, error);
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  static String _subtitle(AdminAccount a) => [
        'เลขสมาชิก ${a.customerId}',
        if (a.phoneMasked.isNotEmpty) a.phoneMasked,
        if (a.emailMasked.isNotEmpty) a.emailMasked,
      ].join(' · ');

  @override
  Widget build(BuildContext context) {
    final bp = context.bp;
    return Scaffold(
      appBar: AppBar(title: const Text('แจกคูปอง')),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
          child: ElevatedButton(
            key: const ValueKey('coupon-issue-send'),
            onPressed: _selected.isEmpty || _sending ? null : _issue,
            child: _sending
                ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2))
                : Text(_selected.isEmpty ? 'เลือกสมาชิกที่จะแจก' : 'แจกให้ ${_selected.length} คน'),
          ),
        ),
      ),
      body: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(widget.coupon.name,
                maxLines: 2, overflow: TextOverflow.ellipsis, style: TextStyle(color: bp.text, fontWeight: FontWeight.w600)),
            const SizedBox(height: 8),
            KeyedSubtree(
              key: const ValueKey('coupon-issue-search'),
              child: AdminSearchField(
                controller: _search,
                hint: 'ค้นชื่อ เบอร์บางส่วน อีเมล หรือเลขสมาชิก',
                onSubmit: (_) => _find(),
              ),
            ),
            const SizedBox(height: 4),
            Text('เบอร์บางส่วนพิมพ์ 3 ตัวขึ้นไป เช่น 4 ตัวท้าย · แจกได้ครั้งละไม่เกิน ${AdminCouponIssuePage.maxPerIssue} คน',
                style: TextStyle(color: bp.muted, fontSize: 12)),
          ]),
        ),
        if (_selected.isNotEmpty)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 4),
            child: Wrap(spacing: 6, runSpacing: 4, children: [
              for (final a in _selected.values)
                InputChip(
                  key: ValueKey('coupon-issue-chip-${a.id}'),
                  label: Text(a.label, overflow: TextOverflow.ellipsis),
                  onDeleted: () => setState(() => _selected.remove(a.id)),
                  deleteButtonTooltipMessage: 'เอาออก',
                ),
            ]),
          ),
        Divider(height: 1, color: bp.line),
        Expanded(
          child: _loading
              ? const Center(child: CircularProgressIndicator())
              : _error != null
                  ? AdminMessage.error(_error!, onRetry: _find)
                  : !_searched
                      ? const AdminMessage(icon: Icons.person_search_outlined, text: 'ค้นสมาชิกที่จะแจกคูปอง')
                      : _results.isEmpty
                          ? const AdminMessage(icon: Icons.person_off_outlined, text: 'ไม่พบสมาชิกที่ใช้งานอยู่')
                          : ListView.separated(
                              itemCount: _results.length,
                              separatorBuilder: (_, __) => Divider(height: 1, color: bp.line),
                              itemBuilder: (context, i) {
                                final a = _results[i];
                                return CheckboxListTile(
                                  key: ValueKey('coupon-issue-account-${a.id}'),
                                  value: _selected.containsKey(a.id),
                                  onChanged: (_) => _toggle(a),
                                  title: Text(a.label, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(color: bp.text)),
                                  subtitle: Text(_subtitle(a),
                                      maxLines: 2, overflow: TextOverflow.ellipsis, style: TextStyle(color: bp.muted, fontSize: 12)),
                                );
                              },
                            ),
        ),
      ]),
    );
  }
}
