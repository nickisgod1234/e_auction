// แอดมิน → บันทึกระบบ: บันทึกจากแอป (รายการ · รวมกลุ่ม · รายละเอียด) และผลนำเข้าข้อมูลเดิม (รอบ · รายละเอียด + issue)
// ทาง cm-api อ่านอย่างเดียว · ข้อมูลชุดเดียวกับเว็บหลังบ้าน · เบอร์โทรเซิร์ฟเวอร์ปิดบังมาแล้ว
import 'package:flutter/material.dart';

import 'package:e_auction/services/admin/admin_log_service.dart';
import 'package:e_auction/theme/bid_palette.dart';
import 'package:e_auction/views/first_page/admin_dashboard/admin_log_widgets.dart';
import 'package:e_auction/views/first_page/admin_dashboard/admin_logs_page.dart' show LogFilterPanel;
import 'package:e_auction/views/first_page/admin_dashboard/admin_widgets.dart';

/// บันทึกจากแอป ทีละรายการ · [fingerprint] = เฉพาะกลุ่มนั้น (เปิดจากหน้ารวมกลุ่ม)
class AdminAppLogsPage extends StatefulWidget {
  const AdminAppLogsPage({super.key, this.service = const AdminLogService(), this.fingerprint, this.groupTitle});

  final AdminLogService service;
  final String? fingerprint;

  /// ข้อความของกลุ่ม (แสดงใต้หัวเมื่อเปิดจากหน้ารวมกลุ่ม)
  final String? groupTitle;

  @override
  State<AdminAppLogsPage> createState() => _AdminAppLogsPageState();
}

class _AdminAppLogsPageState extends State<AdminAppLogsPage> {
  final _search = TextEditingController();
  String _q = '';
  String? _level;
  String? _platform;
  DateTimeRange? _range;

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final bp = context.bp;
    return Scaffold(
      appBar: AppBar(title: Text(widget.fingerprint == null ? 'บันทึกจากแอป' : 'บันทึกในกลุ่ม')),
      body: Column(children: [
        LogFilterPanel(children: [
          if (widget.groupTitle != null)
            Text(widget.groupTitle!, maxLines: 2, overflow: TextOverflow.ellipsis, style: TextStyle(color: bp.text, fontWeight: FontWeight.w600)),
          if (widget.fingerprint == null) ...[
            AdminSearchField(controller: _search, hint: 'ค้นในข้อความ', onSubmit: (v) => setState(() => _q = v.trim())),
            AdminFilterBar<String>(
              value: _level,
              keyPrefix: 'app-level',
              options: const {null: 'ทุกระดับ', 'fatal': 'fatal', 'error': 'error', 'warning': 'warning'},
              onChanged: (v) => setState(() => _level = v),
            ),
          ],
          AdminFilterBar<String>(
            value: _platform,
            keyPrefix: 'app-platform',
            options: const {null: 'ทุกระบบ', 'ios': 'iOS', 'android': 'Android', 'web': 'เว็บ'},
            onChanged: (v) => setState(() => _platform = v),
          ),
          Align(alignment: Alignment.centerLeft, child: LogDateRangeButton(range: _range, onChanged: (r) => setState(() => _range = r))),
        ]),
        Expanded(
          child: AdminPagedList<AppLogEntry>(
            key: ValueKey('app|$_q|$_level|$_platform|$_range'),
            emptyText: 'ไม่พบบันทึกตามเงื่อนไข',
            load: (page) => widget.service.appLogs(
                page: page,
                q: _q,
                level: _level,
                platform: _platform,
                fingerprint: widget.fingerprint,
                from: _range?.start,
                until: _range?.end),
            itemBuilder: (context, e) => ListTile(
              key: ValueKey('log-app-${e.id}'),
              leading: AdminChip(e.level, tone: logLevelTone(e.level)),
              title: Text(e.message, maxLines: 2, overflow: TextOverflow.ellipsis, style: TextStyle(color: bp.text, fontSize: 14)),
              subtitle: Text(
                [
                  adminDate(e.occurredAt),
                  if (e.platform != null) e.platform!,
                  if (e.appVersion != null) 'v${e.appVersion}',
                  if (e.accountId != null) 'สมาชิก #${e.accountId}',
                ].join(' · '),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: 12, color: bp.muted),
              ),
              onTap: () => Navigator.of(context)
                  .push(MaterialPageRoute(builder: (_) => AdminAppLogDetailPage(id: e.id, service: widget.service))),
            ),
          ),
        ),
      ]),
    );
  }
}

/// log จากแอป 1 รายการ พร้อม stack และ context
class AdminAppLogDetailPage extends StatefulWidget {
  const AdminAppLogDetailPage({super.key, required this.id, this.service = const AdminLogService()});

  final int id;
  final AdminLogService service;

  @override
  State<AdminAppLogDetailPage> createState() => _AdminAppLogDetailPageState();
}

class _AdminAppLogDetailPageState extends State<AdminAppLogDetailPage> {
  AppLogEntry? _e;
  Object? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _error = null);
    try {
      final e = await widget.service.appLog(widget.id);
      if (mounted) setState(() => _e = e);
    } catch (error) {
      if (mounted) setState(() => _error = error);
    }
  }

  @override
  Widget build(BuildContext context) {
    final bp = context.bp;
    final e = _e;
    return Scaffold(
      appBar: AppBar(title: Text('บันทึก #${widget.id}')),
      body: _error != null
          ? AdminMessage.error(_error!, onRetry: _load)
          : e == null
              ? const Center(child: CircularProgressIndicator())
              : ListView(padding: const EdgeInsets.all(16), children: [
                  Row(children: [AdminChip(e.level, tone: logLevelTone(e.level))]),
                  const SizedBox(height: 8),
                  SelectableText(e.message, style: TextStyle(color: bp.text, fontWeight: FontWeight.w600)),
                  const SizedBox(height: 12),
                  for (final (label, value) in [
                    ('เวลาที่เกิด', adminDate(e.occurredAt)),
                    ('ได้รับเมื่อ', adminDate(e.receivedAt)),
                    ('ระบบ', [e.platform, e.osVersion].whereType<String>().join(' ')),
                    ('เวอร์ชันแอป', [e.appVersion, if (e.build != null) '(${e.build})'].whereType<String>().join(' ')),
                    ('เครื่อง', e.deviceModel ?? ''),
                    ('สมาชิก', e.accountId == null ? '' : '#${e.accountId}'),
                    ('กลุ่ม', e.fingerprint ?? ''),
                  ])
                    Padding(
                      padding: const EdgeInsets.only(bottom: 4),
                      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        SizedBox(width: 96, child: Text(label, style: TextStyle(fontSize: 13, color: bp.muted))),
                        Expanded(child: Text(value.isEmpty ? '-' : value, style: TextStyle(fontSize: 13, color: bp.text))),
                      ]),
                    ),
                  const SizedBox(height: 12),
                  Text('Stack', style: TextStyle(fontWeight: FontWeight.bold, color: bp.text)),
                  const SizedBox(height: 4),
                  LogMonoText(e.stack ?? '-'),
                  const SizedBox(height: 12),
                  Text('Context', style: TextStyle(fontWeight: FontWeight.bold, color: bp.text)),
                  const SizedBox(height: 4),
                  LogMonoText(prettyJson(e.context)),
                ]),
    );
  }
}

/// บันทึกจากแอปรวมกลุ่มตาม fingerprint · แตะกลุ่ม = ดูรายการในกลุ่ม
class AdminAppLogGroupsPage extends StatefulWidget {
  const AdminAppLogGroupsPage({super.key, this.service = const AdminLogService()});

  final AdminLogService service;

  @override
  State<AdminAppLogGroupsPage> createState() => _AdminAppLogGroupsPageState();
}

class _AdminAppLogGroupsPageState extends State<AdminAppLogGroupsPage> {
  String? _level;

  @override
  Widget build(BuildContext context) {
    final bp = context.bp;
    return Scaffold(
      appBar: AppBar(title: const Text('บันทึกจากแอป (รวมกลุ่ม)')),
      body: Column(children: [
        LogFilterPanel(children: [
          AdminFilterBar<String>(
            value: _level,
            keyPrefix: 'group-level',
            options: const {null: 'ทุกระดับ', 'fatal': 'fatal', 'error': 'error', 'warning': 'warning'},
            onChanged: (v) => setState(() => _level = v),
          ),
        ]),
        Expanded(
          child: AdminPagedList<AppLogGroupEntry>(
            key: ValueKey('groups|$_level'),
            emptyText: 'ไม่มีบันทึกจากแอป',
            load: (page) => widget.service.appGroups(page: page, level: _level),
            itemBuilder: (context, g) => ListTile(
              key: ValueKey('log-group-${g.fingerprint}'),
              leading: AdminChip(g.level, tone: logLevelTone(g.level)),
              title: Text(g.message, maxLines: 2, overflow: TextOverflow.ellipsis, style: TextStyle(color: bp.text, fontSize: 14)),
              subtitle: Text(
                [
                  '${g.occurrences} ครั้ง',
                  '${g.devices} เครื่อง',
                  'ล่าสุด ${adminDate(g.lastSeen)}',
                  if (g.latestVersion != null) 'v${g.latestVersion}',
                ].join(' · '),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: 12, color: bp.muted),
              ),
              onTap: () => Navigator.of(context).push(MaterialPageRoute(
                  builder: (_) => AdminAppLogsPage(service: widget.service, fingerprint: g.fingerprint, groupTitle: g.message))),
            ),
          ),
        ),
      ]),
    );
  }
}

AdminTone _importTone(String status) => switch (status) {
      'succeeded' => AdminTone.ok,
      'failed' => AdminTone.bad,
      'running' => AdminTone.warn,
      _ => AdminTone.muted,
    };

/// ผลนำเข้าข้อมูลเดิม: รายการรอบ
class AdminImportRunsPage extends StatefulWidget {
  const AdminImportRunsPage({super.key, this.service = const AdminLogService()});

  final AdminLogService service;

  @override
  State<AdminImportRunsPage> createState() => _AdminImportRunsPageState();
}

class _AdminImportRunsPageState extends State<AdminImportRunsPage> {
  String? _mode;
  String? _status;

  @override
  Widget build(BuildContext context) {
    final bp = context.bp;
    return Scaffold(
      appBar: AppBar(title: const Text('ผลนำเข้าข้อมูลเดิม')),
      body: Column(children: [
        LogFilterPanel(children: [
          AdminFilterBar<String>(
            value: _mode,
            keyPrefix: 'import-mode',
            options: const {null: 'ทุกแบบ', 'dry_run': 'ลองอ่าน', 'rehearsal': 'ซ้อม', 'final': 'รอบจริง', 'delta': 'ส่วนเพิ่ม'},
            onChanged: (v) => setState(() => _mode = v),
          ),
          AdminFilterBar<String>(
            value: _status,
            keyPrefix: 'import-status',
            options: const {null: 'ทุกสถานะ', 'succeeded': 'สำเร็จ', 'failed': 'ล้มเหลว', 'running': 'กำลังทำ'},
            onChanged: (v) => setState(() => _status = v),
          ),
        ]),
        Expanded(
          child: AdminPagedList<ImportRunEntry>(
            key: ValueKey('imports|$_mode|$_status'),
            emptyText: 'ยังไม่มีรอบนำเข้า',
            load: (page) => widget.service.imports(page: page, mode: _mode, status: _status),
            itemBuilder: (context, r) => ListTile(
              key: ValueKey('log-import-${r.id}'),
              title: Text('#${r.id} · ${r.modeLabel}', style: TextStyle(color: bp.text, fontWeight: FontWeight.w600)),
              subtitle: Text(
                'เพิ่ม ${r.totalInserted} · แก้ ${r.totalUpdated} · ข้าม ${r.totalSkipped} · ปัญหา ${r.issuesCount}\n'
                '${adminDate(r.startedAt)}${r.runBy == null ? '' : ' · ${r.runBy}'}',
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: 12, color: bp.muted),
              ),
              trailing: AdminChip(r.statusLabel, tone: _importTone(r.status)),
              onTap: () => Navigator.of(context)
                  .push(MaterialPageRoute(builder: (_) => AdminImportRunPage(id: r.id, service: widget.service))),
            ),
          ),
        ),
      ]),
    );
  }
}

/// รายละเอียดรอบนำเข้า: จำนวนต่อชนิดข้อมูล · สรุปปัญหาตามรหัส (แตะ = กรอง) · รายการปัญหาแบ่งหน้า
class AdminImportRunPage extends StatefulWidget {
  const AdminImportRunPage({super.key, required this.id, this.service = const AdminLogService()});

  final int id;
  final AdminLogService service;

  @override
  State<AdminImportRunPage> createState() => _AdminImportRunPageState();
}

class _AdminImportRunPageState extends State<AdminImportRunPage> {
  ImportRunDetail? _head;
  Object? _error;
  ImportIssueSummary? _filter;

  /// ใช้ issue หน้าแรกที่มากับรายละเอียดไปแล้วหรือยัง
  bool _headIssuesUsed = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _error = null);
    try {
      final d = await widget.service.importRun(widget.id);
      if (mounted) {
        setState(() {
          _head = d;
          _headIssuesUsed = false;
        });
      }
    } catch (error) {
      if (mounted) setState(() => _error = error);
    }
  }

  @override
  Widget build(BuildContext context) {
    final head = _head;
    return Scaffold(
      appBar: AppBar(title: Text('รอบนำเข้า #${widget.id}')),
      body: _error != null
          ? AdminMessage.error(_error!, onRetry: _load)
          : head == null
              ? const Center(child: CircularProgressIndicator())
              : AdminPagedList<ImportIssueEntry>(
                  key: ValueKey('issues|${_filter?.entity}|${_filter?.code}'),
                  emptyText: 'ไม่มีปัญหาในรอบนี้',
                  leading: _header(head),
                  load: (page) async {
                    // หน้าแรกที่ไม่กรองได้มาพร้อมรายละเอียดแล้ว ใช้ครั้งเดียวตอนเปิด (ดึงลงรีเฟรช = ถามเซิร์ฟเวอร์ใหม่)
                    final cached = page == 1 && _filter == null && !_headIssuesUsed;
                    _headIssuesUsed = true;
                    final items = cached
                        ? head.issues
                        : (await widget.service.importRun(widget.id, page: page, entity: _filter?.entity, code: _filter?.code)).issues;
                    return LogPage(items, page: page, perPage: widget.service.perPage);
                  },
                  itemBuilder: (context, i) => ListTile(
                    key: ValueKey('log-issue-${i.id}'),
                    dense: true,
                    title: Text('${i.entity} · ${i.code}', style: TextStyle(color: context.bp.text, fontWeight: FontWeight.w600)),
                    subtitle: Text(
                      'รหัสเดิม ${i.legacyId ?? '-'}${i.detail == null ? '' : ' · ${prettyJson(i.detail).replaceAll('\n', ' ')}'}',
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: 12, color: context.bp.muted),
                    ),
                    onTap: () => showLogText(context,
                        title: '${i.entity} · ${i.code}', text: 'รหัสเดิม: ${i.legacyId ?? '-'}\n\n${prettyJson(i.detail)}'),
                  ),
                ),
    );
  }

  List<Widget> _header(ImportRunDetail d) {
    final bp = context.bp;
    final r = d.run;
    return [
      Padding(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
        child: Row(children: [
          Expanded(child: Text(r.modeLabel, style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: bp.text))),
          AdminChip(r.statusLabel, tone: _importTone(r.status)),
        ]),
      ),
      Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16),
        child: Text('เริ่ม ${adminDate(r.startedAt)} · จบ ${adminDate(r.finishedAt)}${r.runBy == null ? '' : ' · โดย ${r.runBy}'}',
            style: TextStyle(fontSize: 12, color: bp.muted)),
      ),
      if (r.counts.isNotEmpty)
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
          child: Table(
            columnWidths: const {0: FlexColumnWidth(2)},
            children: [
              TableRow(children: [
                for (final h in ['ข้อมูล', 'เพิ่ม', 'แก้', 'ข้าม'])
                  Padding(padding: const EdgeInsets.only(bottom: 4), child: Text(h, style: TextStyle(fontSize: 12, color: bp.muted))),
              ]),
              for (final c in r.counts)
                TableRow(children: [
                  Text(c.entity, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 13, color: bp.text)),
                  for (final n in [c.inserted, c.updated, c.skipped]) Text('$n', style: TextStyle(fontSize: 13, color: bp.text)),
                ]),
            ],
          ),
        ),
      Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
        child: Text('ปัญหาที่พบ ${r.issuesCount} รายการ', style: TextStyle(fontWeight: FontWeight.bold, color: bp.text)),
      ),
      if (d.summary.isNotEmpty)
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Wrap(spacing: 6, runSpacing: 6, children: [
            ChoiceChip(
              key: const ValueKey('issue-filter-all'),
              label: const Text('ทั้งหมด'),
              selected: _filter == null,
              onSelected: (_) => setState(() => _filter = null),
            ),
            for (final s in d.summary)
              ChoiceChip(
                key: ValueKey('issue-filter-${s.entity}-${s.code}'),
                label: Text('${s.entity} · ${s.code} (${s.count})'),
                selected: _filter == s,
                onSelected: (_) => setState(() => _filter = s),
              ),
          ]),
        ),
      Divider(color: bp.line),
    ];
  }
}
