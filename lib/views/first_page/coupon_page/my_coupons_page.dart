import 'package:e_auction/core/app_error.dart';
import 'package:e_auction/theme/bid_palette.dart';
import 'package:e_auction/models/coupon_model.dart';
import 'package:e_auction/services/coupon_service.dart';
import 'package:e_auction/views/first_page/coupon_page/coupon_card.dart';
import 'package:e_auction/views/first_page/coupon_page/coupon_detail_page.dart';
import 'package:flutter/material.dart';

/// คูปองของฉัน (ข้อ T6 · ทาง cm-api เท่านั้น)
///
/// - แท็บ ใช้ได้ / ใช้แล้ว (ประวัติ) / หมดอายุ (รวมที่ถูกยกเลิก) · ตัวเลขบนแท็บนับจากรายการของเซิร์ฟเวอร์
/// - ช่องกรอกรหัสโปรโมชัน → `POST /coupons/claim`
/// - แตะคูปอง → หน้ารายละเอียด (ใช้กับประมูลที่ชนะได้จากหน้านั้น)
/// - สถานะ กำลังโหลด / ว่าง / ผิดพลาดพร้อมปุ่มลองใหม่
class MyCouponsPage extends StatefulWidget {
  const MyCouponsPage({super.key});

  @override
  State<MyCouponsPage> createState() => _MyCouponsPageState();
}

class _MyCouponsPageState extends State<MyCouponsPage> with SingleTickerProviderStateMixin {
  late final TabController _tabController;
  final _claimController = TextEditingController();

  List<Coupon> _coupons = [];
  bool _loading = true;
  bool _claiming = false;
  AppError? _error;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 3, vsync: this);
    _load();
  }

  @override
  void dispose() {
    _tabController.dispose();
    _claimController.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final list = await CouponService.list();
      if (!mounted) return;
      setState(() {
        _coupons = list;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = AppError.from(e);
        _loading = false;
      });
    }
  }

  Future<void> _claim() async {
    final code = _claimController.text.trim();
    if (code.isEmpty) {
      _snack('กรอกรหัสโปรโมชันก่อน');
      return;
    }
    FocusScope.of(context).unfocus();
    setState(() => _claiming = true);
    try {
      final coupon = await CouponService.claim(code);
      if (!mounted) return;
      _claimController.clear();
      _snack('ได้รับคูปอง "${coupon.displayName}" แล้ว');
      _tabController.animateTo(0);
      await _load();
    } catch (e) {
      if (mounted) showAppError(context, e);
    } finally {
      if (mounted) setState(() => _claiming = false);
    }
  }

  void _snack(String text) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(text)));
  }

  Future<void> _open(Coupon c) async {
    final changed = await Navigator.push<bool>(
      context,
      MaterialPageRoute(
        builder: (_) => CouponDetailPage(
          code: c.code,
          initial: c, // แสดงทันทีจากรายการ แล้วดึงฉบับล่าสุดเบื้องหลัง
          usedAuctionIds: CouponService.usedAuctionIds(_coupons),
        ),
      ),
    );
    if (changed == true && mounted) await _load();
  }

  List<Coupon> get _active => _coupons.where((c) => c.canUse).toList();
  List<Coupon> get _used => _coupons.where((c) => c.isUsed).toList();
  List<Coupon> get _expired => _coupons.where((c) => !c.canUse && !c.isUsed).toList();

  @override
  Widget build(BuildContext context) {
    final stats = CouponStats.of(_coupons);
    final ready = !_loading && _error == null;
    return Scaffold(
      backgroundColor: context.bp.bg,
      appBar: AppBar(
        title: const Text('คูปองของฉัน'),
        elevation: 0,
        bottom: TabBar(
          controller: _tabController,
          labelColor: context.bp.onHeader,
          unselectedLabelColor: context.bp.onHeader.withValues(alpha: .7),
          indicatorColor: context.bp.accent,
          tabs: [
            Tab(text: ready ? 'ใช้ได้ (${_active.length})' : 'ใช้ได้'),
            Tab(text: ready ? 'ใช้แล้ว (${stats.used})' : 'ใช้แล้ว'),
            Tab(text: ready ? 'หมดอายุ (${_expired.length})' : 'หมดอายุ'),
          ],
        ),
      ),
      body: Column(
        children: [
          _claimBar(),
          Expanded(child: _body()),
        ],
      ),
    );
  }

  Widget _claimBar() {
    return Container(
      color: context.bp.surface,
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
      child: Row(children: [
        Expanded(
          child: TextField(
            key: const ValueKey('coupon-claim-field'),
            controller: _claimController,
            textCapitalization: TextCapitalization.characters,
            textInputAction: TextInputAction.done,
            onSubmitted: (_) => _claim(),
            decoration: InputDecoration(
              hintText: 'กรอกรหัสโปรโมชัน',
              isDense: true,
              prefixIcon: const Icon(Icons.confirmation_number_outlined),
            ),
          ),
        ),
        const SizedBox(width: 8),
        FilledButton(
          key: const ValueKey('coupon-claim-button'),
          onPressed: _claiming ? null : _claim,
          child: _claiming
              ? SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2, color: context.bp.muted))
              : const Text('รับคูปอง'),
        ),
      ]),
    );
  }

  Widget _body() {
    if (_loading) return const Center(child: CircularProgressIndicator());
    if (_error != null) {
      return _message(
        icon: Icons.wifi_off,
        title: 'โหลดคูปองไม่สำเร็จ',
        subtitle: _error!.message,
        action: TextButton.icon(onPressed: _load, icon: const Icon(Icons.refresh), label: const Text('ลองใหม่')),
      );
    }
    return TabBarView(
      controller: _tabController,
      children: [
        _list(_active, 'ยังไม่มีคูปองที่ใช้ได้', 'ร่วมประมูลหรือกรอกรหัสโปรโมชันเพื่อรับคูปอง'),
        _list(_used, 'ยังไม่เคยใช้คูปอง', 'คูปองที่ใช้กับประมูลที่ชนะจะแสดงที่นี่'),
        _list(_expired, 'ไม่มีคูปองที่หมดอายุ', ''),
      ],
    );
  }

  Widget _list(List<Coupon> items, String emptyTitle, String emptySubtitle) {
    return RefreshIndicator(
      onRefresh: _load,
      child: items.isEmpty
          ? ListView(children: [
              const SizedBox(height: 80),
              _message(icon: Icons.local_offer_outlined, title: emptyTitle, subtitle: emptySubtitle),
            ])
          : ListView.builder(
              padding: const EdgeInsets.all(16),
              itemCount: items.length,
              itemBuilder: (_, i) => CouponCard(coupon: items[i], onTap: () => _open(items[i])),
            ),
    );
  }

  Widget _message({required IconData icon, required String title, String subtitle = '', Widget? action}) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Icon(icon, size: 64, color: context.bp.faint),
          const SizedBox(height: 12),
          Text(title, textAlign: TextAlign.center, style: TextStyle(fontSize: 16, color: context.bp.muted)),
          if (subtitle.isNotEmpty) ...[
            const SizedBox(height: 6),
            Text(subtitle, textAlign: TextAlign.center, style: TextStyle(fontSize: 13, color: context.bp.muted)),
          ],
          if (action != null) ...[const SizedBox(height: 12), action],
        ]),
      ),
    );
  }
}
