import 'admin_api.dart';

/// หนึ่งหน้าของรายการที่แบ่งหน้า · [hasMore] = ได้ครบ [perPage] แถว (อาจมีหน้าถัดไป)
///
/// ตัวเชื่อม cm-api คืนเฉพาะ `data` ไม่คืน `meta` จึงตัดสินหน้าสุดท้ายจากจำนวนแถว (แบบเดียวกับกล่องแจ้งเตือน)
class LogPage<T> {
  const LogPage(this.items, {required this.page, required this.perPage});

  final List<T> items;
  final int page;
  final int perPage;

  bool get hasMore => items.length >= perPage;
}

/// บันทึกการทำงานแอดมิน 1 แถว (`GET /biddee/admin/logs/audit`)
class AuditLogEntry {
  AuditLogEntry(Map<String, dynamic> json)
      : id = json.integer('id'),
        createdAt = json.time('created_at'),
        action = json.str('action'),
        actorType = json.strOrNull('actor_type'),
        actorLabel = json.strOrNull('actor_label') ?? 'ระบบ',
        actorId = json.intOrNull('actor_id'),
        targetLabel = json.strOrNull('target_label'),
        targetId = json.strOrNull('target_id'),
        meta = json['meta'] is Map ? Map<String, dynamic>.from(json['meta'] as Map) : null,
        ip = json.strOrNull('ip');

  final int id;
  final DateTime? createdAt;
  final String action;
  final String? actorType;
  final String actorLabel;
  final int? actorId;
  final String? targetLabel;
  final String? targetId;
  final Map<String, dynamic>? meta;
  final String? ip;

  /// "แอดมินหลังบ้าน #3" / "ระบบ"
  String get actor => actorId == null ? actorLabel : '$actorLabel #$actorId';

  /// "Account #52" / ""
  String get target => targetLabel == null ? '' : '$targetLabel${targetId == null ? '' : ' #$targetId'}';
}

/// จำนวนที่นำเข้าของ 1 ชนิดข้อมูล
typedef ImportCount = ({String entity, int inserted, int updated, int skipped});

/// สรุป issue ตามชนิดข้อมูล + รหัส
typedef ImportIssueSummary = ({String entity, String code, int count});

/// รอบนำเข้าข้อมูลเดิม 1 รอบ (`GET /biddee/admin/logs/imports`)
class ImportRunEntry {
  ImportRunEntry(Map<String, dynamic> json)
      : id = json.integer('id'),
        mode = json.str('mode'),
        status = json.str('status'),
        startedAt = json.time('started_at'),
        finishedAt = json.time('finished_at'),
        counts = [
          for (final c in (json['counts'] is List ? json['counts'] as List : const []))
            if (c is Map)
              (
                entity: '${c['entity'] ?? ''}',
                inserted: Map<String, dynamic>.from(c).integer('inserted'),
                updated: Map<String, dynamic>.from(c).integer('updated'),
                skipped: Map<String, dynamic>.from(c).integer('skipped'),
              ),
        ],
        issuesCount = json.integer('issues_count'),
        runBy = json.strOrNull('run_by');

  final int id;
  final String mode;
  final String status;
  final DateTime? startedAt;
  final DateTime? finishedAt;
  final List<ImportCount> counts;
  final int issuesCount;
  final String? runBy;

  String get modeLabel => switch (mode) {
        'dry_run' => 'ลองอ่าน (dry run)',
        'rehearsal' => 'ซ้อม',
        'final' => 'รอบจริง',
        'delta' => 'ส่วนเพิ่ม',
        _ => mode,
      };

  String get statusLabel => switch (status) {
        'running' => 'กำลังทำ',
        'succeeded' => 'สำเร็จ',
        'failed' => 'ล้มเหลว',
        _ => status,
      };

  int get totalInserted => counts.fold(0, (s, c) => s + c.inserted);
  int get totalUpdated => counts.fold(0, (s, c) => s + c.updated);
  int get totalSkipped => counts.fold(0, (s, c) => s + c.skipped);
}

/// issue 1 แถวของรอบนำเข้า
class ImportIssueEntry {
  ImportIssueEntry(Map<String, dynamic> json)
      : id = json.integer('id'),
        entity = json.str('entity'),
        legacyId = json.strOrNull('legacy_id'),
        code = json.str('code'),
        detail = json['detail'] is Map ? Map<String, dynamic>.from(json['detail'] as Map) : null,
        createdAt = json.time('created_at');

  final int id;
  final String entity;
  final String? legacyId;
  final String code;
  final Map<String, dynamic>? detail;
  final DateTime? createdAt;
}

/// รายละเอียดรอบนำเข้า (`GET /biddee/admin/logs/imports/{id}`) · [issues] เป็นหน้าที่ขอ
class ImportRunDetail {
  ImportRunDetail(Map<String, dynamic> json)
      : run = ImportRunEntry(json),
        only = json['only'],
        sources = json['sources'],
        summary = [
          for (final s in (json['issue_summary'] is List ? json['issue_summary'] as List : const []))
            if (s is Map)
              (entity: '${s['entity'] ?? ''}', code: '${s['code'] ?? ''}', count: Map<String, dynamic>.from(s).integer('count')),
        ],
        issues = [
          for (final i in (json['issues'] is List ? json['issues'] as List : const []))
            if (i is Map) ImportIssueEntry(Map<String, dynamic>.from(i)),
        ];

  final ImportRunEntry run;
  final Object? only;
  final Object? sources;
  final List<ImportIssueSummary> summary;
  final List<ImportIssueEntry> issues;
}

/// บันทึกจากแอป 1 แถว (`GET /biddee/admin/logs/app`) · รายละเอียด (stack/context) มาเมื่อเปิดดูทีละรายการ
class AppLogEntry {
  AppLogEntry(Map<String, dynamic> json)
      : id = json.integer('id'),
        occurredAt = json.time('occurred_at'),
        receivedAt = json.time('received_at'),
        level = json.str('level'),
        message = json.str('message'),
        appVersion = json.strOrNull('app_version'),
        platform = json.strOrNull('platform'),
        deviceModel = json.strOrNull('device_model'),
        accountId = json.intOrNull('account_id'),
        fingerprint = json.strOrNull('fingerprint'),
        stack = json.strOrNull('stack'),
        context = json['context'] is Map ? Map<String, dynamic>.from(json['context'] as Map) : null,
        osVersion = json.strOrNull('os_version'),
        build = json.strOrNull('build'),
        deviceId = json.strOrNull('device_id');

  final int id;
  final DateTime? occurredAt;
  final DateTime? receivedAt;
  final String level;
  final String message;
  final String? appVersion;
  final String? platform;
  final String? deviceModel;
  final int? accountId;
  final String? fingerprint;

  // มีเฉพาะผลจาก [AdminLogService.appLog]
  final String? stack;
  final Map<String, dynamic>? context;
  final String? osVersion;
  final String? build;
  final String? deviceId;
}

/// บันทึกจากแอปรวมกลุ่มตาม fingerprint (`GET /biddee/admin/logs/app/groups`)
class AppLogGroupEntry {
  AppLogGroupEntry(Map<String, dynamic> json)
      : fingerprint = json.str('fingerprint'),
        level = json.str('level'),
        message = json.str('message'),
        occurrences = json.integer('occurrences'),
        devices = json.integer('devices'),
        firstSeen = json.time('first_seen'),
        lastSeen = json.time('last_seen'),
        latestVersion = json.strOrNull('latest_version');

  final String fingerprint;
  final String level;
  final String message;
  final int occurrences;
  final int devices;
  final DateTime? firstSeen;
  final DateTime? lastSeen;
  final String? latestVersion;
}

/// ประวัติแจ้งเตือน push 1 แถว (`GET /biddee/admin/logs/push`) · token ของเครื่องเซิร์ฟเวอร์ตัดเหลือหัวมาแล้ว
class PushLogEntry {
  PushLogEntry(Map<String, dynamic> json)
      : id = json.integer('id'),
        createdAt = json.time('created_at'),
        type = json.strOrNull('type'),
        targetKind = json.strOrNull('target_kind'),
        target = json.str('target'),
        accountId = json.intOrNull('account_id'),
        title = json.str('title'),
        body = json.str('body'),
        status = json.str('status'),
        error = json.strOrNull('error'),
        sentAt = json.time('sent_at');

  final int id;
  final DateTime? createdAt;
  final String? type;
  final String? targetKind;
  final String target;
  final int? accountId;
  final String title;
  final String body;
  final String status;
  final String? error;
  final DateTime? sentAt;

  String get statusLabel => switch (status) {
        'pending' => 'รอส่ง',
        'sent' => 'ส่งแล้ว',
        'failed' => 'ส่งไม่สำเร็จ',
        'logged' => 'จดไว้ (ไม่ได้ส่งจริง)',
        // ผู้ใช้ไม่มีเครื่องที่ลงทะเบียนและยัง login อยู่ (เซิร์ฟเวอร์ส่ง push ถึงเครื่องโดยตรง · ยังขึ้นในกล่องแจ้งเตือน)
        'no_device' => 'ไม่มีเครื่องรับ',
        _ => status,
      };
}

/// บันทึกของ API 1 รายการ (ไฟล์ storage/logs) · [time] [channel] [level] เป็น null เมื่อแยกหัวไม่ได้
class ApiLogEntry {
  ApiLogEntry(Map<String, dynamic> json)
      : time = json.strOrNull('time'),
        channel = json.strOrNull('channel'),
        level = json.strOrNull('level'),
        text = json.str('text');

  final String? time;
  final String? channel;
  final String? level;
  final String text;
}

/// ผลอ่านบันทึกของ API (`GET /biddee/admin/logs/api`) · ไม่แบ่งหน้า ใหม่สุดก่อน
class ApiLogResult {
  ApiLogResult(Map<String, dynamic> json)
      : files = (json['files'] is List ? json['files'] as List : const []).map((e) => '$e').toList(),
        file = json.strOrNull('file'),
        entries = [
          for (final e in (json['entries'] is List ? json['entries'] as List : const []))
            if (e is Map) ApiLogEntry(Map<String, dynamic>.from(e)),
        ];

  final List<String> files;
  final String? file;
  final List<ApiLogEntry> entries;
}

/// ดูบันทึกระบบจากเมนูแอดมินในแอป (อ่านอย่างเดียว) เท่ากับกลุ่มเมนู "บันทึกระบบ" + "ผลนำเข้าข้อมูลเดิม" ในเว็บหลังบ้าน
///
/// สิทธิ์ตรวจที่เซิร์ฟเวอร์ (ไม่ใช่แอดมิน = 403 → [AppError] ข้อความไทย) · เบอร์โทรเซิร์ฟเวอร์ปิดบังมาแล้วทุกช่อง
/// ช่วงวันที่ส่งเป็น `Y-m-d` ตามเวลาไทย (เซิร์ฟเวอร์ตีความเป็นวันเต็มตามเวลาไทย)
class AdminLogService {
  const AdminLogService({this.perPage = 30});

  static const _base = '/biddee/admin/logs';

  /// แถวต่อหน้า (เซิร์ฟเวอร์รับ 1–100)
  final int perPage;

  /// ระดับของบันทึกจากแอป
  static const appLevels = ['warning', 'error', 'fatal'];

  /// ระดับของบันทึก API
  static const apiLevels = ['error', 'warning', 'info', 'notice', 'debug', 'critical', 'alert', 'emergency'];

  /// วันที่แบบ `2026-12-09` (null = ไม่กรอง)
  static String? day(DateTime? d) => d == null
      ? null
      : '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

  static String? _trim(String? s) => (s == null || s.trim().isEmpty) ? null : s.trim();

  Future<LogPage<T>> _page<T>(String path, int page, Map<String, Object?> params, T Function(Map<String, dynamic>) map) async {
    final rows = await AdminApi.list(path, {...params, 'page': page, 'per_page': perPage});
    return LogPage(rows.map(map).toList(), page: page, perPage: perPage);
  }

  /// [q] ค้นชื่อการกระทำ · [actorType] `admin_user` | `biddee_account`
  Future<LogPage<AuditLogEntry>> audit({int page = 1, String? q, String? actorType, int? actorId, DateTime? from, DateTime? until}) =>
      _page('$_base/audit', page, {'q': _trim(q), 'actor_type': actorType, 'actor_id': actorId, 'from': day(from), 'until': day(until)},
          AuditLogEntry.new);

  /// [mode] `dry_run` | `rehearsal` | `final` | `delta` · [status] `running` | `succeeded` | `failed`
  Future<LogPage<ImportRunEntry>> imports({int page = 1, String? mode, String? status}) =>
      _page('$_base/imports', page, {'mode': mode, 'status': status}, ImportRunEntry.new);

  /// รายละเอียดรอบนำเข้า · [page] เป็นหน้าของรายการ issue (กรองด้วย [entity] / [code])
  Future<ImportRunDetail> importRun(int id, {int page = 1, String? entity, String? code}) async => ImportRunDetail(await AdminApi.map(
      'GET', '$_base/imports/$id${AdminApi.query({'entity': entity, 'code': code, 'page': page, 'per_page': perPage})}'));

  /// [q] ค้นในข้อความ · [level] ดู [appLevels] · [platform] `ios` | `android` | `web` · [fingerprint] = รายการของกลุ่มนั้น
  Future<LogPage<AppLogEntry>> appLogs(
          {int page = 1, String? q, String? level, String? platform, String? appVersion, int? accountId, String? fingerprint, DateTime? from, DateTime? until}) =>
      _page(
          '$_base/app',
          page,
          {
            'q': _trim(q),
            'level': level,
            'platform': platform,
            'app_version': _trim(appVersion),
            'account_id': accountId,
            'fingerprint': fingerprint,
            'from': day(from),
            'until': day(until),
          },
          AppLogEntry.new);

  /// log จากแอป 1 รายการพร้อม stack / context
  Future<AppLogEntry> appLog(int id) async => AppLogEntry(await AdminApi.map('GET', '$_base/app/$id'));

  /// รวมกลุ่มตาม fingerprint · ล่าสุดก่อน
  Future<LogPage<AppLogGroupEntry>> appGroups({int page = 1, String? level}) =>
      _page('$_base/app/groups', page, {'level': level}, AppLogGroupEntry.new);

  /// [q] ค้นในปลายทาง (topic / หัว token) · [status] `pending` | `sent` | `failed` | `logged`
  Future<LogPage<PushLogEntry>> push(
          {int page = 1, String? q, String? status, String? type, int? accountId, DateTime? from, DateTime? until}) =>
      _page('$_base/push', page,
          {'q': _trim(q), 'status': status, 'type': _trim(type), 'account_id': accountId, 'from': day(from), 'until': day(until)},
          PushLogEntry.new);

  /// [file] ชื่อจาก [ApiLogResult.files] (null = ไฟล์ล่าสุด) · [limit] 1–300
  Future<ApiLogResult> api({String? file, String? level, int limit = 100}) async => ApiLogResult(
      await AdminApi.map('GET', '$_base/api${AdminApi.query({'file': file, 'level': level, 'limit': limit})}'));
}
