import 'admin_api.dart';

/// เบอร์ยกเว้น 1 เบอร์: [key] ใช้ลบทีละเบอร์ (เบอร์เต็มไม่ออกจากเซิร์ฟเวอร์) · [masked] ไว้แสดง
typedef AllowItem = ({String key, String masked});

/// สถานะเปิด/ปิดบริการ (`GET /biddee/admin/service`) · เบอร์ยกเว้นแสดงแบบปิดบัง
class ServiceState {
  ServiceState(Map<String, dynamic> json)
      : open = json.flag('open'),
        // เซิร์ฟเวอร์รุ่นก่อนมี can_close ใครก็ปิดได้ จึงถือว่า true เมื่อไม่มีช่องนี้
        canClose = json['can_close'] is bool ? json['can_close'] as bool : true,
        allowMasked = (json['allow_masked'] is List ? json['allow_masked'] as List : const []).map((e) => '$e').toList(),
        allowCount = json.integer('allow_count'),
        supportsItemEdit = json['allow_items'] is List,
        allowItems = [
          for (final e in (json['allow_items'] is List ? json['allow_items'] as List : const []))
            if (e is Map) (key: '${e['key'] ?? ''}', masked: '${e['masked'] ?? ''}'),
        ];

  final bool open;

  /// ผู้เรียกปิดบริการได้ไหม (เฉพาะ superadmin) · false = ซ่อนปุ่มปิดบริการ
  /// (เปิดคืนและแก้เบอร์ยกเว้นระหว่างปิดอยู่ แอดมินปกติทำได้)
  final bool canClose;
  final List<String> allowMasked;
  final int allowCount;

  /// เบอร์ยกเว้นพร้อม key (cm-api 5 ธ.ค. 2026 ขึ้นไป)
  final List<AllowItem> allowItems;

  /// เซิร์ฟเวอร์รองรับเพิ่ม/ลบทีละเบอร์ (มี `allow_items`) · ตัวเก่าที่ไม่มี ต้องแก้แบบแทนทั้งหมด
  /// (ตัวเก่าไม่รู้จัก allow_add/allow_remove และจะเพิกเฉยเงียบ จึงห้ามส่งไป)
  final bool supportsItemEdit;
}

/// สถานะการส่ง SMS (`GET /biddee/admin/sms`)
class SmsState {
  SmsState(Map<String, dynamic> json)
      : paused = json.flag('paused'),
        reason = json.str('reason'),
        pausedAt = json.time('paused_at'),
        pausedBy = json.str('paused_by'),
        summary = json.child('summary');

  final bool paused;
  final String reason;
  final DateTime? pausedAt;
  final String pausedBy;
  final Map<String, dynamic> summary;

  bool get realSending => summary.flag('real_sending');
  String get driver => summary.str('driver');
  int get otpToday => summary.integer('otp_requested_today');
  int get smsToday => summary.integer('sms_sent_today');
}

/// เวอร์ชันแอปของ 1 ระบบ (ios / android)
class PlatformVersion {
  PlatformVersion(Map<String, dynamic> json)
      : min = json.str('min'),
        latest = json.str('latest'),
        storeUrl = json.str('store_url'),
        effectiveStoreUrl = json.str('effective_store_url');

  final String min;
  final String latest;
  final String storeUrl;
  final String effectiveStoreUrl;
}

/// เวอร์ชันแอปที่บังคับ/แนะนำให้อัปเดต (`GET /biddee/admin/app-version`)
class AppVersionState {
  AppVersionState(Map<String, dynamic> json)
      : message = json.str('message'),
        ios = PlatformVersion(json.child('ios')),
        android = PlatformVersion(json.child('android'));

  final String message;
  final PlatformVersion ios;
  final PlatformVersion android;
}

/// ตั้งค่าระบบจากเมนูแอดมินในแอป (gaps ข้อ 8): เปิด/ปิดบริการ · หยุดส่ง SMS · เวอร์ชันแอป
/// ใช้ได้แม้ปิดบริการอยู่ (เซิร์ฟเวอร์ไม่กันกลุ่มนี้) · logic ตัวเดียวกับเว็บหลังบ้าน
class AdminSystemService {
  const AdminSystemService();

  static const _base = '/biddee/admin';

  /// รูปแบบเวอร์ชัน x.y.z
  static final RegExp versionPattern = RegExp(r'^\d+\.\d+\.\d+$');

  Future<ServiceState> service() async => ServiceState(await AdminApi.map('GET', '$_base/service'));

  /// [allow] = null คงรายการเบอร์ยกเว้นเดิม · ส่ง = แทนทั้งหมด (เบอร์เต็ม)
  /// แก้ทีละเบอร์ (ใช้เมื่อไม่ส่ง [allow] และ [ServiceState.supportsItemEdit]): [add] เบอร์เต็มที่เพิ่ม · [remove] key ของ [AllowItem] ที่ลบ
  Future<ServiceState> setService({required bool open, List<String>? allow, List<String>? add, List<String>? remove}) async =>
      ServiceState(await AdminApi.map('PUT', '$_base/service', body: {
        'open': open,
        if (allow != null) 'allow': allow,
        if (allow == null && add != null && add.isNotEmpty) 'allow_add': add,
        if (allow == null && remove != null && remove.isNotEmpty) 'allow_remove': remove,
      }));

  Future<SmsState> sms() async => SmsState(await AdminApi.map('GET', '$_base/sms'));

  /// หยุด/เปิดส่ง SMS (OTP) · [reason] แสดงในหลังบ้าน
  Future<SmsState> setSms({required bool paused, String? reason}) async => SmsState(await AdminApi.map('PUT', '$_base/sms',
      body: {'paused': paused, 'reason': (reason == null || reason.trim().isEmpty) ? null : reason.trim()}));

  Future<AppVersionState> appVersion() async => AppVersionState(await AdminApi.map('GET', '$_base/app-version'));

  /// บันทึกทั้งชุด · min สูงกว่า latest ได้ `VERSION_MIN_ABOVE_LATEST`
  ///
  /// เซิร์ฟเวอร์บันทึกทั้งชุด ช่องที่ไม่ส่ง = ว่าง จึงต้องส่งลิงก์สโตร์เดิม ([iosStoreUrl] / [androidStoreUrl] จากค่าที่โหลดมา)
  /// กลับไปด้วย ไม่งั้นลิงก์สโตร์ที่ตั้งในเว็บหลังบ้านกลายเป็น null ทั้งที่ไม่ได้แก้
  Future<AppVersionState> setAppVersion({
    required String iosMin,
    required String iosLatest,
    required String androidMin,
    required String androidLatest,
    String? message,
    String? iosStoreUrl,
    String? androidStoreUrl,
  }) async {
    String? v(String? s) => (s == null || s.trim().isEmpty) ? null : s.trim();
    return AppVersionState(await AdminApi.map('PUT', '$_base/app-version', body: {
      'ios': {'min': v(iosMin), 'latest': v(iosLatest), 'store_url': v(iosStoreUrl)},
      'android': {'min': v(androidMin), 'latest': v(androidLatest), 'store_url': v(androidStoreUrl)},
      'message': (message == null || message.trim().isEmpty) ? null : message.trim(),
    }));
  }
}
