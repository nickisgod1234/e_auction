// แอดมิน: บันทึกระบบ (ทาง cm-api · อ่านอย่างเดียว) เท่ากับกลุ่มเมนู "บันทึกระบบ" + "ผลนำเข้าข้อมูลเดิม" ในเว็บหลังบ้าน
// การทำงานแอดมิน (audit) · ผลนำเข้าข้อมูลเดิม · บันทึกจากแอป (รายการ/รวมกลุ่ม) · ประวัติ push · บันทึกของ API
// สิทธิ์ตรวจที่เซิร์ฟเวอร์ ไม่ใช่แอดมิน = 403 แสดงข้อความไทยจากเซิร์ฟเวอร์ · เบอร์โทรเซิร์ฟเวอร์ปิดบังมาแล้ว
import 'package:flutter/material.dart';

import 'package:e_auction/services/admin/admin_log_service.dart';
import 'package:e_auction/theme/bid_palette.dart';
import 'package:e_auction/views/first_page/admin_dashboard/admin_log_app_pages.dart';
import 'package:e_auction/views/first_page/admin_dashboard/admin_log_widgets.dart';
import 'package:e_auction/views/first_page/admin_dashboard/admin_widgets.dart';

/// หน้ารวมชนิดบันทึก (ไม่เรียก API · แต่ละหน้าย่อยถามเซิร์ฟเวอร์เอง)
class AdminLogsPage extends StatelessWidget {
  const AdminLogsPage({super.key, this.service = const AdminLogService()});

  final AdminLogService service;

  @override
  Widget build(BuildContext context) {
    final items = <(String, IconData, String, String, Widget Function())>[
      ('audit', Icons.fact_check_outlined, 'การทำงานของแอดมิน', 'ใครทำอะไร เมื่อไร (audit)', () => AdminAuditLogPage(service: service)),
      ('imports', Icons.move_down, 'ผลนำเข้าข้อมูลเดิม', 'แต่ละรอบ จำนวนที่นำเข้า และปัญหาที่พบ', () => AdminImportRunsPage(service: service)),
      ('app', Icons.phone_iphone, 'บันทึกจากแอป', 'ข้อผิดพลาดที่แอปส่งขึ้นมา ทีละรายการ', () => AdminAppLogsPage(service: service)),
      ('groups', Icons.workspaces_outline, 'บันทึกจากแอป (รวมกลุ่ม)', 'ข้อผิดพลาดเดียวกันรวมเป็นกลุ่ม นับครั้งและเครื่อง',
          () => AdminAppLogGroupsPage(service: service)),
      ('push', Icons.notifications_active_outlined, 'ประวัติแจ้งเตือน push', 'ส่งถึงใคร สำเร็จหรือไม่', () => AdminPushLogsPage(service: service)),
      ('api', Icons.dns_outlined, 'บันทึกของ API', 'log ของเซิร์ฟเวอร์ ใหม่สุดก่อน', () => AdminApiLogsPage(service: service)),
    ];
    final bp = context.bp;
    return Scaffold(
      appBar: AppBar(title: const Text('บันทึกระบบ')),
      body: ListView(
        padding: const EdgeInsets.all(12),
        children: [
          for (final (key, icon, title, subtitle, build) in items)
            Card(
              margin: const EdgeInsets.only(bottom: 8),
              child: ListTile(
                key: ValueKey('log-type-$key'),
                leading: Icon(icon, color: bp.primary),
                title: Text(title, style: TextStyle(fontWeight: FontWeight.bold, color: bp.text)),
                subtitle: Text(subtitle, maxLines: 2, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 12, color: bp.muted)),
                trailing: Icon(Icons.chevron_right, color: bp.faint),
                onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => build())),
              ),
            ),
          Padding(
            padding: const EdgeInsets.all(8),
            child: Text('อ่านอย่างเดียว · เบอร์โทรถูกปิดบัง · ข้อมูลชุดเดียวกับเว็บหลังบ้าน',
                textAlign: TextAlign.center, style: TextStyle(fontSize: 12, color: bp.muted)),
          ),
        ],
      ),
    );
  }
}

/// ส่วนตัวกรองด้านบนของหน้ารายการ
class LogFilterPanel extends StatelessWidget {
  const LogFilterPanel({super.key, required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
        child: Column(children: [
          for (final c in children) Padding(padding: const EdgeInsets.only(bottom: 6), child: c),
        ]),
      );
}

/// บันทึกการทำงานแอดมิน
class AdminAuditLogPage extends StatefulWidget {
  const AdminAuditLogPage({super.key, this.service = const AdminLogService()});

  final AdminLogService service;

  @override
  State<AdminAuditLogPage> createState() => _AdminAuditLogPageState();
}

class _AdminAuditLogPageState extends State<AdminAuditLogPage> {
  final _search = TextEditingController();
  String _q = '';
  String? _actor;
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
      appBar: AppBar(title: const Text('การทำงานของแอดมิน')),
      body: Column(children: [
        LogFilterPanel(children: [
          AdminSearchField(controller: _search, hint: 'ค้นชื่อการกระทำ เช่น account.suspend', onSubmit: (v) => setState(() => _q = v.trim())),
          AdminFilterBar<String>(
            value: _actor,
            keyPrefix: 'audit-actor',
            options: const {null: 'ทุกคน', 'admin_user': 'แอดมินหลังบ้าน', 'biddee_account': 'สมาชิกแอป'},
            onChanged: (v) => setState(() => _actor = v),
          ),
          Align(alignment: Alignment.centerLeft, child: LogDateRangeButton(range: _range, onChanged: (r) => setState(() => _range = r))),
        ]),
        Expanded(
          child: AdminPagedList<AuditLogEntry>(
            key: ValueKey('audit|$_q|$_actor|$_range'),
            emptyText: 'ไม่พบบันทึกตามเงื่อนไข',
            load: (page) => widget.service.audit(page: page, q: _q, actorType: _actor, from: _range?.start, until: _range?.end),
            itemBuilder: (context, e) => ListTile(
              key: ValueKey('log-audit-${e.id}'),
              title: Text(e.action, style: TextStyle(color: bp.text, fontWeight: FontWeight.w600)),
              subtitle: Text(
                [e.actor, if (e.target.isNotEmpty) e.target, adminDate(e.createdAt)].join(' · '),
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: 12, color: bp.muted),
              ),
              onTap: () => showLogText(context,
                  title: e.action,
                  text: 'เวลา: ${adminDate(e.createdAt)}\nผู้ทำ: ${e.actor}\nเป้าหมาย: ${e.target.isEmpty ? '-' : e.target}\n'
                      'IP: ${e.ip ?? '-'}\n\nรายละเอียด:\n${prettyJson(e.meta)}'),
            ),
          ),
        ),
      ]),
    );
  }
}

/// ประวัติแจ้งเตือน push
class AdminPushLogsPage extends StatefulWidget {
  const AdminPushLogsPage({super.key, this.service = const AdminLogService()});

  final AdminLogService service;

  @override
  State<AdminPushLogsPage> createState() => _AdminPushLogsPageState();
}

class _AdminPushLogsPageState extends State<AdminPushLogsPage> {
  final _search = TextEditingController();
  String _q = '';
  String? _status;
  DateTimeRange? _range;

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  AdminTone _tone(String status) => switch (status) {
        'sent' => AdminTone.ok,
        'failed' => AdminTone.bad,
        'pending' => AdminTone.warn,
        _ => AdminTone.muted,
      };

  @override
  Widget build(BuildContext context) {
    final bp = context.bp;
    return Scaffold(
      appBar: AppBar(title: const Text('ประวัติแจ้งเตือน push')),
      body: Column(children: [
        LogFilterPanel(children: [
          AdminSearchField(controller: _search, hint: 'ค้นปลายทาง (topic หรือต้น token)', onSubmit: (v) => setState(() => _q = v.trim())),
          AdminFilterBar<String>(
            value: _status,
            keyPrefix: 'push-status',
            options: const {null: 'ทั้งหมด', 'sent': 'ส่งแล้ว', 'failed': 'ไม่สำเร็จ', 'pending': 'รอส่ง', 'logged': 'จดไว้', 'no_device': 'ไม่มีเครื่องรับ'},
            onChanged: (v) => setState(() => _status = v),
          ),
          Align(alignment: Alignment.centerLeft, child: LogDateRangeButton(range: _range, onChanged: (r) => setState(() => _range = r))),
        ]),
        Expanded(
          child: AdminPagedList<PushLogEntry>(
            key: ValueKey('push|$_q|$_status|$_range'),
            emptyText: 'ไม่พบประวัติ push ตามเงื่อนไข',
            load: (page) => widget.service.push(page: page, q: _q, status: _status, from: _range?.start, until: _range?.end),
            itemBuilder: (context, e) => ListTile(
              key: ValueKey('log-push-${e.id}'),
              title: Text(e.title.isEmpty ? '(ไม่มีหัวข้อ)' : e.title,
                  maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(color: bp.text, fontWeight: FontWeight.w600)),
              subtitle: Text(
                [
                  if (e.body.isNotEmpty) e.body,
                  [e.type ?? '-', e.accountId == null ? e.target : 'สมาชิก #${e.accountId}', adminDate(e.createdAt)].join(' · '),
                  if (e.error != null) 'ผิดพลาด: ${e.error}',
                ].join('\n'),
                maxLines: 3,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: 12, color: bp.muted),
              ),
              trailing: AdminChip(e.statusLabel, tone: _tone(e.status)),
              onTap: () => showLogText(context,
                  title: 'push #${e.id}',
                  text: 'สถานะ: ${e.statusLabel}\nชนิด: ${e.type ?? '-'}\nปลายทาง (${e.targetKind ?? '-'}): ${e.target}\n'
                      'สมาชิก: ${e.accountId ?? '-'}\nสร้าง: ${adminDate(e.createdAt)}\nส่ง: ${adminDate(e.sentAt)}\n\n'
                      '${e.title}\n${e.body}${e.error == null ? '' : '\n\nผิดพลาด: ${e.error}'}'),
            ),
          ),
        ),
      ]),
    );
  }
}

/// บันทึกของ API (ไฟล์ log ของเซิร์ฟเวอร์ · ไม่แบ่งหน้า ใหม่สุดก่อน)
class AdminApiLogsPage extends StatefulWidget {
  const AdminApiLogsPage({super.key, this.service = const AdminLogService()});

  final AdminLogService service;

  @override
  State<AdminApiLogsPage> createState() => _AdminApiLogsPageState();
}

class _AdminApiLogsPageState extends State<AdminApiLogsPage> {
  ApiLogResult? _result;
  bool _loading = true;
  Object? _error;
  String? _file;
  String? _level;
  int _limit = 100;

  /// คำขอล่าสุด · เปลี่ยนไฟล์/ระดับเร็วๆ ผลของคำขอเก่าที่ตอบช้าต้องไม่ทับผลใหม่
  int _request = 0;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final req = ++_request;
    setState(() {
      _loading = _result == null;
      _error = null;
    });
    try {
      final r = await widget.service.api(file: _file, level: _level, limit: _limit);
      if (mounted && req == _request) setState(() => _result = r);
    } catch (error) {
      if (mounted && req == _request) {
        setState(() {
          _error = error;
          _result = null;
        });
      }
    } finally {
      if (mounted && req == _request) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final bp = context.bp;
    final r = _result;
    return Scaffold(
      appBar: AppBar(title: const Text('บันทึกของ API')),
      body: Column(children: [
        LogFilterPanel(children: [
          if (r != null && r.files.isNotEmpty)
            Row(children: [
              Text('ไฟล์', style: TextStyle(color: bp.muted)),
              const SizedBox(width: 12),
              Expanded(
                child: DropdownButton<String>(
                  key: const ValueKey('api-log-file'),
                  isExpanded: true,
                  value: r.files.contains(r.file) ? r.file : null,
                  items: [for (final f in r.files) DropdownMenuItem(value: f, child: Text(f, overflow: TextOverflow.ellipsis))],
                  onChanged: (f) {
                    _file = f;
                    _load();
                  },
                ),
              ),
            ]),
          AdminFilterBar<String>(
            value: _level,
            keyPrefix: 'api-level',
            options: const {null: 'ทุกระดับ', 'error': 'error', 'warning': 'warning', 'critical': 'critical', 'info': 'info', 'debug': 'debug'},
            onChanged: (v) {
              setState(() => _level = v);
              _load();
            },
          ),
        ]),
        Expanded(
          child: _loading
              ? const Center(child: CircularProgressIndicator())
              : RefreshIndicator(
                  onRefresh: _load,
                  child: _error != null
                      ? AdminMessage.error(_error!, onRetry: _load)
                      : (r == null || r.entries.isEmpty)
                          ? const AdminMessage(icon: Icons.inbox_outlined, text: 'ไม่มีบันทึกในไฟล์นี้ตามเงื่อนไข')
                          : ListView.separated(
                              physics: const AlwaysScrollableScrollPhysics(),
                              padding: const EdgeInsets.only(bottom: 24),
                              itemCount: r.entries.length + 1,
                              separatorBuilder: (_, __) => Divider(height: 1, color: bp.line),
                              itemBuilder: (context, i) {
                                if (i == r.entries.length) return _moreButton(r.entries.length);
                                final e = r.entries[i];
                                return ListTile(
                                  key: ValueKey('log-api-$i'),
                                  dense: true,
                                  title: Row(children: [
                                    if (e.level != null) ...[AdminChip(e.level!, tone: logLevelTone(e.level)), const SizedBox(width: 8)],
                                    Expanded(
                                      child: Text(e.time ?? '-', style: TextStyle(fontSize: 12, color: bp.muted)),
                                    ),
                                  ]),
                                  subtitle: Text(e.text,
                                      maxLines: 3, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 12, color: bp.text)),
                                  onTap: () => showLogText(context, title: e.level ?? 'log', text: e.text),
                                );
                              },
                            ),
                ),
        ),
      ]),
    );
  }

  /// ท้ายรายการ: ขอเพิ่มเป็น 300 รายการ (สูงสุดที่เซิร์ฟเวอร์ให้)
  Widget _moreButton(int shown) {
    if (_limit >= 300 || shown < _limit) {
      return Padding(
        padding: const EdgeInsets.all(16),
        child: Text('แสดง $shown รายการล่าสุด', textAlign: TextAlign.center, style: TextStyle(fontSize: 12, color: context.bp.muted)),
      );
    }
    return Center(
      child: TextButton(
        key: const ValueKey('api-log-more'),
        onPressed: () {
          _limit = 300;
          _load();
        },
        child: const Text('แสดงเพิ่ม (300 รายการล่าสุด)'),
      ),
    );
  }
}
