// แอดมิน: ระบบที่เชื่อมต่อ (ERP ฯลฯ · ทาง cm-api) เท่ากับหน้า "ระบบที่เชื่อมต่อ" ในเว็บหลังบ้าน
// ดูสถานะคีย์ การส่งเหตุการณ์ (ERP ทาง ง) ack ที่ค้าง และกด "ส่งใหม่ตอนนี้" · ออก/เพิกถอนคีย์ทำได้เฉพาะเว็บ
// รายการที่ปลายทางปฏิเสธครบ N ครั้งจนถูกข้าม: ส่งอีกครั้ง (ทีละรายการ/ทั้งหมด) หรือรับทราบพร้อมเหตุผล
import 'package:flutter/material.dart';

import 'package:e_auction/core/app_error.dart';
import 'package:e_auction/services/admin/admin_integration_service.dart';
import 'package:e_auction/theme/bid_palette.dart';
import 'package:e_auction/views/first_page/admin_dashboard/admin_widgets.dart';

class AdminIntegrationsPage extends StatefulWidget {
  const AdminIntegrationsPage({super.key, this.service = const AdminIntegrationService()});

  final AdminIntegrationService service;

  @override
  State<AdminIntegrationsPage> createState() => _AdminIntegrationsPageState();
}

class _AdminIntegrationsPageState extends State<AdminIntegrationsPage> {
  List<AdminIntegration> _rows = [];
  bool _loading = true;
  Object? _error;
  final Set<int> _sending = {};

  /// รายการข้ามที่กำลังจัดการ (id ของ skip) · ปุ่มทั้งหมดใช้ -clientId
  final Set<int> _skipBusy = {};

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
      final rows = await widget.service.list();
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

  Future<void> _retry(AdminIntegration row) async {
    setState(() => _sending.add(row.id));
    try {
      final r = await widget.service.retry(row.id);
      if (!mounted) return;
      setState(() => _rows = [for (final x in _rows) x.id == row.id ? r.row : x]);
      final text = r.message.isNotEmpty ? r.message : 'ส่งแล้ว ${r.sent} รายการ · ไม่สำเร็จ ${r.failed}';
      if (r.failed > 0 || r.state == 'error') {
        ScaffoldMessenger.maybeOf(context)
          ?..hideCurrentSnackBar()
          ..showSnackBar(SnackBar(content: Text(text), backgroundColor: context.bp.bad));
      } else {
        showAdminDone(context, text);
      }
    } catch (error) {
      if (mounted) showAppError(context, error);
    } finally {
      if (mounted) setState(() => _sending.remove(row.id));
    }
  }

  /// ส่งอีกครั้ง/รับทราบรายการที่ข้าม แล้วแทนแถวด้วยสถานะล่าสุด
  Future<void> _skipAction(AdminIntegration row, int busyKey, Future<PushSkipResult> Function() run,
      String Function(PushSkipResult r) okText) async {
    setState(() => _skipBusy.add(busyKey));
    try {
      final r = await run();
      if (!mounted) return;
      setState(() => _rows = [for (final x in _rows) x.id == row.id ? r.row : x]);
      if (r.dismissed) {
        showAdminDone(context, okText(r));
      } else if (r.failed > 0) {
        final text = r.message.isNotEmpty ? r.message : 'ส่งไม่สำเร็จ ${r.failed} รายการ (ยังค้างอยู่)';
        ScaffoldMessenger.maybeOf(context)
          ?..hideCurrentSnackBar()
          ..showSnackBar(SnackBar(content: Text(text), backgroundColor: context.bp.bad));
      } else if (!r.succeeded) {
        // ไม่ได้ส่งจริง (กำลังส่งในอีกรอบ/ปิดส่ง/ไม่มีรายการ) ห้ามขึ้นว่าสำเร็จ
        ScaffoldMessenger.maybeOf(context)
          ?..hideCurrentSnackBar()
          ..showSnackBar(SnackBar(content: Text(r.notSentText), backgroundColor: context.bp.warn));
      } else {
        showAdminDone(context, r.remaining > 0 ? '${okText(r)} · ยังเหลือ ${r.remaining} รายการ กดส่งอีกครั้ง' : okText(r));
      }
    } catch (error) {
      if (mounted) showAppError(context, error);
    } finally {
      if (mounted) setState(() => _skipBusy.remove(busyKey));
    }
  }

  Future<void> _resendSkip(AdminIntegration row, IntegrationSkip s) => _skipAction(
      row, s.id, () => widget.service.resendSkip(row.id, s.id), (_) => 'ส่งรายการ #${s.outboxId} อีกครั้งสำเร็จ');

  Future<void> _resendAllSkips(AdminIntegration row) => _skipAction(row, -row.id,
      () => widget.service.resendAllSkips(row.id), (r) => 'ส่งรายการที่ข้ามอีกครั้งสำเร็จ ${r.resent} รายการ');

  Future<void> _dismissSkip(AdminIntegration row, IntegrationSkip s) async {
    final reason = await promptAdminText(
      context,
      title: 'รับทราบรายการที่ข้าม',
      message: 'ปิดเตือนรายการ #${s.outboxId} (${s.topic} ${s.event}) โดยไม่ส่งให้ระบบอีก',
      label: 'เหตุผล',
      confirm: 'รับทราบ',
      maxLength: 1000,
      validator: (v) => v.length < 3 ? 'กรุณาใส่เหตุผลอย่างน้อย 3 ตัวอักษร' : null,
    );
    if (reason == null || !mounted) return;
    await _skipAction(row, s.id, () => widget.service.dismissSkip(row.id, s.id, reason), (_) => 'รับทราบรายการ #${s.outboxId} แล้ว');
  }

  AdminTone _tone(String state) => switch (state) {
        'ok' => AdminTone.ok,
        'error' || 'misconfigured' => AdminTone.bad,
        'waiting_cutover' || 'busy' || 'skipped' => AdminTone.warn,
        _ => AdminTone.muted,
      };

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('ระบบที่เชื่อมต่อ')),
      body: RefreshIndicator(
        onRefresh: _load,
        child: _loading
            ? const Center(child: CircularProgressIndicator())
            : _error != null
                ? AdminMessage.error(_error!, onRetry: _load)
                : _rows.isEmpty
                    ? const AdminMessage(
                        icon: Icons.hub_outlined, text: 'ยังไม่มีระบบที่เชื่อมต่อ\nออกคีย์ได้ที่เว็บหลังบ้าน')
                    : ListView(
                        padding: const EdgeInsets.all(12),
                        children: [
                          for (final r in _rows) _card(r),
                          Padding(
                            padding: const EdgeInsets.all(8),
                            child: Text('ออกหรือเพิกถอนคีย์ทำได้ที่เว็บหลังบ้านเท่านั้น',
                                textAlign: TextAlign.center, style: TextStyle(color: context.bp.muted, fontSize: 12)),
                          ),
                        ],
                      ),
      ),
    );
  }

  Widget _card(AdminIntegration r) {
    final bp = context.bp;
    final p = r.push;
    final sending = _sending.contains(r.id);
    Widget line(String label, String value) => Padding(
          padding: const EdgeInsets.only(top: 4),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            SizedBox(width: 110, child: Text(label, style: TextStyle(color: bp.muted, fontSize: 13))),
            Expanded(child: Text(value, style: TextStyle(color: bp.text, fontSize: 13))),
          ]),
        );
    return Card(
      key: ValueKey('integration-${r.id}'),
      margin: const EdgeInsets.only(bottom: 12),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Expanded(child: Text(r.name, style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16, color: bp.text))),
            AdminChip(r.usable ? 'คีย์ใช้ได้' : 'คีย์ใช้ไม่ได้', tone: r.usable ? AdminTone.ok : AdminTone.bad),
          ]),
          line('คีย์', '${r.keyPrefix}…'),
          if (r.scopes.isNotEmpty) line('สิทธิ์', r.scopes.join(', ')),
          line('ใช้ล่าสุด', adminDate(r.lastUsedAt)),
          if (r.expiresAt != null) line('หมดอายุ', adminDate(r.expiresAt)),
          const Divider(height: 20),
          Wrap(spacing: 8, runSpacing: 4, crossAxisAlignment: WrapCrossAlignment.center, children: [
            Text('ส่งให้อัตโนมัติ', style: TextStyle(fontWeight: FontWeight.w600, color: bp.text)),
            AdminChip(p.stateLabel, tone: _tone(p.state)),
          ]),
          if (p.problem.isNotEmpty) line('ปัญหา', p.problem),
          if (p.enabled) ...[
            if (p.host.isNotEmpty) line('ปลายทาง', p.host),
            line('ค้างส่ง', '${p.pending} รายการ'),
            line('ส่งสำเร็จล่าสุด', adminDate(p.lastSuccessAt)),
            if (p.lastError.isNotEmpty) line('ผิดพลาดล่าสุด', p.lastError),
            if (p.failures > 0) line('ล้มติดกัน', '${p.failures} ครั้ง · ลองใหม่ ${adminDate(p.nextAttemptAt)}'),
            if (p.rejections > 0)
              line('ถูกปฏิเสธ', '${p.rejections}${p.maxAttempts > 0 ? '/${p.maxAttempts}' : ''} ครั้ง (ครบแล้วจะข้าม)'),
            if (p.cutoverAt != null) line('วันเปลี่ยนระบบ', adminDate(p.cutoverAt)),
          ],
          if (r.staleAcks.isNotEmpty) ...[
            const SizedBox(height: 8),
            for (final a in r.staleAcks)
              Padding(
                padding: const EdgeInsets.only(top: 2),
                child: AdminChip('${a.topic} ยังไม่แจ้งรับ ${a.count} รายการ (เก่าสุด ${adminDate(a.oldest)})',
                    tone: AdminTone.warn),
              ),
          ],
          if (p.skipped > 0 || p.skippedItems.isNotEmpty) _skips(r),
          if (p.enabled) ...[
            const SizedBox(height: 10),
            Align(
              alignment: Alignment.centerRight,
              child: FilledButton.icon(
                key: ValueKey('integration-retry-${r.id}'),
                onPressed: sending ? null : () => _retry(r),
                icon: sending
                    ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2))
                    : const Icon(Icons.send),
                label: const Text('ส่งใหม่ตอนนี้'),
              ),
            ),
          ],
        ]),
      ),
    );
  }

  /// รายการที่ข้าม (ปลายทางปฏิเสธครบ N ครั้ง) พร้อมปุ่มส่งอีกครั้ง / รับทราบ / ส่งทั้งหมด
  Widget _skips(AdminIntegration r) {
    final bp = context.bp;
    final p = r.push;
    final count = p.skipped > 0 ? p.skipped : p.skippedItems.length;
    final allBusy = _skipBusy.contains(-r.id);
    return Container(
      key: ValueKey('integration-skips-${r.id}'),
      width: double.infinity,
      margin: const EdgeInsets.only(top: 10),
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        border: Border.all(color: bp.warn),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text('ข้ามแล้ว $count รายการ (ปลายทางปฏิเสธ)', style: TextStyle(fontWeight: FontWeight.w600, color: bp.warn)),
        Padding(
          padding: const EdgeInsets.only(top: 2, bottom: 4),
          child: Text('ส่งอีกครั้งเมื่อแก้ที่ปลายทางแล้ว หรือกดรับทราบพร้อมเหตุผลเพื่อปิดเตือน',
              style: TextStyle(color: bp.muted, fontSize: 12)),
        ),
        for (final s in p.skippedItems) _skipItem(r, s),
        if (count > p.skippedItems.length)
          Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Text('แสดง ${p.skippedItems.length} รายการล่าสุด', style: TextStyle(color: bp.muted, fontSize: 12)),
          ),
        const SizedBox(height: 6),
        Align(
          alignment: Alignment.centerRight,
          child: OutlinedButton.icon(
            key: ValueKey('skip-resend-all-${r.id}'),
            onPressed: allBusy ? null : () => _resendAllSkips(r),
            icon: allBusy
                ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2))
                : const Icon(Icons.replay),
            label: const Text('ส่งรายการที่ข้ามทั้งหมด'),
          ),
        ),
      ]),
    );
  }

  Widget _skipItem(AdminIntegration r, IntegrationSkip s) {
    final bp = context.bp;
    final busy = _skipBusy.contains(s.id) || _skipBusy.contains(-r.id);
    final status = s.lastStatus != null ? ' · HTTP ${s.lastStatus}' : '';
    return Padding(
      key: ValueKey('skip-${s.id}'),
      padding: const EdgeInsets.only(top: 6),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text('#${s.outboxId} ${s.topic} ${s.event}', style: TextStyle(color: bp.text, fontSize: 13, fontWeight: FontWeight.w600)),
        Text('ปฏิเสธ ${s.attempts} ครั้ง$status · ข้ามเมื่อ ${adminDate(s.skippedAt)}',
            style: TextStyle(color: bp.muted, fontSize: 12)),
        if (s.lastError.isNotEmpty) Text(s.lastError, style: TextStyle(color: bp.muted, fontSize: 12)),
        SizedBox(width: double.infinity, child: Wrap(alignment: WrapAlignment.end, spacing: 8, children: [
          TextButton(
            key: ValueKey('skip-dismiss-${s.id}'),
            onPressed: busy ? null : () => _dismissSkip(r, s),
            child: const Text('รับทราบ'),
          ),
          TextButton(
            key: ValueKey('skip-resend-${s.id}'),
            onPressed: busy ? null : () => _resendSkip(r, s),
            child: const Text('ส่งอีกครั้ง'),
          ),
        ])),
      ]),
    );
  }
}
