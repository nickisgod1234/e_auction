// แอดมิน: แคมเปญ push (ทาง cm-api · กล่อง PC PS PX ของ flow ขั้น 6 · gaps ข้อ 8)
// ส่งถึงทุกคนยกเว้นคนที่ปิดรับข่าวสาร (opt-out · เซิร์ฟเวอร์กรอง) · logic ตัวเดียวกับเว็บหลังบ้าน
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'package:e_auction/core/app_error.dart';
import 'package:e_auction/services/admin/admin_campaign_service.dart';
import 'package:e_auction/theme/bid_palette.dart';
import 'package:e_auction/views/first_page/admin_dashboard/admin_widgets.dart';

class AdminCampaignsPage extends StatefulWidget {
  const AdminCampaignsPage({super.key, this.service = const AdminCampaignService()});

  final AdminCampaignService service;

  @override
  State<AdminCampaignsPage> createState() => _AdminCampaignsPageState();
}

class _AdminCampaignsPageState extends State<AdminCampaignsPage> {
  List<AdminCampaign> _rows = [];
  bool _loading = true;
  Object? _error;
  String? _status;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = _rows.isEmpty;
      _error = null;
    });
    try {
      final rows = await widget.service.list(status: _status);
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

  /// PC: สร้าง/แก้
  Future<void> _openForm([AdminCampaign? campaign]) async {
    final saved = await Navigator.push<AdminCampaign>(
      context,
      MaterialPageRoute(builder: (_) => AdminCampaignFormPage(service: widget.service, campaign: campaign)),
    );
    if (saved != null && mounted) {
      showAdminDone(context, saved.status == 'scheduled' ? 'ตั้งเวลาส่งแล้ว' : 'บันทึกร่างแล้ว');
      await _load();
    }
  }

  /// PS: ส่งทันที (ครั้งเดียว ยืนยันก่อน)
  Future<void> _send(AdminCampaign c) async {
    final ok = await confirmAdminAction(
      context,
      title: 'ส่งแคมเปญทันที',
      message: '${c.name}\nส่งถึง: ${c.segmentLabel} (ยกเว้นคนที่ปิดรับข่าวสาร)\n\n${c.title}\n${c.body}\n\nส่งแล้วเรียกคืนไม่ได้',
      confirm: 'ส่งเลย',
      danger: true,
    );
    if (!ok || !mounted) return;
    try {
      final sent = await widget.service.send(c.id);
      if (!mounted) return;
      showAdminDone(context, sent.status == 'sent' ? 'ส่งแล้ว ${sent.recipients} คน' : 'กำลังส่ง');
      await _load();
    } catch (error) {
      if (mounted) showAppError(context, error);
    }
  }

  /// PX: ยกเลิกที่ตั้งเวลาไว้
  Future<void> _cancel(AdminCampaign c) async {
    final ok = await confirmAdminAction(
      context,
      title: 'ยกเลิกแคมเปญ',
      message: '${c.name}\nยกเลิกการส่งตามเวลา ${adminDate(c.scheduledAt)}',
      confirm: 'ยกเลิกแคมเปญ',
      danger: true,
    );
    if (!ok || !mounted) return;
    try {
      await widget.service.cancel(c.id);
      if (!mounted) return;
      showAdminDone(context, 'ยกเลิกแคมเปญแล้ว');
      await _load();
    } catch (error) {
      if (mounted) showAppError(context, error);
    }
  }

  @override
  Widget build(BuildContext context) {
    final bp = context.bp;
    return Scaffold(
      appBar: AppBar(title: const Text('แคมเปญ push')),
      floatingActionButton: FloatingActionButton.extended(
        key: const ValueKey('campaign-create'),
        onPressed: () => _openForm(),
        icon: const Icon(Icons.add),
        label: const Text('สร้างแคมเปญ'),
      ),
      body: Column(children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
          child: AdminFilterBar<String>(
            value: _status,
            options: {null: 'ทั้งหมด', ...AdminCampaign.statusLabels},
            onChanged: (v) {
              setState(() => _status = v);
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
                        ? const AdminMessage(icon: Icons.campaign_outlined, text: 'ยังไม่มีแคมเปญ')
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

  Widget _tile(AdminCampaign c) {
    final bp = context.bp;
    final tone = switch (c.status) {
      'sent' => AdminTone.ok,
      'scheduled' || 'sending' => AdminTone.primary,
      'failed' => AdminTone.bad,
      _ => AdminTone.muted,
    };
    final when = switch (c.status) {
      'sent' => 'ส่งเมื่อ ${adminDate(c.sentAt)} · ${c.recipients} คน${c.failed > 0 ? ' · ไม่สำเร็จ ${c.failed}' : ''}',
      'scheduled' => 'ส่งตามเวลา ${adminDate(c.scheduledAt)}',
      _ => c.segmentLabel,
    };
    return ListTile(
      key: ValueKey('campaign-${c.id}'),
      onTap: c.editable ? () => _openForm(c) : null,
      title: Row(children: [
        Flexible(
          child: Text(c.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(color: bp.text, fontWeight: FontWeight.w600)),
        ),
        const SizedBox(width: 6),
        AdminChip(c.statusLabel, tone: tone),
      ]),
      subtitle: Text('${c.title}\n$when', maxLines: 2, overflow: TextOverflow.ellipsis, style: TextStyle(color: bp.muted, fontSize: 12)),
      isThreeLine: true,
      trailing: !c.editable
          ? null
          : PopupMenuButton<String>(
              key: ValueKey('campaign-actions-${c.id}'),
              tooltip: 'คำสั่ง',
              onSelected: (v) => switch (v) {
                'send' => _send(c),
                'cancel' => _cancel(c),
                _ => _openForm(c),
              },
              itemBuilder: (_) => [
                const PopupMenuItem(value: 'edit', child: Text('แก้ไข')),
                if (c.canSend) const PopupMenuItem(value: 'send', child: Text('ส่งทันที')),
                if (c.canCancel) const PopupMenuItem(value: 'cancel', child: Text('ยกเลิกแคมเปญ')),
              ],
            ),
    );
  }
}

// ---------------------------------------------------------------------------
// ฟอร์มสร้าง/แก้แคมเปญ

class AdminCampaignFormPage extends StatefulWidget {
  const AdminCampaignFormPage({super.key, this.service = const AdminCampaignService(), this.campaign});

  final AdminCampaignService service;

  /// null = สร้างใหม่
  final AdminCampaign? campaign;

  @override
  State<AdminCampaignFormPage> createState() => _AdminCampaignFormPageState();
}

class _AdminCampaignFormPageState extends State<AdminCampaignFormPage> {
  final _form = GlobalKey<FormState>();
  late final _name = TextEditingController(text: widget.campaign?.name ?? '');
  late final _title = TextEditingController(text: widget.campaign?.title ?? '');
  late final _body = TextEditingController(text: widget.campaign?.body ?? '');
  late final _auction = TextEditingController(text: widget.campaign?.auctionId?.toString() ?? '');
  late String? _segment = widget.campaign?.segment;
  late DateTime? _scheduledAt = widget.campaign?.status == 'scheduled' ? widget.campaign?.scheduledAt : null;
  List<CampaignSegment> _segments = [];
  Object? _segmentError;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _loadSegments();
  }

  @override
  void dispose() {
    for (final c in [_name, _title, _body, _auction]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _loadSegments() async {
    try {
      final rows = await widget.service.segments();
      if (!mounted) return;
      setState(() {
        _segments = rows;
        _segmentError = null;
        if (_segment == null || rows.every((s) => s.key != _segment)) {
          _segment = rows.isEmpty ? null : rows.first.key;
        }
      });
    } catch (error) {
      if (mounted) setState(() => _segmentError = error);
    }
  }

  Future<void> _pickSchedule() async {
    final now = DateTime.now();
    final initial = _scheduledAt ?? now.add(const Duration(hours: 1));
    final date = await showDatePicker(
      context: context,
      initialDate: initial,
      firstDate: DateTime(now.year, now.month, now.day),
      lastDate: now.add(const Duration(days: 90)),
    );
    if (date == null || !mounted) return;
    final time = await showTimePicker(context: context, initialTime: TimeOfDay.fromDateTime(initial));
    if (time == null || !mounted) return;
    setState(() => _scheduledAt = DateTime(date.year, date.month, date.day, time.hour, time.minute));
  }

  Future<void> _save() async {
    if (!(_form.currentState?.validate() ?? false)) return;
    if (_scheduledAt != null && _scheduledAt!.isBefore(DateTime.now())) {
      showAppError(context, const AppError(AppErrorKind.rejected, serverMessage: 'เวลาส่งต้องเป็นเวลาในอนาคต'));
      return;
    }
    setState(() => _saving = true);
    try {
      final c = widget.campaign;
      final auctionId = int.tryParse(_auction.text.trim());
      final saved = c == null
          ? await widget.service.create(
              name: _name.text, segment: _segment!, title: _title.text, body: _body.text, auctionId: auctionId, scheduledAt: _scheduledAt)
          : await widget.service.update(c.id,
              name: _name.text, segment: _segment!, title: _title.text, body: _body.text, auctionId: auctionId, scheduledAt: _scheduledAt);
      if (mounted) Navigator.pop(context, saved);
    } catch (error) {
      if (mounted) showAppError(context, error);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final bp = context.bp;
    return Scaffold(
      appBar: AppBar(title: Text(widget.campaign == null ? 'สร้างแคมเปญ' : 'แก้ไขแคมเปญ')),
      body: Form(
        key: _form,
        child: ListView(padding: const EdgeInsets.all(16), children: [
          TextFormField(
            key: const ValueKey('campaign-name'),
            controller: _name,
            maxLength: 150,
            decoration: const InputDecoration(labelText: 'ชื่อแคมเปญ (เห็นเฉพาะแอดมิน) *'),
            validator: (v) => (v ?? '').trim().isEmpty ? 'กรุณากรอกชื่อแคมเปญ' : null,
          ),
          if (_segmentError != null)
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: Icon(Icons.cloud_off, color: bp.bad),
              title: Text(AppError.from(_segmentError!).message, style: TextStyle(color: bp.text)),
              trailing: TextButton(onPressed: _loadSegments, child: const Text('ลองใหม่')),
            )
          else
            DropdownButtonFormField<String>(
              key: const ValueKey('campaign-segment'),
              value: _segment,
              isExpanded: true,
              decoration: const InputDecoration(labelText: 'ส่งถึง', helperText: 'นับทุกคนยกเว้นคนที่ปิดรับข่าวสาร'),
              items: [
                for (final s in _segments)
                  DropdownMenuItem(value: s.key, child: Text('${s.label} (${s.count} คน)', overflow: TextOverflow.ellipsis)),
              ],
              onChanged: (v) => setState(() => _segment = v),
              validator: (v) => v == null ? 'กรุณาเลือกกลุ่มผู้รับ' : null,
            ),
          const SizedBox(height: 12),
          TextFormField(
            key: const ValueKey('campaign-title'),
            controller: _title,
            maxLength: 100,
            decoration: const InputDecoration(labelText: 'หัวข้อแจ้งเตือน *'),
            validator: (v) => (v ?? '').trim().isEmpty ? 'กรุณากรอกหัวข้อ' : null,
          ),
          TextFormField(
            key: const ValueKey('campaign-body'),
            controller: _body,
            maxLength: 500,
            maxLines: 3,
            decoration: const InputDecoration(labelText: 'ข้อความ *'),
            validator: (v) => (v ?? '').trim().isEmpty ? 'กรุณากรอกข้อความ' : null,
          ),
          TextFormField(
            key: const ValueKey('campaign-auction'),
            controller: _auction,
            keyboardType: TextInputType.number,
            inputFormatters: [FilteringTextInputFormatter.digitsOnly],
            decoration: const InputDecoration(labelText: 'เลขประมูล (ไม่บังคับ)', helperText: 'ใส่แล้วแตะแจ้งเตือนจะเปิดหน้าประมูลนั้น'),
          ),
          const SizedBox(height: 12),
          ListTile(
            key: const ValueKey('campaign-schedule'),
            contentPadding: EdgeInsets.zero,
            leading: Icon(Icons.schedule, color: bp.primary),
            title: Text(_scheduledAt == null ? 'ยังไม่ตั้งเวลา (บันทึกเป็นร่าง)' : 'ส่งตามเวลา ${adminDate(_scheduledAt)}',
                style: TextStyle(color: bp.text)),
            subtitle: Text('ร่างกด "ส่งทันที" ได้จากรายการ', style: TextStyle(color: bp.muted, fontSize: 12)),
            trailing: Wrap(children: [
              if (_scheduledAt != null)
                IconButton(tooltip: 'ไม่ตั้งเวลา', onPressed: () => setState(() => _scheduledAt = null), icon: const Icon(Icons.clear)),
              IconButton(tooltip: 'ตั้งเวลาส่ง', onPressed: _pickSchedule, icon: const Icon(Icons.edit_calendar)),
            ]),
          ),
          const SizedBox(height: 24),
          ElevatedButton(
            key: const ValueKey('campaign-save'),
            onPressed: _saving || _segmentError != null ? null : _save,
            child: _saving
                ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2))
                : Text(_scheduledAt == null ? 'บันทึกร่าง' : 'บันทึกและตั้งเวลา'),
          ),
        ]),
      ),
    );
  }
}
