// แอดมิน: ตั้งค่าอีเมล SMS Push ERP และข้อมูลลูกค้า (ทาง cm-api · เฉพาะ superadmin · กล่อง CG CE CT CF ของ flow ขั้น 6)
// เท่ากับหน้า "ตั้งค่าระบบ" ในเว็บหลังบ้าน cm-api · ใช้แทนการแก้ .env ตอนติดตั้งลูกค้าใหม่
// ค่าใน .env บนเซิร์ฟเวอร์ชนะเสมอ (ช่องนั้นล็อก) · ค่าลับไม่ส่งมาที่แอป เว้นว่าง = ไม่เปลี่ยน
import 'dart:convert';
import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'package:e_auction/core/app_error.dart';
import 'package:e_auction/services/admin/admin_system_config_service.dart';
import 'package:e_auction/theme/bid_palette.dart';
import 'package:e_auction/views/first_page/admin_dashboard/admin_widgets.dart';

/// เลือกไฟล์ service account (คืนเนื้อไฟล์ หรือ null เมื่อยกเลิก) · test ส่งตัวปลอมแทน
typedef PickJsonFile = Future<List<int>?> Function();

/// เลือกไฟล์จากเครื่องด้วย file_picker (FileType.any เพราะ Android บางเครื่องไม่รู้จักชนิด .json)
Future<List<int>?> pickJsonFileFromDevice() async {
  final result = await FilePicker.platform.pickFiles(type: FileType.any, withData: true);
  final file = result?.files.singleOrNull;
  if (file == null) return null;
  if (file.bytes != null) return file.bytes;
  return file.path == null ? null : File(file.path!).readAsBytes();
}

class AdminSystemConfigPage extends StatefulWidget {
  const AdminSystemConfigPage({super.key, this.service = const AdminSystemConfigService(), this.pickJsonFile});

  static const title = 'ตั้งค่าอีเมล SMS Push ERP';

  final AdminSystemConfigService service;

  /// null = ใช้ [pickJsonFileFromDevice]
  final PickJsonFile? pickJsonFile;

  @override
  State<AdminSystemConfigPage> createState() => _AdminSystemConfigPageState();
}

class _AdminSystemConfigPageState extends State<AdminSystemConfigPage> {
  List<ConfigGroup> _groups = [];
  bool _loading = true;
  Object? _error;

  /// กลุ่มที่กำลังทดสอบ/อัปโหลด
  final Set<String> _busy = {};

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = _groups.isEmpty;
      _error = null;
    });
    try {
      final groups = await widget.service.groups();
      if (mounted) setState(() => _groups = groups);
    } catch (error) {
      if (mounted) {
        setState(() {
          _error = error;
          _groups = [];
        });
      }
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  void _replace(ConfigGroup g) => setState(() => _groups = [for (final x in _groups) x.group == g.group ? g : x]);

  void _showBad(String text) {
    ScaffoldMessenger.maybeOf(context)
      ?..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(text), backgroundColor: context.bp.bad));
  }

  Future<void> _edit(ConfigGroup g) async {
    final result = await Navigator.push<ConfigSaveResult>(
      context,
      MaterialPageRoute(builder: (_) => AdminSystemConfigEditPage(group: g, service: widget.service)),
    );
    if (result == null || !mounted) return;
    _replace(result.group);
    showAdminDone(context, result.summary);
  }

  Future<void> _test(ConfigGroup g) async {
    String? to;
    if (g.group == 'mail') {
      to = await promptAdminText(
        context,
        title: 'ส่งอีเมลทดสอบ',
        message: 'ใช้ค่าที่บันทึกแล้ว ส่งทันทีไม่ผ่านคิว',
        label: 'อีเมลผู้รับ',
        confirm: 'ส่ง',
        validator: (v) => _emailPattern.hasMatch(v) ? null : 'รูปแบบอีเมลไม่ถูกต้อง',
      );
      if (to == null || !mounted) return;
    }
    setState(() => _busy.add(g.group));
    try {
      final r = await widget.service.test(g.group, to: to);
      if (!mounted) return;
      await showDialog<void>(
        context: context,
        builder: (context) => AlertDialog(
          key: const ValueKey('config-test-result'),
          icon: Icon(r.ok ? Icons.check_circle : Icons.error, color: r.ok ? context.bp.ok : context.bp.bad, size: 40),
          title: Text(r.ok ? 'ทดสอบผ่าน' : 'ทดสอบไม่ผ่าน'),
          content: Text(r.message),
          actions: [TextButton(onPressed: () => Navigator.pop(context), child: const Text('ปิด'))],
        ),
      );
    } catch (error) {
      if (mounted) showAppError(context, error);
    } finally {
      if (mounted) setState(() => _busy.remove(g.group));
    }
  }

  Future<void> _uploadFromFile(ConfigGroup g) async {
    List<int>? bytes;
    try {
      bytes = await (widget.pickJsonFile ?? pickJsonFileFromDevice)();
    } catch (error) {
      if (mounted) showAppError(context, error);
      return;
    }
    if (bytes == null || !mounted) return;
    if (bytes.length > AdminSystemConfigService.maxServiceAccountBytes) {
      return _showBad('ไฟล์ใหญ่เกิน 20KB ไม่ใช่ไฟล์ service account');
    }
    final String text;
    try {
      text = utf8.decode(bytes);
    } on FormatException {
      return _showBad('อ่านไฟล์ไม่ได้ ต้องเป็นไฟล์ JSON');
    }
    await _upload(g, text);
  }

  Future<void> _uploadFromPaste(ConfigGroup g) async {
    final text = await showDialog<String>(context: context, builder: (_) => const _PasteJsonDialog());
    if (text == null || !mounted) return;
    if (text.trim().isEmpty) return _showBad('ยังไม่ได้วาง JSON');
    await _upload(g, text);
  }

  Future<void> _upload(ConfigGroup g, String text) async {
    setState(() => _busy.add(g.group));
    try {
      final r = await widget.service.uploadServiceAccount(text);
      if (!mounted) return;
      _replace(r.group);
      final sa = r.group.serviceAccount;
      showAdminDone(context, 'อัปโหลด service account แล้ว${sa?.projectId == null ? '' : ' (project ${sa!.projectId})'}');
    } catch (error) {
      if (mounted) showAppError(context, error);
    } finally {
      if (mounted) setState(() => _busy.remove(g.group));
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text(AdminSystemConfigPage.title)),
      body: RefreshIndicator(
        onRefresh: _load,
        child: _loading
            ? const Center(child: CircularProgressIndicator())
            : _error != null
                ? AdminMessage.error(_error!, onRetry: _load)
                : ListView(
                    physics: const AlwaysScrollableScrollPhysics(),
                    padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
                    children: [
                      Padding(
                        padding: const EdgeInsets.only(top: 4),
                        child: Text(
                          'ค่าที่ตั้งใน .env บนเซิร์ฟเวอร์ใช้ก่อนเสมอ (ช่องนั้นแก้ที่นี่ไม่ได้) · บันทึกแล้วมีผลกับคำขอถัดไปทันที',
                          style: TextStyle(color: context.bp.muted, fontSize: 12),
                        ),
                      ),
                      for (final g in _groups) _groupCard(g),
                    ],
                  ),
      ),
    );
  }

  static AdminTone _tone(ConfigStatus s) => switch (s) {
        ConfigStatus.set => AdminTone.ok,
        ConfigStatus.env || ConfigStatus.file => AdminTone.primary,
        ConfigStatus.unset => AdminTone.warn,
        ConfigStatus.defaults => AdminTone.muted,
      };

  static IconData _icon(String group) => switch (group) {
        'mail' => Icons.email_outlined,
        'sms' => Icons.sms_outlined,
        'push' => Icons.notifications_active_outlined,
        'notify' => Icons.notifications_outlined,
        'erp' => Icons.hub_outlined,
        _ => Icons.business_outlined,
      };

  Widget _groupCard(ConfigGroup g) {
    final bp = context.bp;
    final busy = _busy.contains(g.group);
    final canEdit = g.fields.any((f) => f.editable);
    return Card(
      key: ValueKey('config-group-${g.group}'),
      margin: const EdgeInsets.only(top: 12),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Icon(_icon(g.group), color: bp.primary),
            const SizedBox(width: 8),
            Expanded(child: Text(g.label, style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16, color: bp.text))),
            if (g.unsetCount > 0) AdminChip('ยังไม่ตั้ง ${g.unsetCount}', tone: AdminTone.warn),
          ]),
          if (g.updatedAt != null)
            Padding(
              padding: const EdgeInsets.only(top: 2),
              child: Text('แก้ล่าสุด ${adminDate(g.updatedAt)}', style: TextStyle(color: bp.faint, fontSize: 12)),
            ),
          if (g.help != null)
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Text(g.help!, style: TextStyle(color: bp.muted, fontSize: 12)),
            ),
          if (g.targetsFromEnv)
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Text('ปลายทาง ERP ตั้งใน .env ทั้งชุด (INTEGRATION_PUSH_TARGETS) แก้ที่นี่ไม่ได้',
                  style: TextStyle(color: bp.muted, fontSize: 12)),
            ),
          const SizedBox(height: 4),
          for (final f in g.fields)
            if (!f.isServiceAccount) _fieldRow(g, f),
          if (g.serviceAccount != null) _serviceAccount(g, g.serviceAccount!, busy),
          Wrap(alignment: WrapAlignment.end, spacing: 4, children: [
            if (g.testable)
              TextButton.icon(
                key: ValueKey('config-test-${g.group}'),
                onPressed: busy ? null : () => _test(g),
                icon: busy
                    ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2))
                    : const Icon(Icons.science_outlined),
                label: const Text('ทดสอบ'),
              ),
            if (canEdit)
              TextButton.icon(
                key: ValueKey('config-edit-${g.group}'),
                onPressed: busy ? null : () => _edit(g),
                icon: const Icon(Icons.edit_outlined),
                label: const Text('แก้ไข'),
              ),
          ]),
        ]),
      ),
    );
  }

  Widget _fieldRow(ConfigGroup g, ConfigField f) {
    final bp = context.bp;
    final note = f.locked ? (f.lockedReason ?? 'ตั้งใน .env (แก้ที่นี่ไม่ได้)') : null;
    return Padding(
      key: ValueKey('config-field-${g.group}-${f.key}'),
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(f.label, style: TextStyle(color: bp.text, fontWeight: FontWeight.w600)),
            Text(f.display, style: TextStyle(color: bp.muted, fontSize: 13)),
            if (note != null) Text(note, style: TextStyle(color: bp.faint, fontSize: 11)),
          ]),
        ),
        const SizedBox(width: 8),
        AdminChip(f.status.label, tone: _tone(f.status)),
      ]),
    );
  }

  Widget _serviceAccount(ConfigGroup g, ServiceAccountInfo sa, bool busy) {
    final bp = context.bp;
    final status = switch (sa.source) {
      'file' => ConfigStatus.file,
      'database' => ConfigStatus.set,
      _ => ConfigStatus.unset,
    };
    return Padding(
      key: const ValueKey('config-service-account'),
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('Service account (ไฟล์ JSON ของ Firebase)', style: TextStyle(color: bp.text, fontWeight: FontWeight.w600)),
              Text(sa.sourceLabel, style: TextStyle(color: bp.muted, fontSize: 13)),
              if (sa.projectId != null) Text('project: ${sa.projectId}', style: TextStyle(color: bp.muted, fontSize: 12)),
              if (sa.clientEmail != null) Text(sa.clientEmail!, style: TextStyle(color: bp.muted, fontSize: 12)),
              if (sa.source == 'file')
                Text('มีไฟล์บนเซิร์ฟเวอร์อยู่แล้ว ระบบใช้ไฟล์นั้นก่อน อัปโหลดที่นี่จะยังไม่มีผล',
                    style: TextStyle(color: bp.faint, fontSize: 11)),
            ]),
          ),
          const SizedBox(width: 8),
          AdminChip(status.label, tone: _tone(status)),
        ]),
        Wrap(spacing: 4, children: [
          TextButton.icon(
            key: const ValueKey('config-sa-file'),
            onPressed: busy ? null : () => _uploadFromFile(g),
            icon: const Icon(Icons.upload_file),
            label: const Text('เลือกไฟล์ JSON'),
          ),
          TextButton.icon(
            key: const ValueKey('config-sa-paste'),
            onPressed: busy ? null : () => _uploadFromPaste(g),
            icon: const Icon(Icons.content_paste),
            label: const Text('วาง JSON'),
          ),
        ]),
      ]),
    );
  }
}

/// ป๊อปอัปวาง JSON (ถือ controller เอง ปิดเมื่อป๊อปอัปหายจริง ไม่ใช่ตอนกำลังเลื่อนปิด)
class _PasteJsonDialog extends StatefulWidget {
  const _PasteJsonDialog();

  @override
  State<_PasteJsonDialog> createState() => _PasteJsonDialogState();
}

class _PasteJsonDialogState extends State<_PasteJsonDialog> {
  final _controller = TextEditingController();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('วาง JSON ของ service account'),
      content: SizedBox(
        width: double.maxFinite,
        child: TextField(
          key: const ValueKey('config-sa-json'),
          controller: _controller,
          minLines: 6,
          maxLines: 10,
          autocorrect: false,
          enableSuggestions: false,
          style: const TextStyle(fontFamily: 'monospace', fontSize: 12),
          decoration: const InputDecoration(hintText: '{"type": "service_account", ...}', border: OutlineInputBorder()),
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('ยกเลิก')),
        TextButton(onPressed: () => Navigator.pop(context, _controller.text), child: const Text('อัปโหลด')),
      ],
    );
  }
}

final _emailPattern = RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$');

/// แก้ค่าของ 1 กลุ่ม · ส่งเฉพาะช่องที่เปลี่ยน · คืน [ConfigSaveResult] เมื่อบันทึกสำเร็จ
class AdminSystemConfigEditPage extends StatefulWidget {
  const AdminSystemConfigEditPage({super.key, required this.group, this.service = const AdminSystemConfigService()});

  final ConfigGroup group;
  final AdminSystemConfigService service;

  @override
  State<AdminSystemConfigEditPage> createState() => _AdminSystemConfigEditPageState();
}

class _AdminSystemConfigEditPageState extends State<AdminSystemConfigEditPage> {
  final _form = GlobalKey<FormState>();
  final Map<String, TextEditingController> _text = {};
  final Map<String, Object?> _other = {};
  final Set<String> _clear = {};
  bool _saving = false;

  /// ค่ายอีเมลที่เลือก (ไม่ส่งเซิร์ฟเวอร์ ใช้เติมช่องให้)
  String? _preset;

  ConfigGroup get g => widget.group;

  @override
  void initState() {
    super.initState();
    _preset = g.presetOf(g.preset)?.key;
    for (final f in g.fields) {
      if (!f.editable) continue;
      switch (f.type) {
        case 'bool':
          _other[f.key] = f.value == true;
        case 'select':
          _other[f.key] = f.text;
        default:
          // ค่าลับเริ่มว่างเสมอ (เซิร์ฟเวอร์ไม่ส่งค่ามา)
          _text[f.key] = TextEditingController(text: f.secret ? '' : f.text);
      }
    }
  }

  @override
  void dispose() {
    for (final c in _text.values) {
      c.dispose();
    }
    super.dispose();
  }

  /// เลือกค่ายอีเมล → เติม host พอร์ต การเข้ารหัส (ช่องที่ล็อกด้วย .env ไม่แตะ) · custom ไม่เติม
  void _applyPreset(String? key) {
    final p = g.presetOf(key);
    setState(() {
      _preset = key;
      if (p == null || p.host == null) return;
      bool editable(String k) => g.field(k)?.editable ?? false;
      if (editable('host')) _text['host']?.text = p.host!;
      if (editable('port') && p.port != null) _text['port']?.text = '${p.port}';
      if (editable('encryption') && p.encryption != null) _other['encryption'] = p.encryption;
    });
  }

  Widget _presetPicker() {
    final help = g.presetOf(_preset)?.help ?? 'เลือกค่ายเพื่อเติม host พอร์ต และการเข้ารหัสให้ แล้วแก้ทีละช่องต่อได้';
    return DropdownButtonFormField<String>(
      key: const ValueKey('config-input-preset'),
      value: _preset,
      isExpanded: true,
      decoration: InputDecoration(labelText: 'ค่ายอีเมล', helperText: help, helperMaxLines: 4),
      hint: const Text('เลือกค่ายอีเมล'),
      items: [for (final p in g.presets) DropdownMenuItem(value: p.key, child: Text(p.label, overflow: TextOverflow.ellipsis))],
      onChanged: _applyPreset,
    );
  }

  Future<void> _save() async {
    if (!(_form.currentState?.validate() ?? true)) return;
    final edited = <String, Object?>{for (final e in _text.entries) e.key: e.value.text, ..._other};
    final d = g.diff(edited, clear: _clear);
    if (d.values.isEmpty && d.clear.isEmpty) {
      ScaffoldMessenger.maybeOf(context)
        ?..hideCurrentSnackBar()
        ..showSnackBar(const SnackBar(content: Text('ไม่มีค่าที่เปลี่ยน')));
      return;
    }
    if (d.clear.isNotEmpty) {
      final names = d.clear.map((k) => g.field(k)?.label ?? k).join(', ');
      final ok = await confirmAdminAction(context,
          title: 'ล้างค่าลับ', message: 'ล้างค่า $names ที่ตั้งไว้? ต้องกรอกใหม่ถ้าจะใช้อีก', confirm: 'ล้างค่า', danger: true);
      if (!ok || !mounted) return;
    }
    setState(() => _saving = true);
    try {
      final r = await widget.service.save(g.group, values: d.values, clear: d.clear);
      if (mounted) Navigator.pop(context, r);
    } catch (error) {
      if (mounted) showAppError(context, error);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  String? _validate(ConfigField f, String? raw) {
    final v = (raw ?? '').trim();
    if (v.isEmpty) return null;
    switch (f.type) {
      case 'int':
        return int.tryParse(v) == null ? 'ต้องเป็นตัวเลข' : null;
      case 'email':
        return _emailPattern.hasMatch(v) ? null : 'รูปแบบอีเมลไม่ถูกต้อง';
      case 'url':
        final u = Uri.tryParse(v);
        return (u == null || !u.hasScheme || u.host.isEmpty) ? 'ต้องเป็นลิงก์เต็ม เช่น https://...' : null;
    }
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final bp = context.bp;
    return Scaffold(
      appBar: AppBar(title: Text('แก้ไข: ${g.label}')),
      body: Form(
        key: _form,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 32),
          children: [
            if (g.presets.isNotEmpty) Padding(padding: const EdgeInsets.only(bottom: 14), child: _presetPicker()),
            for (final f in g.fields)
              if (!f.isServiceAccount) Padding(padding: const EdgeInsets.only(bottom: 14), child: _input(f)),
            const SizedBox(height: 8),
            ElevatedButton.icon(
              key: const ValueKey('config-save'),
              onPressed: _saving ? null : _save,
              icon: _saving
                  ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2))
                  : const Icon(Icons.save_outlined),
              label: const Text('บันทึก'),
            ),
            const SizedBox(height: 8),
            Text('ช่องที่ลบจนว่าง = กลับไปใช้ค่าเริ่มต้น · ช่องลับเว้นว่าง = ไม่เปลี่ยน',
                style: TextStyle(color: bp.muted, fontSize: 12)),
          ],
        ),
      ),
    );
  }

  Widget _input(ConfigField f) {
    final bp = context.bp;
    final key = ValueKey('config-input-${f.key}');
    if (f.locked) {
      return TextFormField(
        key: key,
        enabled: false,
        initialValue: f.display,
        decoration: InputDecoration(labelText: f.label, helperText: f.lockedReason ?? 'ตั้งใน .env (แก้ที่นี่ไม่ได้)'),
      );
    }
    switch (f.type) {
      case 'bool':
        return SwitchListTile(
          key: key,
          contentPadding: EdgeInsets.zero,
          title: Text(f.label, style: TextStyle(color: bp.text)),
          subtitle: f.help == null ? null : Text(f.help!, style: TextStyle(color: bp.muted, fontSize: 12)),
          value: _other[f.key] == true,
          onChanged: (v) => setState(() => _other[f.key] = v),
        );
      case 'select':
        final current = '${_other[f.key] ?? ''}';
        final items = <ConfigOption>[
          if (!f.options.any((o) => o.value.isEmpty)) (value: '', label: 'ค่าเริ่มต้นของระบบ'),
          ...f.options,
          if (current.isNotEmpty && !f.options.any((o) => o.value == current)) (value: current, label: current),
        ];
        return DropdownButtonFormField<String>(
          key: key,
          value: current,
          isExpanded: true,
          decoration: InputDecoration(labelText: f.label, helperText: f.help),
          items: [for (final o in items) DropdownMenuItem(value: o.value, child: Text(o.label, overflow: TextOverflow.ellipsis))],
          onChanged: (v) => setState(() => _other[f.key] = v ?? ''),
        );
      default:
        final canClear = f.secret && f.isSet && f.source == 'database';
        return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          TextFormField(
            key: key,
            controller: _text[f.key],
            obscureText: f.secret,
            enabled: !_clear.contains(f.key),
            autocorrect: false,
            enableSuggestions: !f.secret,
            keyboardType: switch (f.type) {
              'int' => TextInputType.number,
              'email' => TextInputType.emailAddress,
              'url' => TextInputType.url,
              _ => TextInputType.text,
            },
            inputFormatters: f.type == 'int' ? [FilteringTextInputFormatter.digitsOnly] : null,
            validator: (v) => _validate(f, v),
            decoration: InputDecoration(
              labelText: f.label,
              hintText: f.secret ? (f.isSet ? 'ตั้งแล้ว · เว้นว่าง = ไม่เปลี่ยน' : 'ยังไม่ตั้ง') : null,
              helperText: f.help,
            ),
          ),
          if (canClear)
            CheckboxListTile(
              key: ValueKey('config-clear-${f.key}'),
              contentPadding: EdgeInsets.zero,
              dense: true,
              controlAffinity: ListTileControlAffinity.leading,
              value: _clear.contains(f.key),
              title: Text('ล้างค่าที่ตั้งไว้', style: TextStyle(color: bp.bad, fontSize: 13)),
              onChanged: (v) => setState(() {
                if (v == true) {
                  _clear.add(f.key);
                  _text[f.key]?.clear();
                } else {
                  _clear.remove(f.key);
                }
              }),
            ),
        ]);
    }
  }
}
