// แอดมิน: ตั้งค่าระบบ (ทาง cm-api · กล่อง SV SM VR ของ flow ขั้น 6 · gaps ข้อ 8)
// เปิด/ปิดบริการ + เบอร์ยกเว้น (ปิดบริการเฉพาะ superadmin · can_close) · หยุด/เปิดส่ง SMS (OTP) · เวอร์ชันแอปที่บังคับ/แนะนำให้อัปเดต
// ใช้ได้แม้ปิดบริการอยู่ (เซิร์ฟเวอร์ไม่กันกลุ่มนี้) · logic ตัวเดียวกับเว็บหลังบ้าน
import 'package:flutter/material.dart';

import 'package:e_auction/core/app_error.dart';
import 'package:e_auction/services/admin/admin_system_service.dart';
import 'package:e_auction/theme/bid_palette.dart';
import 'package:e_auction/views/first_page/admin_dashboard/admin_widgets.dart';

class AdminSystemPage extends StatefulWidget {
  const AdminSystemPage({super.key, this.service = const AdminSystemService()});

  final AdminSystemService service;

  @override
  State<AdminSystemPage> createState() => _AdminSystemPageState();
}

class _AdminSystemPageState extends State<AdminSystemPage> {
  ServiceState? _service;
  SmsState? _sms;
  AppVersionState? _version;
  Object? _error;
  bool _loading = true;
  bool _busy = false;

  final _iosMin = TextEditingController();
  final _iosLatest = TextEditingController();
  final _androidMin = TextEditingController();
  final _androidLatest = TextEditingController();
  final _message = TextEditingController();
  final _versionForm = GlobalKey<FormState>();

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    for (final c in [_iosMin, _iosLatest, _androidMin, _androidLatest, _message]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _load() async {
    setState(() {
      _loading = _service == null;
      _error = null;
    });
    try {
      final results = await Future.wait([widget.service.service(), widget.service.sms(), widget.service.appVersion()]);
      if (!mounted) return;
      setState(() {
        _service = results[0] as ServiceState;
        _sms = results[1] as SmsState;
        _setVersion(results[2] as AppVersionState);
      });
    } catch (error) {
      if (mounted) setState(() => _error = error);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  void _setVersion(AppVersionState v) {
    _version = v;
    _iosMin.text = v.ios.min;
    _iosLatest.text = v.ios.latest;
    _androidMin.text = v.android.min;
    _androidLatest.text = v.android.latest;
    _message.text = v.message;
  }

  /// ทำคำสั่ง 1 อย่าง กันกดซ้ำ แสดงผล/ข้อผิดพลาด
  Future<void> _run(Future<void> Function() action, String done) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await action();
      if (mounted) showAdminDone(context, done);
    } catch (error) {
      if (mounted) showAppError(context, error);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  /// SV: เปิด/ปิดบริการ (ยืนยันก่อน)
  Future<void> _toggleService(bool open) async {
    final s = _service!;
    final ok = await confirmAdminAction(
      context,
      title: open ? 'เปิดบริการ' : 'ปิดบริการ',
      message: open
          ? 'ผู้ใช้ทุกคนกลับมาใช้แอปได้ตามปกติ'
          : 'ผู้ใช้จะเห็นหน้าปิดปรับปรุงและใช้งานไม่ได้ ยกเว้นแอดมินและเบอร์ยกเว้น ${s.allowCount} เบอร์',
      confirm: open ? 'เปิดบริการ' : 'ปิดบริการ',
      danger: !open,
    );
    if (!ok || !mounted) return;
    await _run(() async {
      final next = await widget.service.setService(open: open);
      if (mounted) setState(() => _service = next);
    }, open ? 'เปิดบริการแล้ว' : 'ปิดบริการแล้ว');
  }

  /// SV: เพิ่มเบอร์ยกเว้น (ทีละเบอร์หรือหลายเบอร์คั่นจุลภาค) · เบอร์เดิมคงอยู่ ไม่ต้องพิมพ์ใหม่
  Future<void> _addAllow() async {
    final value = await promptAdminText(
      context,
      title: 'เพิ่มเบอร์ยกเว้น',
      message: 'ตอนปิดบริการ เบอร์นี้ยังเข้าใช้แอปได้ · เพิ่มหลายเบอร์คั่นด้วยจุลภาค',
      label: 'เบอร์ เช่น 0811111111',
      confirm: 'เพิ่ม',
      validator: (v) {
        final phones = parsePhones(v);
        if (phones == null) return 'เบอร์ต้องเป็นตัวเลข 10 หลักขึ้นต้นด้วย 0';
        if (phones.isEmpty) return 'กรุณากรอกเบอร์';
        return null;
      },
    );
    if (value == null || !mounted) return;
    await _run(() async {
      final next = await widget.service.setService(open: _service!.open, add: parsePhones(value)!);
      if (mounted) setState(() => _service = next);
    }, 'เพิ่มเบอร์ยกเว้นแล้ว');
  }

  /// SV: ลบเบอร์ยกเว้นทีละเบอร์ (ยืนยันก่อน) · เบอร์อื่นคงเดิม
  Future<void> _removeAllow(AllowItem item) async {
    final ok = await confirmAdminAction(
      context,
      title: 'ลบเบอร์ยกเว้น',
      message: '${item.masked}\nตอนปิดบริการ เบอร์นี้จะเข้าใช้แอปไม่ได้',
      confirm: 'ลบเบอร์',
      danger: true,
    );
    if (!ok || !mounted) return;
    await _run(() async {
      final next = await widget.service.setService(open: _service!.open, remove: [item.key]);
      if (mounted) setState(() => _service = next);
    }, 'ลบเบอร์ยกเว้นแล้ว');
  }

  /// SV (เซิร์ฟเวอร์รุ่นเก่าที่ไม่มี allow_items): แทนรายการเบอร์ยกเว้นทั้งหมด
  Future<void> _editAllowList() async {
    final value = await promptAdminText(
      context,
      title: 'เบอร์ยกเว้น',
      message: 'กรอกเบอร์ 10 หลัก คั่นด้วยจุลภาค · แทนรายการเดิมทั้งหมด · เว้นว่าง = ล้างรายการ',
      label: 'เบอร์ เช่น 0811111111, 0822222222',
      confirm: 'บันทึก',
      validator: (v) => parsePhones(v) == null ? 'เบอร์ต้องเป็นตัวเลข 10 หลักขึ้นต้นด้วย 0' : null,
    );
    if (value == null || !mounted) return;
    await _run(() async {
      final next = await widget.service.setService(open: _service!.open, allow: parsePhones(value)!);
      if (mounted) setState(() => _service = next);
    }, 'บันทึกเบอร์ยกเว้นแล้ว');
  }

  /// SM: หยุด/เปิดส่ง SMS · หยุดต้องใส่เหตุผล
  Future<void> _toggleSms(bool pause) async {
    String? reason;
    if (pause) {
      reason = await promptAdminText(
        context,
        title: 'หยุดส่ง SMS',
        message: 'ระหว่างหยุด ผู้ใช้จะขอรหัส OTP ทาง SMS ไม่ได้ (เข้าด้วย PIN/อีเมลยังได้)',
        label: 'เหตุผล',
        confirm: 'หยุดส่ง',
        maxLength: 200,
        validator: (v) => v.length < 3 ? 'กรุณาใส่เหตุผลอย่างน้อย 3 ตัวอักษร' : null,
      );
      if (reason == null || !mounted) return;
    } else {
      final ok = await confirmAdminAction(context,
          title: 'เปิดส่ง SMS', message: 'กลับมาส่งรหัส OTP ทาง SMS ตามปกติ', confirm: 'เปิดส่ง');
      if (!ok || !mounted) return;
    }
    await _run(() async {
      final next = await widget.service.setSms(paused: pause, reason: reason);
      if (mounted) setState(() => _sms = next);
    }, pause ? 'หยุดส่ง SMS แล้ว' : 'เปิดส่ง SMS แล้ว');
  }

  /// VR: บันทึกเวอร์ชันทั้งชุด
  Future<void> _saveVersion() async {
    if (!(_versionForm.currentState?.validate() ?? false)) return;
    await _run(() async {
      final next = await widget.service.setAppVersion(
        iosMin: _iosMin.text,
        iosLatest: _iosLatest.text,
        androidMin: _androidMin.text,
        androidLatest: _androidLatest.text,
        message: _message.text,
        // ลิงก์สโตร์ไม่มีช่องในแอป ส่งค่าเดิมกลับ ไม่ให้กลายเป็น null
        iosStoreUrl: _version?.ios.storeUrl,
        androidStoreUrl: _version?.android.storeUrl,
      );
      if (mounted) setState(() => _setVersion(next));
    }, 'บันทึกเวอร์ชันแล้ว');
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('ตั้งค่าระบบ')),
      body: RefreshIndicator(
        onRefresh: _load,
        child: _loading
            ? const Center(child: CircularProgressIndicator())
            : _error != null
                ? AdminMessage.error(_error!, onRetry: _load)
                : ListView(
                    physics: const AlwaysScrollableScrollPhysics(),
                    padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
                    children: [_serviceCard(), _smsCard(), _versionCard()],
                  ),
      ),
    );
  }

  Widget _card({required String title, required IconData icon, required List<Widget> children}) {
    final bp = context.bp;
    return Card(
      margin: const EdgeInsets.only(top: 12),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Icon(icon, color: bp.primary),
            const SizedBox(width: 8),
            Text(title, style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16, color: bp.text)),
          ]),
          const SizedBox(height: 8),
          ...children,
        ]),
      ),
    );
  }

  Widget _serviceCard() {
    final bp = context.bp;
    final s = _service!;
    return _card(title: 'เปิด/ปิดบริการ', icon: Icons.power_settings_new, children: [
      // ปิดบริการ (เปิด → ปิด) เฉพาะ superadmin: แอดมินปกติไม่เห็นสวิตช์ · เปิดคืนตอนปิดอยู่ แอดมินปกติทำได้
      if (s.open && !s.canClose)
        ListTile(
          key: const ValueKey('system-service-open-readonly'),
          contentPadding: EdgeInsets.zero,
          leading: Icon(Icons.check_circle, color: bp.ok),
          title: Text('เปิดให้บริการ', style: TextStyle(color: bp.ok, fontWeight: FontWeight.w600)),
          subtitle: Text('ปิดบริการได้เฉพาะ superadmin', style: TextStyle(color: bp.muted, fontSize: 12)),
        )
      else
        SwitchListTile(
          key: const ValueKey('system-service-open'),
          contentPadding: EdgeInsets.zero,
          value: s.open,
          onChanged: _busy ? null : _toggleService,
          title: Text(s.open ? 'เปิดให้บริการ' : 'ปิดปรับปรุงอยู่', style: TextStyle(color: s.open ? bp.ok : bp.bad, fontWeight: FontWeight.w600)),
          subtitle: Text('ปิดแล้วผู้ใช้เห็นหน้าปิดปรับปรุง แอดมินยังเข้าได้', style: TextStyle(color: bp.muted, fontSize: 12)),
        ),
      if (!s.supportsItemEdit) ...[
        Text('เบอร์ยกเว้น ${s.allowCount} เบอร์${s.allowMasked.isEmpty ? '' : ': ${s.allowMasked.join(', ')}'}',
            style: TextStyle(color: bp.muted)),
        Align(
          alignment: Alignment.centerRight,
          child: TextButton.icon(
            key: const ValueKey('system-allow-edit'),
            onPressed: _busy ? null : _editAllowList,
            icon: const Icon(Icons.edit),
            label: const Text('แก้เบอร์ยกเว้น'),
          ),
        ),
      ] else ...[
        Text('เบอร์ยกเว้น ${s.allowItems.length} เบอร์ (ยังเข้าใช้ได้ตอนปิดบริการ)', style: TextStyle(color: bp.muted)),
        for (final (i, item) in s.allowItems.indexed)
          ListTile(
            key: ValueKey('system-allow-item-$i'),
            dense: true,
            contentPadding: EdgeInsets.zero,
            leading: Icon(Icons.phone_iphone, color: bp.muted, size: 20),
            title: Text(item.masked, style: TextStyle(color: bp.text)),
            trailing: IconButton(
              key: ValueKey('system-allow-remove-$i'),
              tooltip: 'ลบเบอร์',
              icon: Icon(Icons.remove_circle_outline, color: bp.bad),
              onPressed: _busy ? null : () => _removeAllow(item),
            ),
          ),
        Align(
          alignment: Alignment.centerRight,
          child: TextButton.icon(
            key: const ValueKey('system-allow-add'),
            onPressed: _busy ? null : _addAllow,
            icon: const Icon(Icons.add),
            label: const Text('เพิ่มเบอร์'),
          ),
        ),
      ],
    ]);
  }

  Widget _smsCard() {
    final bp = context.bp;
    final s = _sms!;
    return _card(title: 'การส่ง SMS (OTP)', icon: Icons.sms_outlined, children: [
      SwitchListTile(
        key: const ValueKey('system-sms-on'),
        contentPadding: EdgeInsets.zero,
        value: !s.paused,
        onChanged: _busy ? null : (on) => _toggleSms(!on),
        title: Text(s.paused ? 'หยุดส่งอยู่' : 'ส่งตามปกติ', style: TextStyle(color: s.paused ? bp.bad : bp.ok, fontWeight: FontWeight.w600)),
        subtitle: s.paused
            ? Text('เหตุผล: ${s.reason.isEmpty ? '-' : s.reason}\nเมื่อ ${adminDate(s.pausedAt)}${s.pausedBy.isEmpty ? '' : ' โดย ${s.pausedBy}'}',
                style: TextStyle(color: bp.muted, fontSize: 12))
            : null,
      ),
      Wrap(spacing: 6, runSpacing: 6, children: [
        AdminChip(s.realSending ? 'ส่งจริง' : 'ไม่ส่งจริง (ทดสอบ)', tone: s.realSending ? AdminTone.ok : AdminTone.warn),
        if (s.driver.isNotEmpty) AdminChip('ผู้ให้บริการ: ${s.driver}'),
        AdminChip('ขอ OTP วันนี้ ${s.otpToday}'),
        AdminChip('ส่ง SMS วันนี้ ${s.smsToday}'),
      ]),
    ]);
  }

  Widget _versionCard() {
    final bp = context.bp;
    final v = _version!;
    String? check(String? text, {TextEditingController? min}) {
      final t = (text ?? '').trim();
      if (t.isEmpty) return null;
      if (!AdminSystemService.versionPattern.hasMatch(t)) return 'รูปแบบ x.y.z เช่น 1.2.0';
      if (min != null && min.text.trim().isNotEmpty && compareVersions(min.text.trim(), t) > 0) {
        return 'ต้องไม่ต่ำกว่าเวอร์ชันขั้นต่ำ';
      }
      return null;
    }

    Widget field(String label, TextEditingController c, String key, {TextEditingController? min}) => Expanded(
          child: TextFormField(
            key: ValueKey(key),
            controller: c,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            decoration: InputDecoration(labelText: label, isDense: true),
            validator: (t) => check(t, min: min),
          ),
        );

    return _card(title: 'เวอร์ชันแอป', icon: Icons.system_update, children: [
      Text('ต่ำกว่าขั้นต่ำ = บังคับอัปเดต · ต่ำกว่าล่าสุด = แนะนำให้อัปเดต · เว้นว่าง = ไม่ตรวจ',
          style: TextStyle(color: bp.muted, fontSize: 12)),
      Form(
        key: _versionForm,
        child: Column(children: [
          const SizedBox(height: 8),
          Align(alignment: Alignment.centerLeft, child: Text('iOS', style: TextStyle(color: bp.text, fontWeight: FontWeight.w600))),
          Row(children: [
            field('ขั้นต่ำ', _iosMin, 'version-ios-min'),
            const SizedBox(width: 12),
            field('ล่าสุด', _iosLatest, 'version-ios-latest', min: _iosMin),
          ]),
          const SizedBox(height: 12),
          Align(alignment: Alignment.centerLeft, child: Text('Android', style: TextStyle(color: bp.text, fontWeight: FontWeight.w600))),
          Row(children: [
            field('ขั้นต่ำ', _androidMin, 'version-android-min'),
            const SizedBox(width: 12),
            field('ล่าสุด', _androidLatest, 'version-android-latest', min: _androidMin),
          ]),
          const SizedBox(height: 12),
          TextFormField(
            key: const ValueKey('version-message'),
            controller: _message,
            maxLines: 2,
            maxLength: 300,
            decoration: const InputDecoration(labelText: 'ข้อความถึงผู้ใช้ (ไม่บังคับ)'),
          ),
        ]),
      ),
      if (v.ios.effectiveStoreUrl.isNotEmpty || v.android.effectiveStoreUrl.isNotEmpty)
        Text('ลิงก์สโตร์ตั้งที่เซิร์ฟเวอร์', style: TextStyle(color: bp.faint, fontSize: 12)),
      const SizedBox(height: 8),
      Align(
        alignment: Alignment.centerRight,
        child: ElevatedButton(
          key: const ValueKey('version-save'),
          onPressed: _busy ? null : _saveVersion,
          child: const Text('บันทึกเวอร์ชัน'),
        ),
      ),
    ]);
  }
}

/// "0811111111, 082-222-2222" → ['0811111111', '0822222222'] · ว่าง = [] · มีเบอร์ผิด = null
List<String>? parsePhones(String text) {
  final out = <String>[];
  for (final raw in text.split(RegExp(r'[,\s]+'))) {
    final p = raw.replaceAll('-', '');
    if (p.isEmpty) continue;
    if (!RegExp(r'^0\d{9}$').hasMatch(p)) return null;
    if (!out.contains(p)) out.add(p);
  }
  return out;
}

/// เทียบ x.y.z: ลบ = a ต่ำกว่า b
int compareVersions(String a, String b) {
  final pa = a.split('.').map((e) => int.tryParse(e) ?? 0).toList();
  final pb = b.split('.').map((e) => int.tryParse(e) ?? 0).toList();
  for (var i = 0; i < 3; i++) {
    final d = (i < pa.length ? pa[i] : 0) - (i < pb.length ? pb[i] : 0);
    if (d != 0) return d;
  }
  return 0;
}
