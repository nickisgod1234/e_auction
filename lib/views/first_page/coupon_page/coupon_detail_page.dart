import 'package:e_auction/core/app_error.dart';
import 'package:e_auction/theme/bid_palette.dart';
import 'package:e_auction/models/coupon_model.dart';
import 'package:e_auction/services/coupon_service.dart';
import 'package:e_auction/utils/format.dart';
import 'package:e_auction/views/first_page/coupon_page/coupon_card.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';

/// รายละเอียดคูปอง (`GET /coupons/{code}`) และใช้กับประมูลที่ชนะ (ข้อ T6 · ทาง cm-api)
///
/// ใช้คูปอง: เลือกประมูลที่ชนะ/จองได้ → `quote` ดูยอดลด → ยืนยัน → `use`
/// เซิร์ฟเวอร์ตรวจซ้ำทุกข้อ (ชนะจริง ยอดขั้นต่ำ 1 ประมูล 1 ใบ) ทำไม่ได้แสดงข้อความไทยของเซิร์ฟเวอร์
/// ปิดหน้านี้คืน true เมื่อใช้คูปองแล้ว (หน้ารายการโหลดใหม่)
///
/// เปิดจากหน้ารายการส่ง [initial] มาด้วย: แสดงข้อมูลทันที แล้วดึงฉบับล่าสุดจากเซิร์ฟเวอร์เบื้องหลัง
/// (เดิมรอ `GET /coupons/{code}` 2–6 วินาทีทั้งที่หน้ารายการมีข้อมูลชุดเดียวกันอยู่แล้ว · รายงานไล่ใช้แอป)
class CouponDetailPage extends StatefulWidget {
  const CouponDetailPage({super.key, required this.code, this.initial, this.usedAuctionIds = const {}});

  final String code;

  /// คูปองจากหน้ารายการ (ข้อมูลชุดเดียวกับรายละเอียด) · ไม่มี = รอโหลดก่อนแสดง
  final Coupon? initial;

  /// ประมูลที่ใช้คูปองใบอื่นไปแล้ว (ไม่ให้เลือกซ้ำ)
  final Set<String> usedAuctionIds;

  @override
  State<CouponDetailPage> createState() => _CouponDetailPageState();
}

class _CouponDetailPageState extends State<CouponDetailPage> {
  static final _money = NumberFormat('#,##0.##');

  late Coupon? _coupon = widget.initial;
  late bool _loading = widget.initial == null;

  /// กำลังดึงฉบับล่าสุดเบื้องหลัง (มีข้อมูลจากหน้ารายการแสดงอยู่แล้ว)
  bool _refreshing = false;
  bool _busy = false;
  bool _changed = false;
  AppError? _error;

  /// ประมูลที่ชนะ เริ่มโหลดพร้อมรายละเอียดตอนเปิดหน้า (คูปองที่ใช้ได้) แตะ "ใช้กับประมูลที่ชนะ" แล้วไม่ต้องรอเรียงต่อกัน
  Future<List<WonAuction>>? _wonPrefetch;

  @override
  void initState() {
    super.initState();
    _load();
    if (widget.initial?.canUse ?? false) _prefetchWon();
  }

  void _prefetchWon() {
    final f = CouponService.wonAuctions(exclude: widget.usedAuctionIds);
    f.ignore(); // ยังไม่มีคนรอ ถ้าพลาดไปโหลดใหม่ตอนแตะใช้
    _wonPrefetch = f;
  }

  Future<void> _load() async {
    setState(() {
      _error = null;
      if (_coupon == null) {
        _loading = true;
      } else {
        _refreshing = true;
      }
    });
    try {
      final c = await CouponService.detail(widget.code);
      if (!mounted) return;
      setState(() {
        _coupon = c;
        _loading = false;
        _refreshing = false;
      });
      if (c.canUse && _wonPrefetch == null) _prefetchWon();
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _refreshing = false;
        // มีข้อมูลจากหน้ารายการแล้ว: แสดงต่อ (ตอนใช้คูปองเซิร์ฟเวอร์ตรวจสถานะซ้ำอยู่แล้ว)
        if (_coupon == null) _error = AppError.from(e);
      });
    }
  }

  /// ประมูลที่ชนะ: ใช้ผลที่โหลดล่วงหน้าไว้ ถ้าโหลดล่วงหน้าพลาดหรือยังไม่ได้เริ่ม โหลดใหม่ตอนนี้
  Future<List<WonAuction>> _wonAuctions() async {
    final pre = _wonPrefetch;
    _wonPrefetch = null; // ใช้ครั้งเดียว ครั้งต่อไปโหลดใหม่ให้ได้ข้อมูลล่าสุด
    if (pre != null) {
      try {
        return await pre;
      } catch (_) {}
    }
    return CouponService.wonAuctions(exclude: widget.usedAuctionIds);
  }

  /// เลือกประมูลที่ชนะ → quote → ยืนยัน → use
  Future<void> _use() async {
    final coupon = _coupon!;
    setState(() => _busy = true);
    try {
      final won = await _wonAuctions();
      if (!mounted) return;
      setState(() => _busy = false);
      final picked = await _pickAuction(won);
      if (picked == null || !mounted) return;

      setState(() => _busy = true);
      final quote = await CouponService.quote(coupon.code, picked.amount);
      if (!mounted) return;
      setState(() => _busy = false);
      final ok = await _confirm(picked, quote);
      if (ok != true || !mounted) return;

      setState(() => _busy = true);
      final used = await CouponService.use(coupon.code, picked.auctionId);
      if (!mounted) return;
      _changed = true;
      setState(() => _coupon = used);
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text('ใช้คูปองแล้ว ลด ฿${_money.format(used.usedDiscount ?? quote.discount)}')));
    } catch (e) {
      if (mounted) showAppError(context, e);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<WonAuction?> _pickAuction(List<WonAuction> won) {
    return showModalBottomSheet<WonAuction>(
      context: context,
      showDragHandle: true,
      builder: (ctx) => SafeArea(
        child: won.isEmpty
            ? Padding(
                padding: const EdgeInsets.fromLTRB(24, 8, 24, 32),
                child: Column(mainAxisSize: MainAxisSize.min, children: [
                  Icon(Icons.emoji_events_outlined, size: 48, color: context.bp.faint),
                  const SizedBox(height: 8),
                  const Text('ยังไม่มีประมูลที่ชนะ', style: TextStyle(fontSize: 16)),
                  const SizedBox(height: 4),
                  Text('ใช้คูปองได้กับประมูลที่คุณชนะหรือจองได้แล้ว',
                      textAlign: TextAlign.center, style: TextStyle(color: context.bp.muted)),
                ]),
              )
            : Column(mainAxisSize: MainAxisSize.min, children: [
                const Padding(
                  padding: EdgeInsets.only(bottom: 8),
                  child: Text('เลือกประมูลที่จะใช้คูปอง', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600)),
                ),
                Flexible(
                  child: ListView(shrinkWrap: true, children: [
                    for (final w in won)
                      ListTile(
                        key: ValueKey('won-${w.auctionId}'),
                        leading: Icon(Icons.emoji_events, color: context.bp.accent),
                        title: Text(w.title.isEmpty ? 'ประมูล #${w.auctionId}' : w.title,
                            maxLines: 2, overflow: TextOverflow.ellipsis),
                        subtitle: Text('${w.type == 'AS03' ? 'ยอดจองรวม' : 'ราคาที่ชนะ'} ฿${_money.format(w.amount)}'),
                        onTap: () => Navigator.pop(ctx, w),
                      ),
                  ]),
                ),
              ]),
      ),
    );
  }

  Future<bool?> _confirm(WonAuction w, CouponQuote q) {
    Widget row(String label, String value, {bool bold = false, Color? color}) => Padding(
          padding: const EdgeInsets.symmetric(vertical: 3),
          child: Row(children: [
            Text(label),
            const Spacer(),
            Text(value, style: TextStyle(fontWeight: bold ? FontWeight.bold : null, color: color)),
          ]),
        );
    return showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('ยืนยันใช้คูปอง'),
        content: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(w.title.isEmpty ? 'ประมูล #${w.auctionId}' : w.title, maxLines: 2, overflow: TextOverflow.ellipsis),
          const SizedBox(height: 12),
          row('ยอด', '฿${_money.format(q.amount)}'),
          row('ส่วนลด', '-฿${_money.format(q.discount)}', color: context.bp.ok),
          const Divider(),
          row('ยอดสุทธิ', '฿${_money.format(q.total)}', bold: true),
          const SizedBox(height: 8),
          Text('ใช้แล้วยกเลิกไม่ได้ · 1 ประมูลใช้ได้ 1 ใบ', style: TextStyle(fontSize: 12, color: context.bp.muted)),
        ]),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('ยกเลิก')),
          FilledButton(
            key: const ValueKey('coupon-use-confirm'),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('ใช้คูปอง'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) Navigator.pop(context, _changed);
      },
      child: Scaffold(
        backgroundColor: context.bp.bg,
        appBar: AppBar(
          title: const Text('รายละเอียดคูปอง'),
          elevation: 0,
          // ดึงฉบับล่าสุดเบื้องหลังอยู่: แถบบางๆ ใต้แถบหัว ไม่บังข้อมูลที่แสดงอยู่
          bottom: _refreshing
              ? const PreferredSize(preferredSize: Size.fromHeight(2), child: LinearProgressIndicator(minHeight: 2))
              : null,
        ),
        body: _body(),
      ),
    );
  }

  Widget _body() {
    if (_loading) return const Center(child: CircularProgressIndicator());
    if (_error != null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Icon(Icons.wifi_off, size: 64, color: context.bp.faint),
            const SizedBox(height: 12),
            Text('โหลดคูปองไม่สำเร็จ', style: TextStyle(fontSize: 16, color: context.bp.muted)),
            const SizedBox(height: 6),
            Text(_error!.message, textAlign: TextAlign.center, style: TextStyle(color: context.bp.muted)),
            const SizedBox(height: 12),
            TextButton.icon(onPressed: _load, icon: const Icon(Icons.refresh), label: const Text('ลองใหม่')),
          ]),
        ),
      );
    }
    final c = _coupon!;
    return ListView(padding: const EdgeInsets.all(16), children: [
      CouponCard(coupon: c),
      Card(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              const Text('รหัสคูปอง'),
              const Spacer(),
              SelectableText(c.code, style: const TextStyle(fontWeight: FontWeight.bold, letterSpacing: 1.5)),
              IconButton(
                tooltip: 'คัดลอกรหัส',
                icon: const Icon(Icons.copy, size: 18),
                onPressed: () {
                  Clipboard.setData(ClipboardData(text: c.code));
                  ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('คัดลอกรหัสแล้ว')));
                },
              ),
            ]),
            if ((c.description ?? '').trim().isNotEmpty) ...[
              Text(c.description!.trim(), style: TextStyle(color: context.bp.muted)),
              const SizedBox(height: 8),
            ],
            _info('ส่วนลด', couponDiscountText(c)),
            if (c.maxDiscountAmount != null) _info('ลดสูงสุด', Format.formatCurrency(c.maxDiscountAmount)),
            _info('ยอดขั้นต่ำ', (c.minPurchaseAmount ?? 0) > 0 ? Format.formatCurrency(c.minPurchaseAmount) : 'ไม่มี'),
            _info('ได้รับเมื่อ', couponDate(c.createdAt)),
            _info('ใช้ได้ถึง', couponDate(c.expiresAt)),
            _info('สถานะ', c.statusText),
            if (c.isUsed) ...[
              const Divider(),
              _info('ใช้เมื่อ', couponDate(c.usedAt)),
              if (c.usedAuctionId != null) _info('ใช้กับประมูล', '#${c.usedAuctionId}'),
              if (c.usedDiscount != null) _info('ส่วนลดที่ได้', '฿${_money.format(c.usedDiscount)}'),
            ],
          ]),
        ),
      ),
      const SizedBox(height: 16),
      if (c.canUse)
        FilledButton.icon(
          key: const ValueKey('coupon-use-button'),
          onPressed: _busy ? null : _use,
          style: FilledButton.styleFrom(padding: const EdgeInsets.symmetric(vertical: 14)),
          icon: _busy
              ? SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2, color: context.bp.muted))
              : const Icon(Icons.emoji_events),
          label: const Text('ใช้กับประมูลที่ชนะ'),
        ),
    ]);
  }

  Widget _info(String label, String value) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          SizedBox(width: 110, child: Text(label, style: TextStyle(color: context.bp.muted))),
          Expanded(child: Text(value, textAlign: TextAlign.end)),
        ]),
      );
}
