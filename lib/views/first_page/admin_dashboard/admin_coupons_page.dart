// แอดมิน: คูปอง (แบบคูปอง + คูปองที่ออกแล้ว) ทาง cm-api · กล่อง KC KI KR ของ flow ขั้น 6 · gaps ข้อ 8
// logic อยู่บนเซิร์ฟเวอร์ตัวเดียวกับเว็บหลังบ้าน แอปแค่ส่งคำสั่งและแสดงผล
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'package:e_auction/core/app_error.dart';
import 'package:e_auction/services/admin/admin_account_service.dart';
import 'package:e_auction/services/admin/admin_coupon_service.dart';
import 'package:e_auction/theme/bid_palette.dart';
import 'package:e_auction/views/first_page/admin_dashboard/admin_coupon_issue_page.dart';
import 'package:e_auction/views/first_page/admin_dashboard/admin_widgets.dart';

class AdminCouponsPage extends StatelessWidget {
  const AdminCouponsPage({super.key, this.service = const AdminCouponService(), this.accounts = const AdminAccountService()});

  final AdminCouponService service;

  /// ค้นสมาชิกตอนแจกคูปอง
  final AdminAccountService accounts;

  @override
  Widget build(BuildContext context) {
    return DefaultTabController(
      length: 2,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('คูปอง'),
          // แท็บบนหัวสีธีม: สีตัวอักษรตามหัว (สีตั้งต้นของธีมเป็นสีหลัก ทำให้แท็บที่เลือกจมหายไปกับหัวสีฟ้า)
          bottom: TabBar(
            labelColor: context.bp.onHeader,
            unselectedLabelColor: context.bp.onHeader.withValues(alpha: .7),
            indicatorColor: context.bp.accent,
            tabs: const [Tab(text: 'แบบคูปอง'), Tab(text: 'คูปองที่ออกแล้ว')],
          ),
        ),
        body: TabBarView(children: [
          _CouponList(service: service, accounts: accounts),
          _RedemptionList(service: service),
        ]),
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// แบบคูปอง

class _CouponList extends StatefulWidget {
  const _CouponList({required this.service, required this.accounts});

  final AdminCouponService service;
  final AdminAccountService accounts;

  @override
  State<_CouponList> createState() => _CouponListState();
}

class _CouponListState extends State<_CouponList> with AutomaticKeepAliveClientMixin {
  final _search = TextEditingController();
  List<AdminCoupon> _rows = [];
  bool _loading = true;
  Object? _error;
  String? _status;

  @override
  bool get wantKeepAlive => true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() {
      _loading = _rows.isEmpty;
      _error = null;
    });
    try {
      final rows = await widget.service.list(q: _search.text, status: _status);
      if (mounted) setState(() => _rows = rows);
    } catch (error) {
      if (mounted) {
        setState(() {
          _error = error;
          _rows = [];
        });
      }
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _openForm([AdminCoupon? coupon]) async {
    final saved = await Navigator.push<AdminCoupon>(
      context,
      MaterialPageRoute(builder: (_) => AdminCouponFormPage(service: widget.service, coupon: coupon)),
    );
    if (saved != null && mounted) {
      showAdminDone(context, coupon == null ? 'สร้างคูปองแล้ว' : 'บันทึกแล้ว');
      await _load();
    }
  }

  /// KC: เปิด/ปิดแจก
  Future<void> _toggle(AdminCoupon c) async {
    final close = c.isActive;
    final ok = await confirmAdminAction(
      context,
      title: close ? 'ปิดแจกคูปอง' : 'เปิดแจกคูปอง',
      message: close ? '${c.name}\nหยุดแจกใบใหม่ ใบที่ออกไปแล้วยังใช้ได้' : '${c.name}\nเริ่มแจกคูปองนี้อีกครั้ง',
      confirm: close ? 'ปิดแจก' : 'เปิดแจก',
      danger: close,
    );
    if (!ok || !mounted) return;
    try {
      await widget.service.setStatus(c.id, close ? 'inactive' : 'active');
      if (!mounted) return;
      showAdminDone(context, close ? 'ปิดแจกแล้ว' : 'เปิดแจกแล้ว');
      await _load();
    } catch (error) {
      if (mounted) showAppError(context, error);
    }
  }

  /// KI: แจกให้สมาชิก ค้นด้วยชื่อ/เบอร์บางส่วน/อีเมล แล้วติ๊กเลือก (หน้า AdminCouponIssuePage)
  Future<void> _issue(AdminCoupon c) async {
    final r = await Navigator.push<CouponIssueResult>(
      context,
      MaterialPageRoute(builder: (_) => AdminCouponIssuePage(coupon: c, service: widget.service, accounts: widget.accounts)),
    );
    if (r == null || !mounted) return;
    showAdminDone(context, r.skipped > 0 ? 'แจกแล้ว ${r.issued} คน · ข้าม ${r.skipped} คน' : 'แจกแล้ว ${r.issued} คน');
    await _load();
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final bp = context.bp;
    return Scaffold(
      floatingActionButton: FloatingActionButton.extended(
        key: const ValueKey('coupon-create'),
        heroTag: 'coupon-create',
        onPressed: () => _openForm(),
        icon: const Icon(Icons.add),
        label: const Text('สร้างคูปอง'),
      ),
      body: Column(children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
          child: Column(children: [
            AdminSearchField(controller: _search, hint: 'ค้นชื่อหรือรหัสคูปอง', onSubmit: (_) => _load()),
            const SizedBox(height: 8),
            AdminFilterBar<String>(
              value: _status,
              options: const {null: 'ทั้งหมด', 'active': 'เปิดแจก', 'inactive': 'ปิดแจก'},
              onChanged: (v) {
                setState(() => _status = v);
                _load();
              },
            ),
          ]),
        ),
        Expanded(
          child: RefreshIndicator(
            onRefresh: _load,
            child: _loading
                ? const Center(child: CircularProgressIndicator())
                : _error != null
                    ? AdminMessage.error(_error!, onRetry: _load)
                    : _rows.isEmpty
                        ? const AdminMessage(icon: Icons.local_offer_outlined, text: 'ยังไม่มีคูปอง')
                        : ListView.separated(
                            physics: const AlwaysScrollableScrollPhysics(),
                            padding: const EdgeInsets.only(bottom: 88),
                            itemCount: _rows.length,
                            separatorBuilder: (_, __) => Divider(height: 1, color: bp.line),
                            itemBuilder: (context, i) => _tile(_rows[i]),
                          ),
          ),
        ),
      ]),
    );
  }

  Widget _tile(AdminCoupon c) {
    final bp = context.bp;
    return ListTile(
      key: ValueKey('coupon-${c.id}'),
      onTap: () => _openForm(c),
      title: Text(c.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(color: bp.text, fontWeight: FontWeight.w600)),
      subtitle: Padding(
        padding: const EdgeInsets.only(top: 4),
        child: Wrap(spacing: 6, runSpacing: 4, crossAxisAlignment: WrapCrossAlignment.center, children: [
          AdminChip(c.isActive ? 'เปิดแจก' : 'ปิดแจก', tone: c.isActive ? AdminTone.ok : AdminTone.muted),
          AdminChip(c.discountLabel, tone: AdminTone.primary),
          Text('${c.typeLabel}${c.claimCode.isEmpty ? '' : ' · ${c.claimCode}'} · ออกแล้ว ${c.issuedCount}',
              style: TextStyle(color: bp.muted, fontSize: 12)),
        ]),
      ),
      trailing: PopupMenuButton<String>(
        key: ValueKey('coupon-actions-${c.id}'),
        tooltip: 'คำสั่ง',
        onSelected: (v) => switch (v) {
          'toggle' => _toggle(c),
          'issue' => _issue(c),
          _ => _openForm(c),
        },
        itemBuilder: (_) => [
          const PopupMenuItem(value: 'edit', child: Text('แก้ไข')),
          PopupMenuItem(value: 'toggle', child: Text(c.isActive ? 'ปิดแจก' : 'เปิดแจก')),
          if (c.isActive) const PopupMenuItem(value: 'issue', child: Text('แจกให้สมาชิก')),
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// ฟอร์มสร้าง/แก้คูปอง

class AdminCouponFormPage extends StatefulWidget {
  const AdminCouponFormPage({super.key, this.service = const AdminCouponService(), this.coupon});

  final AdminCouponService service;

  /// null = สร้างใหม่
  final AdminCoupon? coupon;

  @override
  State<AdminCouponFormPage> createState() => _AdminCouponFormPageState();
}

class _AdminCouponFormPageState extends State<AdminCouponFormPage> {
  final _form = GlobalKey<FormState>();
  late final _name = TextEditingController(text: widget.coupon?.name ?? '');
  late final _description = TextEditingController(text: widget.coupon?.description ?? '');
  late final _claimCode = TextEditingController(text: widget.coupon?.claimCode ?? '');
  late final _value = TextEditingController(text: _num(widget.coupon?.discountValue));
  late final _minPurchase = TextEditingController(text: _num(widget.coupon?.minPurchase, zeroEmpty: true));
  late final _maxDiscount = TextEditingController(text: _num(widget.coupon?.maxDiscount));
  late final _validDays = TextEditingController(text: _num(widget.coupon?.validDays.toDouble(), zeroEmpty: true));
  late final _totalLimit = TextEditingController(text: _num(widget.coupon?.totalLimit?.toDouble()));
  late final _perAccount = TextEditingController(text: _num(widget.coupon?.perAccountLimit.toDouble(), zeroEmpty: true));
  late String _type = widget.coupon?.type.isNotEmpty == true ? widget.coupon!.type : 'special';
  late String _discountType = widget.coupon?.discountType == 'amount' ? 'amount' : 'percent';
  /// ช่วงเวลาแจก (เหมือนช่อง "เริ่มแจก" / "หยุดแจก" ของเว็บหลังบ้าน) · null = ไม่กำหนด
  late DateTime? _startsAt = widget.coupon?.startsAt?.toLocal();
  late DateTime? _endsAt = widget.coupon?.endsAt?.toLocal();
  bool _saving = false;
  AppError? _serverError;
  String? _periodError;

  /// ช่องที่ล้างค่าได้ตอนแก้ (ส่ง null = ล้าง) · ช่องอื่นไม่กรอก = ไม่ส่ง (เซิร์ฟเวอร์ใช้ค่าเดิม/ค่าเริ่มต้น)
  static const _nullable = {'description', 'claim_code', 'max_discount_amount', 'total_limit', 'starts_at', 'ends_at'};

  static String _num(double? v, {bool zeroEmpty = false}) {
    if (v == null || (zeroEmpty && v == 0)) return '';
    return v == v.roundToDouble() ? v.toStringAsFixed(0) : '$v';
  }

  @override
  void dispose() {
    for (final c in [_name, _description, _claimCode, _value, _minPurchase, _maxDiscount, _validDays, _totalLimit, _perAccount]) {
      c.dispose();
    }
    super.dispose();
  }

  Map<String, Object?> _fields() {
    double? d(TextEditingController c) => c.text.trim().isEmpty ? null : double.tryParse(c.text.trim());
    int? n(TextEditingController c) => c.text.trim().isEmpty ? null : int.tryParse(c.text.trim());
    return {
      'name': _name.text.trim(),
      'description': _description.text.trim().isEmpty ? null : _description.text.trim(),
      'type': _type,
      'claim_code': _type == 'promotion' ? _claimCode.text.trim().toUpperCase() : null,
      'discount_type': _discountType,
      'discount_value': d(_value),
      'min_purchase_amount': d(_minPurchase) ?? 0,
      'max_discount_amount': d(_maxDiscount),
      'valid_days': n(_validDays),
      'total_limit': n(_totalLimit),
      'per_account_limit': n(_perAccount),
      'starts_at': _startsAt?.toUtc().toIso8601String(),
      'ends_at': _endsAt?.toUtc().toIso8601String(),
    }..removeWhere((k, v) => v == null && (widget.coupon == null || !_nullable.contains(k)));
  }

  /// หยุดแจกต้องหลังเริ่มแจก (ตรงกับ after:starts_at ของเซิร์ฟเวอร์)
  String? _checkPeriod() =>
      _startsAt != null && _endsAt != null && !_endsAt!.isAfter(_startsAt!) ? 'วันหยุดแจกต้องหลังวันเริ่มแจก' : null;

  /// เลือกวันแล้วเลือกเวลา · ยกเลิกระหว่างทาง = ไม่เปลี่ยน
  Future<DateTime?> _pick(DateTime? current, {required bool end}) async {
    final now = DateTime.now();
    final base = current ?? (end ? (_startsAt ?? now) : now);
    final date = await showDatePicker(
      context: context,
      initialDate: base,
      firstDate: DateTime(now.year - 1),
      lastDate: DateTime(now.year + 5),
      helpText: end ? 'วันหยุดแจก' : 'วันเริ่มแจก',
    );
    if (date == null || !mounted) return null;
    final time = await showTimePicker(
      context: context,
      initialTime: current != null ? TimeOfDay.fromDateTime(current) : (end ? const TimeOfDay(hour: 23, minute: 59) : const TimeOfDay(hour: 0, minute: 0)),
      helpText: end ? 'เวลาหยุดแจก' : 'เวลาเริ่มแจก',
    );
    if (time == null) return null;
    return DateTime(date.year, date.month, date.day, time.hour, time.minute);
  }

  Widget _periodField({required String label, required DateTime? value, required bool end}) {
    final bp = context.bp;
    final key = end ? 'coupon-ends-at' : 'coupon-starts-at';
    return Padding(
      padding: const EdgeInsets.only(top: 8),
      child: InkWell(
        key: ValueKey(key),
        onTap: () async {
          final picked = await _pick(value, end: end);
          if (picked == null || !mounted) return;
          setState(() {
            end ? _endsAt = picked : _startsAt = picked;
            _periodError = null;
          });
        },
        child: InputDecorator(
          decoration: InputDecoration(
            labelText: label,
            errorText: end ? (_periodError ?? _server('ends_at')) : _server('starts_at'),
            suffixIcon: value == null
                ? const Icon(Icons.event)
                : IconButton(
                    key: ValueKey('$key-clear'),
                    tooltip: 'ล้าง',
                    icon: const Icon(Icons.clear),
                    onPressed: () => setState(() {
                      end ? _endsAt = null : _startsAt = null;
                      _periodError = null;
                    }),
                  ),
          ),
          child: Text(value == null ? 'ไม่กำหนด' : adminDate(value),
              style: TextStyle(color: value == null ? bp.muted : bp.text)),
        ),
      ),
    );
  }

  Future<void> _save() async {
    setState(() {
      _serverError = null;
      _periodError = _checkPeriod();
    });
    final formOk = _form.currentState?.validate() ?? false;
    if (!formOk || _periodError != null) return;
    setState(() => _saving = true);
    try {
      final c = widget.coupon;
      final saved = c == null ? await widget.service.create(_fields()) : await widget.service.update(c.id, _fields());
      if (mounted) Navigator.pop(context, saved);
    } catch (error) {
      if (!mounted) return;
      final e = AppError.from(error);
      setState(() => _serverError = e);
      _form.currentState?.validate();
      showAppError(context, e);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  String? _server(String field) => _serverError?.fieldError(field);

  @override
  Widget build(BuildContext context) {
    final bp = context.bp;
    final percent = _discountType == 'percent';
    return Scaffold(
      appBar: AppBar(title: Text(widget.coupon == null ? 'สร้างคูปอง' : 'แก้ไขคูปอง')),
      body: Form(
        key: _form,
        child: ListView(padding: const EdgeInsets.all(16), children: [
          TextFormField(
            key: const ValueKey('coupon-name'),
            controller: _name,
            maxLength: 150,
            decoration: const InputDecoration(labelText: 'ชื่อคูปอง *'),
            validator: (v) => (v ?? '').trim().isEmpty ? 'กรุณากรอกชื่อคูปอง' : _server('name'),
          ),
          TextFormField(
            controller: _description,
            maxLines: 2,
            decoration: const InputDecoration(labelText: 'รายละเอียด'),
          ),
          const SizedBox(height: 12),
          DropdownButtonFormField<String>(
            key: const ValueKey('coupon-type'),
            value: _type,
            isExpanded: true, // จอแคบ: ชื่อประเภทยาวไม่ล้น
            decoration: const InputDecoration(labelText: 'ประเภท'),
            items: [
              for (final e in AdminCoupon.typeLabels.entries)
                DropdownMenuItem(value: e.key, child: Text(e.value, overflow: TextOverflow.ellipsis)),
            ],
            onChanged: (v) => setState(() => _type = v ?? _type),
          ),
          if (_type == 'promotion')
            TextFormField(
              key: const ValueKey('coupon-claim-code'),
              controller: _claimCode,
              textCapitalization: TextCapitalization.characters,
              inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[A-Za-z0-9]'))],
              maxLength: 30,
              decoration: const InputDecoration(labelText: 'รหัสให้ผู้ใช้กรอก *', helperText: 'ตัวอักษรอังกฤษ/ตัวเลข ไม่ซ้ำคูปองอื่น'),
              validator: (v) => (v ?? '').trim().isEmpty ? 'คูปองโปรโมชันต้องมีรหัส' : _server('claim_code'),
            ),
          const SizedBox(height: 12),
          Text('ส่วนลด', style: TextStyle(color: bp.muted, fontSize: 13)),
          const SizedBox(height: 6),
          SegmentedButton<String>(
            segments: const [
              ButtonSegment(value: 'percent', label: Text('เปอร์เซ็นต์')),
              ButtonSegment(value: 'amount', label: Text('จำนวนเงิน')),
            ],
            selected: {_discountType},
            onSelectionChanged: (s) => setState(() => _discountType = s.first),
          ),
          TextFormField(
            key: const ValueKey('coupon-value'),
            controller: _value,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            decoration: InputDecoration(labelText: percent ? 'ลดกี่เปอร์เซ็นต์ *' : 'ลดกี่บาท *', suffixText: percent ? '%' : 'บาท'),
            validator: (v) {
              final n = double.tryParse((v ?? '').trim());
              if (n == null || n <= 0) return 'กรุณากรอกส่วนลดมากกว่า 0';
              if (percent && n > 100) return 'เปอร์เซ็นต์ต้องไม่เกิน 100';
              return _server('discount_value');
            },
          ),
          if (percent)
            TextFormField(
              controller: _maxDiscount,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              decoration: const InputDecoration(labelText: 'ลดสูงสุด (ไม่กรอก = ไม่จำกัด)', suffixText: 'บาท'),
              validator: (v) => _optionalNumber(v) ?? _server('max_discount_amount'),
            ),
          TextFormField(
            controller: _minPurchase,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            decoration: const InputDecoration(labelText: 'ยอดซื้อขั้นต่ำ (ไม่กรอก = ไม่มี)', suffixText: 'บาท'),
            validator: (v) => _optionalNumber(v) ?? _server('min_purchase_amount'),
          ),
          const SizedBox(height: 12),
          Text('การแจก', style: TextStyle(color: bp.muted, fontSize: 13)),
          _periodField(label: 'เริ่มแจก (ไม่กำหนด = แจกได้ทันที)', value: _startsAt, end: false),
          _periodField(label: 'หยุดแจก (ไม่กำหนด = ไม่มีวันหมด)', value: _endsAt, end: true),
          TextFormField(
            controller: _validDays,
            keyboardType: TextInputType.number,
            inputFormatters: [FilteringTextInputFormatter.digitsOnly],
            decoration: const InputDecoration(labelText: 'ใช้ได้กี่วันหลังได้รับ', suffixText: 'วัน'),
            validator: (_) => _server('valid_days'),
          ),
          TextFormField(
            controller: _totalLimit,
            keyboardType: TextInputType.number,
            inputFormatters: [FilteringTextInputFormatter.digitsOnly],
            decoration: const InputDecoration(labelText: 'แจกทั้งหมดไม่เกิน (ไม่กรอก = ไม่จำกัด)', suffixText: 'ใบ'),
            validator: (_) => _server('total_limit'),
          ),
          TextFormField(
            controller: _perAccount,
            keyboardType: TextInputType.number,
            inputFormatters: [FilteringTextInputFormatter.digitsOnly],
            decoration: const InputDecoration(labelText: 'ต่อคนไม่เกิน', suffixText: 'ใบ'),
            validator: (_) => _server('per_account_limit'),
          ),
          const SizedBox(height: 24),
          ElevatedButton(
            key: const ValueKey('coupon-save'),
            onPressed: _saving ? null : _save,
            child: _saving
                ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2))
                : Text(widget.coupon == null ? 'สร้างคูปอง' : 'บันทึก'),
          ),
        ]),
      ),
    );
  }

  static String? _optionalNumber(String? v) {
    final t = (v ?? '').trim();
    if (t.isEmpty) return null;
    final n = double.tryParse(t);
    return (n == null || n < 0) ? 'กรุณากรอกตัวเลข' : null;
  }
}

// ---------------------------------------------------------------------------
// คูปองที่ออกแล้ว

class _RedemptionList extends StatefulWidget {
  const _RedemptionList({required this.service});

  final AdminCouponService service;

  @override
  State<_RedemptionList> createState() => _RedemptionListState();
}

class _RedemptionListState extends State<_RedemptionList> with AutomaticKeepAliveClientMixin {
  final _search = TextEditingController();
  List<AdminRedemption> _rows = [];
  bool _loading = true;
  Object? _error;
  String? _status = 'active';

  @override
  bool get wantKeepAlive => true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() {
      _loading = _rows.isEmpty;
      _error = null;
    });
    try {
      final rows = await widget.service.redemptions(q: _search.text, status: _status);
      if (mounted) setState(() => _rows = rows);
    } catch (error) {
      if (mounted) {
        setState(() {
          _error = error;
          _rows = [];
        });
      }
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  /// KR: ยกเลิกคูปองที่ออกแล้ว
  Future<void> _cancel(AdminRedemption r) async {
    final ok = await confirmAdminAction(
      context,
      title: 'ยกเลิกคูปอง',
      message: '${r.code} · ${r.couponName}\nของ ${r.accountName}\nสมาชิกจะใช้คูปองใบนี้ไม่ได้อีก',
      confirm: 'ยกเลิกคูปอง',
      danger: true,
    );
    if (!ok || !mounted) return;
    try {
      await widget.service.cancelRedemption(r.id);
      if (!mounted) return;
      showAdminDone(context, 'ยกเลิกคูปองแล้ว');
      await _load();
    } catch (error) {
      if (mounted) showAppError(context, error);
    }
  }

  /// KR: บันทึกว่าใช้แล้วกับเอกสารขาย (เช่น ซื้อที่หน้าร้าน)
  Future<void> _use(AdminRedemption r) async {
    final amount = await promptAdminText(
      context,
      title: 'บันทึกการใช้คูปอง',
      message: '${r.code} · ${r.couponName}\nกรอกยอดซื้อ (เซิร์ฟเวอร์ตรวจยอดขั้นต่ำ)',
      label: 'ยอดซื้อ (บาท)',
      confirm: 'ถัดไป',
      validator: (v) => (double.tryParse(v) ?? 0) <= 0 ? 'กรุณากรอกยอดซื้อ' : null,
    );
    if (amount == null || !mounted) return;
    final orderRef = await promptAdminText(
      context,
      title: 'เลขเอกสารขาย',
      label: 'เลขเอกสาร เช่น POS-1',
      confirm: 'บันทึก',
      maxLength: 100,
      validator: (v) => v.isEmpty ? 'กรุณากรอกเลขเอกสาร' : null,
    );
    if (orderRef == null || !mounted) return;
    try {
      final saved = await widget.service.useRedemption(r.id, amount: double.parse(amount), orderRef: orderRef);
      if (!mounted) return;
      final discount = saved.discountAmount;
      showAdminDone(context, discount == null ? 'บันทึกการใช้แล้ว' : 'บันทึกการใช้แล้ว ส่วนลด ${discount.toStringAsFixed(2)} บาท');
      await _load();
    } catch (error) {
      if (mounted) showAppError(context, error);
    }
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final bp = context.bp;
    return Column(children: [
      Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
        child: Column(children: [
          AdminSearchField(controller: _search, hint: 'ค้นรหัสคูปองหรือเบอร์บางส่วน', onSubmit: (_) => _load()),
          const SizedBox(height: 8),
          AdminFilterBar<String>(
            value: _status,
            options: {null: 'ทั้งหมด', ...AdminRedemption.statusLabels},
            onChanged: (v) {
              setState(() => _status = v);
              _load();
            },
          ),
        ]),
      ),
      Expanded(
        child: RefreshIndicator(
          onRefresh: _load,
          child: _loading
              ? const Center(child: CircularProgressIndicator())
              : _error != null
                  ? AdminMessage.error(_error!, onRetry: _load)
                  : _rows.isEmpty
                      ? const AdminMessage(icon: Icons.confirmation_number_outlined, text: 'ไม่พบคูปองที่ออกแล้ว')
                      : ListView.separated(
                          physics: const AlwaysScrollableScrollPhysics(),
                          itemCount: _rows.length,
                          separatorBuilder: (_, __) => Divider(height: 1, color: bp.line),
                          itemBuilder: (context, i) => _tile(_rows[i]),
                        ),
        ),
      ),
    ]);
  }

  Widget _tile(AdminRedemption r) {
    final bp = context.bp;
    final tone = switch (r.status) {
      'active' => AdminTone.ok,
      'used' => AdminTone.primary,
      'cancelled' => AdminTone.bad,
      _ => AdminTone.muted,
    };
    final when = switch (r.status) {
      'used' => 'ใช้เมื่อ ${adminDate(r.usedAt)}${r.orderRef.isEmpty ? '' : ' · ${r.orderRef}'}',
      _ => 'หมดอายุ ${adminDate(r.expiresAt)}',
    };
    return ListTile(
      key: ValueKey('redemption-${r.id}'),
      title: Row(children: [
        Flexible(
          child: Text(r.code, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(color: bp.text, fontWeight: FontWeight.w600)),
        ),
        const SizedBox(width: 6),
        AdminChip(r.statusLabel, tone: tone),
      ]),
      subtitle: Text(
        '${r.couponName}\n${r.accountName}${r.accountPhoneMasked.isEmpty ? '' : ' · ${r.accountPhoneMasked}'} · $when',
        style: TextStyle(color: bp.muted, fontSize: 12),
      ),
      isThreeLine: true,
      trailing: r.status != 'active'
          ? null
          : PopupMenuButton<String>(
              key: ValueKey('redemption-actions-${r.id}'),
              tooltip: 'คำสั่ง',
              onSelected: (v) => v == 'use' ? _use(r) : _cancel(r),
              itemBuilder: (_) => const [
                PopupMenuItem(value: 'use', child: Text('บันทึกว่าใช้แล้ว')),
                PopupMenuItem(value: 'cancel', child: Text('ยกเลิกคูปอง')),
              ],
            ),
    );
  }
}
