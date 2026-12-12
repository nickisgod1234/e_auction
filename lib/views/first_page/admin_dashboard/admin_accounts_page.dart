// แอดมิน: สมาชิก (ทาง cm-api · กล่อง AM AD AA SR ของ flow ขั้น 6) ค้น ดู ระงับ/คืนสิทธิ์ ปลดล็อก PIN ตั้ง/ถอนแอดมิน ดูเบอร์/อีเมลเต็ม
// logic ทั้งหมดอยู่บนเซิร์ฟเวอร์ ตัวเดียวกับเว็บหลังบ้าน · เบอร์/อีเมลเต็มแสดงเมื่อกดเท่านั้น (ลง audit) ไม่เก็บไว้ในเครื่อง
// ปุ่มเฉพาะ superadmin (ตั้ง/ถอดสิทธิ์ · เปิดบัญชีที่สมาชิกลบเอง · ระงับ superadmin) ซ่อนจากแอดมินปกติ
// ถ้ากดได้อยู่ดี เซิร์ฟเวอร์ตอบ 403 SUPERADMIN_REQUIRED แสดงข้อความไทยจากเซิร์ฟเวอร์
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'package:e_auction/core/app_error.dart';
import 'package:e_auction/core/session.dart';
import 'package:e_auction/services/admin/admin_account_service.dart';
import 'package:e_auction/services/admin/admin_api.dart';
import 'package:e_auction/theme/bid_palette.dart';
import 'package:e_auction/views/first_page/admin_dashboard/admin_widgets.dart';

class AdminAccountsPage extends StatefulWidget {
  const AdminAccountsPage({super.key, this.service = const AdminAccountService(), this.isSuperAdmin});

  final AdminAccountService service;

  /// ส่งต่อให้หน้ารายละเอียด (null = อ่านจาก Session)
  final bool? isSuperAdmin;

  @override
  State<AdminAccountsPage> createState() => _AdminAccountsPageState();
}

/// ตัวกรองรายการสมาชิก
enum _AccountFilter { active, suspended, admin, superadmin, pinLocked }

class _AdminAccountsPageState extends State<AdminAccountsPage> {
  final TextEditingController _search = TextEditingController();
  List<AdminAccount> _rows = [];
  bool _loading = true;
  Object? _error;
  _AccountFilter? _filter;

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
      final rows = await widget.service.list(
        q: _search.text,
        status: switch (_filter) {
          _AccountFilter.active => 'active',
          _AccountFilter.suspended => 'suspended',
          _ => null,
        },
        role: switch (_filter) {
          _AccountFilter.admin => 'admin',
          _AccountFilter.superadmin => 'superadmin',
          _ => null,
        },
        pinLocked: _filter == _AccountFilter.pinLocked,
      );
      if (!mounted) return;
      setState(() => _rows = rows);
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _error = error;
        _rows = [];
      });
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _open(AdminAccount a) async {
    await Navigator.of(context).push(MaterialPageRoute(
        builder: (_) =>
            AdminAccountDetailPage(accountId: a.id, service: widget.service, isSuperAdmin: widget.isSuperAdmin)));
    _load();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('สมาชิก')),
      body: Column(children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
          child: AdminSearchField(
            controller: _search,
            hint: 'ชื่อ เลขสมาชิก เบอร์ (3 ตัวขึ้นไป) หรืออีเมล',
            onSubmit: (_) => _load(),
          ),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
          child: AdminFilterBar<_AccountFilter>(
            value: _filter,
            options: const {
              null: 'ทั้งหมด',
              _AccountFilter.active: 'ใช้งาน',
              _AccountFilter.suspended: 'ระงับ',
              _AccountFilter.admin: 'แอดมิน',
              _AccountFilter.superadmin: 'superadmin',
              _AccountFilter.pinLocked: 'PIN ถูกล็อก',
            },
            onChanged: (v) {
              setState(() => _filter = v);
              _load();
            },
          ),
        ),
        Expanded(
          child: RefreshIndicator(
            onRefresh: _load,
            child: _loading
                ? const Center(child: CircularProgressIndicator())
                : _error != null
                    ? AdminMessage.error(_error!, onRetry: _load)
                    : _rows.isEmpty
                        ? const AdminMessage(icon: Icons.person_search, text: 'ไม่พบสมาชิกตามเงื่อนไข')
                        : ListView.separated(
                            physics: const AlwaysScrollableScrollPhysics(),
                            itemCount: _rows.length,
                            separatorBuilder: (_, __) => Divider(height: 1, color: context.bp.line),
                            itemBuilder: (context, i) => _tile(_rows[i]),
                          ),
          ),
        ),
      ]),
    );
  }

  Widget _tile(AdminAccount a) {
    final bp = context.bp;
    return ListTile(
      key: ValueKey('account-${a.id}'),
      onTap: () => _open(a),
      leading: CircleAvatar(
        backgroundColor: (a.isActive ? bp.primary : bp.bad).withValues(alpha: .15),
        child: Icon(a.isAdmin ? Icons.admin_panel_settings : Icons.person, color: a.isActive ? bp.primary : bp.bad),
      ),
      title: Text(a.label, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(color: bp.text)),
      subtitle: Text(
        '#${a.customerId} · ${a.phoneMasked}${a.emailMasked.isEmpty ? '' : ' · ${a.emailMasked}'}',
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: TextStyle(color: bp.muted),
      ),
      trailing: Wrap(spacing: 4, children: [
        if (a.isAdmin) AdminChip(a.roleLabel, tone: AdminTone.primary),
        if (!a.isActive) AdminChip(a.statusLabel, tone: AdminTone.bad),
        if (a.pinLocked) const AdminChip('ล็อก', tone: AdminTone.warn),
      ]),
    );
  }
}

/// รายละเอียดสมาชิก 1 คน + คำสั่งของแอดมิน
class AdminAccountDetailPage extends StatefulWidget {
  const AdminAccountDetailPage(
      {super.key, required this.accountId, this.service = const AdminAccountService(), this.isSuperAdmin});

  final int accountId;
  final AdminAccountService service;

  /// ผู้ใช้แอปเป็น superadmin ไหม · null = อ่านจาก [Session] (ค่าที่ได้ตอน login / GET /biddee/me)
  final bool? isSuperAdmin;

  @override
  State<AdminAccountDetailPage> createState() => _AdminAccountDetailPageState();
}

class _AdminAccountDetailPageState extends State<AdminAccountDetailPage> {
  AdminAccount? _a;
  Object? _error;
  bool _busy = false;
  String? _phone; // เบอร์เต็มที่กดดู (อยู่แค่ในหน้านี้)
  String? _email;
  bool _superAdmin = false;

  @override
  void initState() {
    super.initState();
    _superAdmin = widget.isSuperAdmin ?? false;
    if (widget.isSuperAdmin == null) {
      Session.current().then((s) {
        if (mounted) setState(() => _superAdmin = s?.isSuperAdmin ?? false);
      });
    }
    _load();
  }

  Future<void> _load() async {
    try {
      final a = await widget.service.detail(widget.accountId);
      if (mounted) setState(() => _a = a);
    } catch (error) {
      if (mounted) setState(() => _error = error);
    }
  }

  /// ทำคำสั่ง 1 อย่าง: ระหว่างทำปิดปุ่ม · สำเร็จแจ้ง + โหลดใหม่ · ไม่สำเร็จแสดงข้อความเซิร์ฟเวอร์
  Future<void> _run(String done, Future<void> Function() action) async {
    setState(() => _busy = true);
    try {
      await action();
      if (!mounted) return;
      showAdminDone(context, done);
      await _load();
    } catch (error) {
      if (mounted) showAppError(context, error);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _toggleSuspend(AdminAccount a) async {
    final suspend = a.isActive;
    final ok = await confirmAdminAction(context,
        title: suspend ? 'ระงับบัญชี' : (a.isDeleted ? 'เปิดบัญชีที่สมาชิกลบเอง' : 'คืนสิทธิ์บัญชี'),
        message: suspend
            ? 'ระงับ ${a.label}? สมาชิกจะถูกออกจากระบบทุกเครื่องและเข้าใช้ไม่ได้จนกว่าจะคืนสิทธิ์'
            : a.isDeleted
                ? '${a.label} ลบบัญชีเองไว้ เปิดคืนแล้วสมาชิกเข้าใช้งานด้วยเบอร์เดิมได้อีกครั้ง?'
                : 'คืนสิทธิ์ให้ ${a.label} เข้าใช้งานได้ตามปกติ?',
        confirm: suspend ? 'ระงับ' : (a.isDeleted ? 'เปิดบัญชี' : 'คืนสิทธิ์'),
        danger: suspend);
    if (!ok) return;
    await _run(suspend ? 'ระงับบัญชีแล้ว' : (a.isDeleted ? 'เปิดบัญชีแล้ว' : 'คืนสิทธิ์แล้ว'),
        () => widget.service.setStatus(a.id, suspend ? 'suspended' : 'active'));
  }

  /// เปลี่ยนสิทธิ์ (เฉพาะ superadmin): เลือกสิทธิ์ใหม่ → ยืนยัน → PUT role
  Future<void> _changeRole(AdminAccount a) async {
    const notes = {
      'customer': 'ไม่เห็นเมนูแอดมิน',
      'admin': 'เข้าเมนูแอดมิน (อนุมัติสินค้า ผู้ชนะ สมาชิก คูปอง ฯลฯ)',
      'superadmin': 'ทำได้ทุกอย่างของแอดมิน + ตั้ง/ถอดสิทธิ์ เปิดบัญชีที่ลบเอง ปิดบริการ',
    };
    final role = await showDialog<String>(
      context: context,
      builder: (context) => SimpleDialog(
        title: const Text('เปลี่ยนสิทธิ์'),
        children: [
          for (final e in AdminAccount.roleLabels.entries)
            SimpleDialogOption(
              key: ValueKey('role-${e.key}'),
              onPressed: e.key == a.role ? null : () => Navigator.pop(context, e.key),
              child: ListTile(
                contentPadding: EdgeInsets.zero,
                enabled: e.key != a.role,
                leading: Icon(e.key == a.role ? Icons.radio_button_checked : Icons.radio_button_unchecked),
                title: Text(e.value + (e.key == a.role ? ' (ปัจจุบัน)' : '')),
                subtitle: Text(notes[e.key]!),
              ),
            ),
        ],
      ),
    );
    if (role == null || !mounted) return;
    final label = AdminAccount.roleLabels[role]!;
    final ok = await confirmAdminAction(context,
        title: 'ตั้งเป็น$label',
        message: '${a.label}: ${a.roleLabel} → $label\n${notes[role]}',
        confirm: 'ตั้งเป็น$label',
        danger: role == 'customer' || role == 'superadmin');
    if (!ok) return;
    await _run('เปลี่ยนสิทธิ์เป็น$labelแล้ว', () => widget.service.setRole(a.id, role));
  }

  Future<void> _clearEmail(AdminAccount a) async {
    final ok = await confirmAdminAction(context,
        title: 'ล้างอีเมล',
        message: 'ล้างอีเมลของ ${a.label}? สมาชิกจะเข้าสู่ระบบด้วยอีเมลไม่ได้จนกว่าจะเพิ่มและยืนยันใหม่',
        confirm: 'ล้างอีเมล',
        danger: true);
    if (!ok) return;
    await _run('ล้างอีเมลแล้ว', () async {
      await widget.service.clearEmail(a.id);
      _email = null;
    });
  }

  @override
  Widget build(BuildContext context) {
    final a = _a;
    return Scaffold(
      appBar: AppBar(title: Text(a?.label ?? 'สมาชิก')),
      body: a == null
          ? (_error != null
              ? AdminMessage.error(_error!, onRetry: () {
                  setState(() => _error = null);
                  _load();
                })
              : const Center(child: CircularProgressIndicator()))
          : RefreshIndicator(onRefresh: _load, child: _content(a)),
    );
  }

  Widget _content(AdminAccount a) {
    final bp = context.bp;
    Widget row(String label, String value, {Widget? action}) => Padding(
          padding: const EdgeInsets.symmetric(vertical: 6),
          child: Row(crossAxisAlignment: CrossAxisAlignment.center, children: [
            SizedBox(width: 110, child: Text(label, style: TextStyle(color: bp.muted))),
            Expanded(child: SelectableText(value.isEmpty ? '-' : value, style: TextStyle(color: bp.text))),
            if (action != null) action,
          ]),
        );
    final stats = a.stats;
    return ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.all(16),
      children: [
        Wrap(spacing: 6, runSpacing: 6, children: [
          AdminChip(a.statusLabel, tone: a.isActive ? AdminTone.ok : AdminTone.bad),
          AdminChip(a.roleLabel, tone: a.isAdmin ? AdminTone.primary : AdminTone.muted),
          if (a.pinLocked) const AdminChip('PIN ถูกล็อก', tone: AdminTone.warn),
          if (!a.pinSet) const AdminChip('ยังไม่ตั้ง PIN'),
          if (a.marketingOptIn) const AdminChip('รับข่าวสาร', tone: AdminTone.ok),
          if (a.isSelf) const AdminChip('บัญชีของคุณ', tone: AdminTone.primary),
        ]),
        const SizedBox(height: 12),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Column(children: [
              row('เลขสมาชิก', '#${a.customerId}'),
              row('ชื่อ', a.fullName.isEmpty ? a.displayName : a.fullName),
              if (a.companyName.isNotEmpty) row('บริษัท', a.companyName),
              row('เบอร์', _phone ?? a.phoneMasked,
                  action: _phone == null
                      ? TextButton(
                          key: const ValueKey('reveal-phone'),
                          onPressed: _busy
                              ? null
                              : () => _run('แสดงเบอร์เต็มแล้ว (บันทึกการดูไว้)', () async {
                                    final phone = await widget.service.revealPhone(a.id);
                                    _phone = phone;
                                  }),
                          child: const Text('ดูเบอร์เต็ม'))
                      : IconButton(
                          tooltip: 'คัดลอกเบอร์',
                          icon: const Icon(Icons.copy, size: 18),
                          onPressed: () => Clipboard.setData(ClipboardData(text: _phone!)),
                        )),
              row('อีเมล', _email ?? (a.emailMasked.isEmpty ? '' : '${a.emailMasked}${a.emailVerified ? ' (ยืนยันแล้ว)' : ''}'),
                  action: a.emailMasked.isNotEmpty && _email == null
                      ? TextButton(
                          onPressed: _busy
                              ? null
                              : () => _run('แสดงอีเมลเต็มแล้ว (บันทึกการดูไว้)', () async {
                                    _email = await widget.service.revealEmail(a.id);
                                  }),
                          child: const Text('ดูอีเมลเต็ม'))
                      : null),
              if (a.address.isNotEmpty) row('ที่อยู่', a.address),
              if (a.taxNumber.isNotEmpty) row('เลขผู้เสียภาษี', a.taxNumber),
              row('เข้าใช้ล่าสุด', adminDate(a.lastLoginAt)),
              row('สมัครเมื่อ', adminDate(a.createdAt)),
              if (a.pinFailed > 0) row('PIN ผิด', '${a.pinFailed} ครั้ง'),
            ]),
          ),
        ),
        if (stats.isNotEmpty) ...[
          const SizedBox(height: 8),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Wrap(spacing: 16, runSpacing: 8, children: [
                for (final e in {'เสนอราคา': 'bids', 'ร่วมประมูล': 'auctions', 'ลงขาย': 'products', 'ชนะ': 'wins'}.entries)
                  Text('${e.key} ${stats.integer(e.value)}', style: TextStyle(color: bp.text)),
              ]),
            ),
          ),
        ],
        const SizedBox(height: 16),
        Text('คำสั่ง', style: TextStyle(color: bp.text, fontWeight: FontWeight.bold)),
        const SizedBox(height: 8),
        if (a.pinLocked || a.pinFailed > 0)
          _action(Icons.lock_open, 'ปลดล็อก PIN', 'ล้างจำนวนครั้งที่กรอกผิด',
              () => _run('ปลดล็อก PIN แล้ว', () => widget.service.unlockPin(a.id))),
        if (!a.isSelf) ...[
          // ตั้ง/ถอดสิทธิ์: เฉพาะ superadmin และบัญชีที่ใช้งานอยู่ (ไม่ active เซิร์ฟเวอร์ตอบ ACCOUNT_NOT_ACTIVE)
          if (_superAdmin && a.isActive)
            _action(Icons.admin_panel_settings_outlined, 'เปลี่ยนสิทธิ์', 'ตอนนี้: ${a.roleLabel}', () => _changeRole(a)),
          // ระงับ: ระงับ superadmin ได้เฉพาะ superadmin
          if (a.isActive && (!a.isSuperAdmin || _superAdmin))
            _action(Icons.block, 'ระงับบัญชี', 'ออกจากระบบทุกเครื่องทันที', () => _toggleSuspend(a), danger: true),
          // บัญชีที่แอดมินระงับ แอดมินปกติคืนสิทธิ์ได้
          if (a.status == 'suspended')
            _action(Icons.check_circle_outline, 'คืนสิทธิ์บัญชี', null, () => _toggleSuspend(a)),
          // บัญชีที่สมาชิกลบเอง เปิดคืนได้เฉพาะ superadmin
          if (a.isDeleted && _superAdmin)
            _action(Icons.restore, 'เปิดบัญชีที่สมาชิกลบเอง', 'สมาชิกกลับมาใช้เบอร์เดิมได้', () => _toggleSuspend(a)),
        ],
        if (a.emailMasked.isNotEmpty)
          _action(Icons.alternate_email, 'ล้างอีเมล', 'สมาชิกต้องเพิ่มและยืนยันอีเมลใหม่', () => _clearEmail(a),
              danger: true),
      ],
    );
  }

  Widget _action(IconData icon, String title, String? subtitle, VoidCallback onTap, {bool danger = false}) {
    final color = danger ? context.bp.bad : context.bp.text;
    return Card(
      child: ListTile(
        enabled: !_busy,
        leading: Icon(icon, color: color),
        title: Text(title, style: TextStyle(color: color)),
        subtitle: subtitle == null ? null : Text(subtitle, style: TextStyle(color: context.bp.muted)),
        onTap: onTap,
      ),
    );
  }
}
