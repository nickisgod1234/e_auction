import 'admin_api.dart';

/// ตัวเลือก 1 ตัวของช่องแบบ select
typedef ConfigOption = ({String value, String label});

/// ค่ายอีเมลสำเร็จรูป (`presets[]` ของกลุ่ม mail) · เลือกแล้วเติม host พอร์ต การเข้ารหัส · [host] null = กรอกเอง (custom)
typedef MailPreset = ({String key, String label, String? host, int? port, String? encryption, String? help});

/// ช่องตั้งค่า 1 ช่อง (`fields[]` ของ `/biddee/admin/system-settings/{group}`)
///
/// ค่าลับ ([secret]) เซิร์ฟเวอร์ไม่ส่ง `value` มาเลย มีแค่ [isSet] · ช่องที่ [locked] ตั้งใน .env บนเซิร์ฟเวอร์ แก้จากแอปไม่ได้
class ConfigField {
  ConfigField(Map<String, dynamic> json)
      : key = json.str('key'),
        label = json.strOrNull('label') ?? json.str('key'),
        type = json.strOrNull('type') ?? 'text',
        secret = json.flag('secret'),
        env = json.strOrNull('env'),
        source = json.strOrNull('source') ?? 'default',
        locked = json.flag('locked'),
        isSet = json.flag('is_set'),
        value = json['value'],
        help = json.strOrNull('help'),
        lockedReason = json.strOrNull('locked_reason'),
        options = [
          for (final o in (json['options'] is List ? json['options'] as List : const []))
            if (o is Map) (value: '${o['value'] ?? ''}', label: '${o['label'] ?? o['value'] ?? ''}'),
        ];

  final String key;
  final String label;

  /// `select | text | email | url | int | bool | secret | service_account`
  final String type;
  final bool secret;

  /// ชื่อตัวแปรใน .env ที่ล็อกช่องนี้ได้ (null = ไม่มี)
  final String? env;

  /// `env | database | default | file`
  final String source;
  final bool locked;
  final bool isSet;

  /// ค่าที่ใช้อยู่ (bool / int / String / null) · ค่าลับไม่มี
  final Object? value;
  final String? help;
  final String? lockedReason;
  final List<ConfigOption> options;

  /// อัปโหลดผ่าน endpoint แยก ไม่อยู่ในฟอร์มแก้ไข
  bool get isServiceAccount => type == 'service_account';

  /// แก้ในฟอร์มได้
  bool get editable => !locked && !isServiceAccount;

  /// ค่าปัจจุบันเป็นข้อความ (ไว้ใส่ช่องกรอก/เทียบว่าแก้หรือไม่) · null = ''
  String get text => value == null ? '' : '$value';

  /// ป้ายสถานะ: ตั้งใน .env / ตั้งแล้ว / ยังไม่ตั้ง
  ConfigStatus get status {
    if (locked) return source == 'file' ? ConfigStatus.file : ConfigStatus.env;
    if (source == 'database') return ConfigStatus.set;
    if (secret) return isSet ? ConfigStatus.set : ConfigStatus.unset;
    if (source == 'default' && text.isNotEmpty) return ConfigStatus.defaults;
    return isSet && source != 'default' ? ConfigStatus.set : ConfigStatus.unset;
  }

  /// ค่าที่แสดงบนการ์ด (ค่าลับไม่แสดง · select แสดงป้ายของตัวเลือก)
  String get display {
    if (secret || isServiceAccount) return isSet ? 'ตั้งแล้ว (ซ่อนค่า)' : '-';
    if (type == 'bool') return value == true ? 'เปิด' : 'ปิด';
    if (value == null || text.isEmpty) return '-';
    if (type == 'select') {
      for (final o in options) {
        if (o.value == text) return o.label;
      }
    }
    return text;
  }
}

/// สถานะช่อง (ป้ายบนการ์ด)
enum ConfigStatus {
  /// ตั้งใน .env บนเซิร์ฟเวอร์ (ชนะค่าในหน้านี้ แก้จากแอปไม่ได้)
  env('ตั้งใน .env'),

  /// service account ใช้ไฟล์เดิมบนเซิร์ฟเวอร์
  file('ใช้ไฟล์บนเซิร์ฟเวอร์'),

  /// ตั้งจากหน้านี้ (เก็บในฐาน)
  set('ตั้งแล้ว'),

  /// ใช้ค่าเริ่มต้นของระบบ
  defaults('ค่าเริ่มต้น'),
  unset('ยังไม่ตั้ง');

  const ConfigStatus(this.label);
  final String label;
}

/// service account ของ Firebase ที่ระบบใช้อยู่ (เฉพาะกลุ่ม push)
class ServiceAccountInfo {
  ServiceAccountInfo(Map<String, dynamic> json)
      : source = json.strOrNull('source') ?? 'none',
        projectId = json.strOrNull('project_id'),
        clientEmail = json.strOrNull('client_email');

  /// `file | database | none`
  final String source;
  final String? projectId;
  final String? clientEmail;

  String get sourceLabel => switch (source) {
        'file' => 'ใช้ไฟล์เดิมบนเซิร์ฟเวอร์ (FCM_CREDENTIALS)',
        'database' => 'อัปโหลดจากหน้านี้',
        _ => 'ยังไม่มี',
      };
}

/// กลุ่มตั้งค่า 1 กลุ่ม (mail sms push notify erp general)
class ConfigGroup {
  ConfigGroup(Map<String, dynamic> json)
      : group = json.str('group'),
        label = json.strOrNull('label') ?? json.str('group'),
        updatedAt = json.time('updated_at'),
        testable = json.flag('testable'),
        help = json.strOrNull('help'),
        targetsFromEnv = json.flag('targets_from_env'),
        serviceAccount = json['service_account'] is Map ? ServiceAccountInfo(json.child('service_account')) : null,
        preset = json.strOrNull('preset'),
        presets = [
          for (final p in (json['presets'] is List ? json['presets'] as List : const []))
            if (p is Map)
              (
                key: '${p['key'] ?? ''}',
                label: '${p['label'] ?? p['key'] ?? ''}',
                host: p['host'] is String ? p['host'] as String : null,
                port: p['port'] is int ? p['port'] as int : int.tryParse('${p['port'] ?? ''}'),
                encryption: p['encryption'] is String ? p['encryption'] as String : null,
                help: p['help'] is String ? p['help'] as String : null,
              ),
        ],
        fields = [
          for (final f in (json['fields'] is List ? json['fields'] as List : const []))
            if (f is Map) ConfigField(Map<String, dynamic>.from(f)),
        ];

  final String group;
  final String label;
  final DateTime? updatedAt;
  final bool testable;

  /// คำอธิบายของกลุ่ม (เช่น การแจ้งเตือน: push ผู้ชนะ/แชทปิดไม่ได้)
  final String? help;

  /// ERP: ปลายทางทั้งชุดมาจาก .env (INTEGRATION_PUSH_TARGETS)
  final bool targetsFromEnv;

  /// เฉพาะ push
  final ServiceAccountInfo? serviceAccount;

  /// เฉพาะ mail: ค่ายที่ตรงกับ host ที่ใช้อยู่ (null = ยังไม่ตั้ง) และรายการค่ายให้เลือก
  final String? preset;
  final List<MailPreset> presets;

  MailPreset? presetOf(String? key) {
    for (final p in presets) {
      if (p.key == key) return p;
    }
    return null;
  }
  final List<ConfigField> fields;

  ConfigField? field(String key) {
    for (final f in fields) {
      if (f.key == key) return f;
    }
    return null;
  }

  int get lockedCount => fields.where((f) => f.locked).length;

  /// ช่องที่ยังไม่ตั้ง (ไม่นับช่องที่มีค่าเริ่มต้น)
  int get unsetCount => fields.where((f) => f.status == ConfigStatus.unset).length;

  /// แปลงค่าที่แก้ในฟอร์ม ([edited] key → ข้อความ/bool) เป็น body ของ PUT · ส่งเฉพาะช่องที่เปลี่ยน
  ///
  /// - ช่องที่ล็อกหรือ service account ไม่ส่ง
  /// - ค่าลับ: ว่าง = ไม่เปลี่ยน (ไม่ส่ง) · ลบต้องอยู่ใน [clear]
  /// - ช่องอื่นที่ลบจนว่าง = ส่ง null (กลับค่าเริ่มต้น) · int แปลงเป็นตัวเลข
  ({Map<String, Object?> values, List<String> clear}) diff(Map<String, Object?> edited, {Set<String> clear = const {}}) {
    final values = <String, Object?>{};
    final clears = <String>[];
    for (final f in fields) {
      if (!f.editable) continue;
      if (f.secret) {
        final v = '${edited[f.key] ?? ''}'.trim();
        if (v.isNotEmpty) {
          values[f.key] = v;
        } else if (clear.contains(f.key) && f.isSet) {
          clears.add(f.key);
        }
        continue;
      }
      if (!edited.containsKey(f.key)) continue;
      final raw = edited[f.key];
      if (f.type == 'bool') {
        final v = raw == true;
        if (v != (f.value == true)) values[f.key] = v;
        continue;
      }
      final v = '${raw ?? ''}'.trim();
      if (v == f.text.trim()) continue;
      values[f.key] = v.isEmpty ? null : (f.type == 'int' ? int.tryParse(v) ?? v : v);
    }
    return (values: values, clear: clears);
  }
}

/// ผลบันทึก: กลุ่มล่าสุด + ช่องที่เปลี่ยน/ล้าง/ถูกข้าม (ล็อกด้วย .env)
class ConfigSaveResult {
  ConfigSaveResult(Map<String, dynamic> json)
      : group = ConfigGroup(json),
        changed = _names(json['changed']),
        cleared = _names(json['cleared']),
        ignored = _names(json['ignored']);

  final ConfigGroup group;
  final List<String> changed;
  final List<String> cleared;
  final List<String> ignored;

  bool get nothingChanged => changed.isEmpty && cleared.isEmpty;

  static List<String> _names(Object? v) => v is List ? v.map((e) => '$e').toList() : const [];

  /// ข้อความสรุปภาษาไทย (ใช้ชื่อช่องจากกลุ่ม)
  String get summary {
    String names(List<String> keys) => keys.map((k) => group.field(k)?.label ?? k).join(', ');
    final parts = <String>[
      if (nothingChanged) 'ไม่มีค่าที่เปลี่ยน',
      if (changed.isNotEmpty) 'บันทึกแล้ว: ${names(changed)}',
      if (cleared.isNotEmpty) 'ล้างค่า: ${names(cleared)}',
      if (ignored.isNotEmpty) 'ข้าม (ตั้งใน .env): ${names(ignored)}',
    ];
    return parts.join(' · ');
  }
}

/// ผลปุ่มทดสอบ (ตอบ 200 เสมอ ดู [ok]) · [message] เป็นภาษาไทยจากเซิร์ฟเวอร์
class ConfigTestResult {
  ConfigTestResult(Map<String, dynamic> json)
      : group = json.str('group'),
        ok = json.flag('ok'),
        message = json.strOrNull('message') ?? (json.flag('ok') ? 'ทดสอบผ่าน' : 'ทดสอบไม่ผ่าน'),
        raw = json;

  final String group;
  final bool ok;
  final String message;

  /// รายละเอียดเพิ่มของแต่ละกลุ่ม (sent mailer credits http_status ฯลฯ)
  final Map<String, dynamic> raw;
}

/// ตั้งค่าระบบที่เคยต้องแก้ .env (อีเมล SMS Push ERP ข้อมูลลูกค้า) · เฉพาะ superadmin · ทาง cm-api เท่านั้น
///
/// เซิร์ฟเวอร์ตรวจสิทธิ์จาก token (แอดมินปกติ 403 `SUPERADMIN_REQUIRED`) · ค่าใน .env ชนะค่าที่ตั้งจากแอปเสมอ
/// logic ตัวเดียวกับหน้า "ตั้งค่าระบบ" ในเว็บหลังบ้าน (`SystemConfig`)
class AdminSystemConfigService {
  const AdminSystemConfigService();

  static const _base = '/biddee/admin/system-settings';

  /// ขนาดไฟล์ service account สูงสุดที่เซิร์ฟเวอร์รับ
  static const maxServiceAccountBytes = 20 * 1024;

  Future<List<ConfigGroup>> groups() async {
    final data = await AdminApi.map('GET', _base);
    final list = data['groups'] is List ? data['groups'] as List : const [];
    return [for (final g in list) if (g is Map) ConfigGroup(Map<String, dynamic>.from(g))];
  }

  Future<ConfigGroup> group(String group) async => ConfigGroup(await AdminApi.map('GET', '$_base/$group'));

  /// บันทึก (ส่งเฉพาะช่องที่เปลี่ยน ดู [ConfigGroup.diff])
  Future<ConfigSaveResult> save(String group, {Map<String, Object?> values = const {}, List<String> clear = const []}) async =>
      ConfigSaveResult(await AdminApi.map('PUT', '$_base/$group', body: {
        'values': values,
        if (clear.isNotEmpty) 'clear': clear,
      }));

  /// อัปโหลด service account ของ Firebase เป็นข้อความ JSON ทั้งก้อน · ผิดรูป = 422 `INVALID_SERVICE_ACCOUNT`
  Future<ConfigSaveResult> uploadServiceAccount(String json) async =>
      ConfigSaveResult(await AdminApi.map('POST', '$_base/push/service-account', body: {'json': json.trim()}));

  /// ปุ่มทดสอบ (ใช้ค่าที่บันทึกแล้ว) · อีเมลต้องมี [to]
  Future<ConfigTestResult> test(String group, {String? to}) async => ConfigTestResult(
      await AdminApi.map('POST', '$_base/$group/test', body: group == 'mail' ? {'to': to?.trim()} : null));
}
