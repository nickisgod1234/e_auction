import 'admin_api.dart';

/// สถานะการส่งเหตุการณ์ให้ระบบภายนอก (ERP ทาง ง · cm-api ส่งให้เอง) · ไม่มี URL เต็มหรือ secret
class IntegrationPush {
  IntegrationPush(Map<String, dynamic> json)
      : enabled = json.flag('enabled'),
        state = json.str('state'),
        host = json.str('host'),
        problem = json.str('problem'),
        pending = json.integer('pending'),
        lastAttemptAt = json.time('last_attempt_at'),
        lastSuccessAt = json.time('last_success_at'),
        lastError = json.str('last_error'),
        failures = json.integer('failures'),
        nextAttemptAt = json.time('next_attempt_at'),
        sentCount = json.integer('sent_count'),
        cutoverAt = json.time('cutover_at'),
        rejections = json.integer('rejections'),
        maxAttempts = json.integer('max_attempts'),
        skipped = json.integer('skipped'),
        skippedItems = [
          for (final e in (json['skipped_items'] is List ? json['skipped_items'] as List : const []))
            if (e is Map) IntegrationSkip(Map<String, dynamic>.from(e)),
        ];

  final bool enabled;

  /// off · misconfigured · waiting_cutover · error · skipped · ok · busy
  final String state;
  final String host;
  final String problem;
  final int pending;
  final DateTime? lastAttemptAt;
  final DateTime? lastSuccessAt;
  final String lastError;
  final int failures;
  final DateTime? nextAttemptAt;
  final int sentCount;
  final DateTime? cutoverAt;

  /// ครั้งที่รายการปัจจุบันถูกปลายทางปฏิเสธ (HTTP 4xx)
  final int rejections;

  /// ถูกปฏิเสธครบกี่ครั้งจึงข้าม (0 = ไม่ข้าม)
  final int maxAttempts;

  /// จำนวนรายการที่ข้ามแล้วและแอดมินยังไม่จัดการ
  final int skipped;

  /// รายการที่ข้าม (ล่าสุด 20 รายการ)
  final List<IntegrationSkip> skippedItems;

  /// ข้อความไทยของสถานะ
  String get stateLabel => switch (state) {
        'off' => 'ไม่ได้ตั้งส่ง (ดึงอย่างเดียว)',
        'misconfigured' => 'ตั้งค่าไม่ครบ',
        'waiting_cutover' => 'รอวันเปลี่ยนระบบ',
        'error' => 'ส่งล่าสุดไม่สำเร็จ',
        'skipped' => 'มีรายการที่ข้าม',
        'busy' => 'กำลังส่งอยู่',
        'ok' => 'ส่งปกติ',
        _ => state.isEmpty ? '-' : state,
      };
}

/// เหตุการณ์ที่ปลายทางปฏิเสธครบ N ครั้งจึงถูกข้าม (รอแอดมินส่งอีกครั้งหรือรับทราบ) · last_error ไม่มี URL เต็มหรือ secret
class IntegrationSkip {
  IntegrationSkip(Map<String, dynamic> json)
      : id = json.integer('id'),
        outboxId = json.integer('outbox_id'),
        topic = json.str('topic'),
        event = json.str('event'),
        attempts = json.integer('attempts'),
        lastStatus = json.intOrNull('last_status'),
        lastError = json.str('last_error'),
        skippedAt = json.time('skipped_at');

  final int id;
  final int outboxId;
  final String topic;
  final String event;
  final int attempts;
  final int? lastStatus;
  final String lastError;
  final DateTime? skippedAt;
}

/// ack ที่ค้างเกิน 1 ชม. ต่อ topic
typedef StaleAck = ({String topic, int count, DateTime? oldest});

/// ระบบที่เชื่อมต่อ 1 ระบบ (`GET /biddee/admin/integrations`) เท่ากับหน้า "ระบบที่เชื่อมต่อ" ในเว็บหลังบ้าน
class AdminIntegration {
  AdminIntegration(Map<String, dynamic> json)
      : id = json.integer('id'),
        name = json.str('name'),
        keyPrefix = json.str('key_prefix'),
        scopes = (json['scopes'] is List ? json['scopes'] as List : const []).map((e) => '$e').toList(),
        status = json.str('status'),
        usable = json.flag('usable'),
        expiresAt = json.time('expires_at'),
        lastUsedAt = json.time('last_used_at'),
        staleAcks = [
          for (final e in (json['stale_acks'] is List ? json['stale_acks'] as List : const []))
            if (e is Map)
              (
                topic: '${e['topic'] ?? ''}',
                count: Map<String, dynamic>.from(e).integer('count'),
                oldest: Map<String, dynamic>.from(e).time('oldest'),
              ),
        ],
        push = IntegrationPush(json.child('push'));

  final int id;
  final String name;
  final String keyPrefix;
  final List<String> scopes;
  final String status;
  final bool usable;
  final DateTime? expiresAt;
  final DateTime? lastUsedAt;
  final List<StaleAck> staleAcks;
  final IntegrationPush push;
}

/// ผลกด "ส่งใหม่ตอนนี้"
class PushRetryResult {
  PushRetryResult(Map<String, dynamic> json)
      : sent = json.child('result').integer('sent'),
        failed = json.child('result').integer('failed'),
        state = json.child('result').str('state'),
        message = json.child('result').str('message'),
        row = AdminIntegration(json);

  final int sent;
  final int failed;
  final String state;
  final String message;

  /// แถวหลังส่ง (สถานะล่าสุด)
  final AdminIntegration row;
}

/// ผลกด "ส่งอีกครั้ง" / "ส่งรายการที่ข้ามทั้งหมด" / "รับทราบ" ของรายการที่ข้าม
class PushSkipResult {
  PushSkipResult(Map<String, dynamic> json)
      : resent = json.child('result').integer('resent'),
        failed = json.child('result').integer('failed'),
        dismissed = json.child('result').flag('dismissed'),
        state = json.child('result').str('state'),
        message = json.child('result').str('message'),
        remaining = json.child('result').integer('remaining'),
        row = AdminIntegration(json);

  final int resent;
  final int failed;
  final bool dismissed;
  final String state;
  final String message;

  /// รายการที่ข้ามซึ่งยังค้างหลังคำขอนี้ (ส่งทั้งหมดทำครั้งละไม่เกิน 20 รายการ)
  final int remaining;

  /// ส่งได้จริงอย่างน้อย 1 รายการและไม่มีรายการที่ล้ม · busy/off/misconfigured/nothing หรือ resent 0 ไม่ถือว่าสำเร็จ
  bool get succeeded => failed == 0 && state == 'ok' && resent > 0;

  /// ข้อความเมื่อไม่ได้ส่ง (เซิร์ฟเวอร์ไม่ส่งข้อความมา)
  String get notSentText => message.isNotEmpty
      ? message
      : switch (state) {
          'busy' => 'กำลังส่งอยู่ในอีกรอบ ลองใหม่อีกครั้งภายหลัง',
          'off' => 'ไม่ได้ตั้งส่งให้ระบบนี้',
          'misconfigured' => 'ตั้งค่าปลายทางไม่ถูกต้อง',
          'nothing' => 'ไม่มีรายการที่ข้ามค้างอยู่',
          _ => 'ยังไม่ได้ส่ง',
        };

  /// แถวหลังจัดการ (สถานะล่าสุด)
  final AdminIntegration row;
}

/// ระบบที่เชื่อมต่อ (ERP ฯลฯ) จากเมนูแอดมินในแอป · ออก/เพิกถอนคีย์ทำได้เฉพาะเว็บหลังบ้าน
class AdminIntegrationService {
  const AdminIntegrationService();

  static const _base = '/biddee/admin/integrations';

  Future<List<AdminIntegration>> list() async => (await AdminApi.list(_base)).map(AdminIntegration.new).toList();

  /// ส่งเหตุการณ์ที่ค้างทันทีโดยไม่รอเวลาลองใหม่ (บันทึก audit ที่เซิร์ฟเวอร์)
  Future<PushRetryResult> retry(int id) async => PushRetryResult(await AdminApi.map('POST', '$_base/$id/push-retry'));

  /// ส่งรายการที่ข้ามอีกครั้ง 1 รายการ (สำเร็จ = ปิดเตือน · ไม่สำเร็จ = คงค้าง)
  Future<PushSkipResult> resendSkip(int clientId, int skipId) async =>
      PushSkipResult(await AdminApi.map('POST', '$_base/$clientId/skips/$skipId/resend'));

  /// ส่งรายการที่ข้ามทั้งหมดของระบบนี้อีกครั้ง
  Future<PushSkipResult> resendAllSkips(int clientId) async =>
      PushSkipResult(await AdminApi.map('POST', '$_base/$clientId/skips/resend-all'));

  /// รับทราบ (ปิดเตือนโดยไม่ส่ง) ต้องมีเหตุผล 3–1000 ตัว
  Future<PushSkipResult> dismissSkip(int clientId, int skipId, String reason) async =>
      PushSkipResult(await AdminApi.map('POST', '$_base/$clientId/skips/$skipId/dismiss', body: {'reason': reason}));
}
