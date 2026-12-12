import 'admin_api.dart';

/// สมาชิก 1 คนในหน้าจัดการสมาชิกของแอดมิน (`GET /biddee/admin/accounts`)
///
/// เบอร์/อีเมลเป็นแบบปิดบัง · ดูเต็มกด [AdminAccountService.revealPhone] ทีละคน (ลง audit) ห้ามเก็บไว้ในเครื่อง
class AdminAccount {
  AdminAccount(this.json);

  final Map<String, dynamic> json;

  /// id ของบัญชี ใช้กับ endpoint แอดมินทั้งหมด (ไม่ใช่ customer_id)
  int get id => json.integer('id');
  int get customerId => json.integer('customer_id');
  String get displayName => json.str('display_name');
  String get phoneMasked => json.str('phone_masked');
  String get emailMasked => json.str('email_masked');
  bool get emailVerified => json.flag('email_verified');
  /// `customer` | `admin` | `superadmin`
  String get role => json.str('role');

  /// แอดมิน (รวม superadmin · superadmin ทำทุกอย่างของแอดมินได้)
  bool get isAdmin => role == 'admin' || role == 'superadmin';
  bool get isSuperAdmin => role == 'superadmin';
  String get status => json.str('status');
  bool get isActive => status == 'active';

  /// สมาชิกลบบัญชีเอง · เปิดคืนได้เฉพาะ superadmin
  bool get isDeleted => status == 'deleted';
  bool get pinSet => json.child('pin').flag('set');
  bool get pinLocked => json.child('pin').flag('locked');
  DateTime? get pinLockedUntil => json.child('pin').time('locked_until');
  int get pinFailed => json.child('pin').integer('failed_count');
  bool get marketingOptIn => json.flag('marketing_opt_in');

  /// บัญชีของแอดมินที่ใช้อยู่เอง: ซ่อนปุ่มระงับ/ถอนสิทธิ์
  bool get isSelf => json.flag('is_self');
  DateTime? get lastLoginAt => json.time('last_login_at');
  DateTime? get createdAt => json.time('created_at');

  // ช่องเพิ่มของหน้ารายละเอียด (GET /biddee/admin/accounts/{id})
  String get fullName => [json.str('first_name'), json.str('last_name')].where((e) => e.isNotEmpty).join(' ');
  String get companyName => json.str('company_name');
  String get taxNumber => json.str('tax_number');
  String get address => json.str('address');
  bool get profileComplete => json.flag('profile_complete');
  Map<String, dynamic> get stats => json.child('stats');

  /// ชื่อที่แสดง: ชื่อในโปรไฟล์ หรือ "สมาชิก #เลข"
  String get label => displayName.isNotEmpty ? displayName : 'สมาชิก #$customerId';

  static const statusLabels = {'active': 'ใช้งาน', 'suspended': 'ระงับ', 'deleted': 'ลบแล้ว'};
  String get statusLabel => statusLabels[status] ?? status;

  static const roleLabels = {'customer': 'สมาชิก', 'admin': 'แอดมิน', 'superadmin': 'superadmin'};
  String get roleLabel => roleLabels[role] ?? 'สมาชิก';
}

/// จัดการสมาชิกจากเมนูแอดมินในแอป (gaps ข้อ 8) · เรียก logic ตัวเดียวกับเว็บหลังบ้าน
class AdminAccountService {
  const AdminAccountService();

  static const _base = '/biddee/admin/accounts';

  /// [q] = ชื่อบางส่วน · เลขสมาชิก · เบอร์บางส่วน (3 ตัวขึ้นไป) · อีเมลบางส่วน
  Future<List<AdminAccount>> list({String? q, String? status, String? role, bool pinLocked = false, int page = 1}) async =>
      (await AdminApi.list(_base, {
        'q': q?.trim(),
        'status': status,
        'role': role,
        if (pinLocked) 'pin_locked': 1,
        'page': page,
        'per_page': 30,
      }))
          .map(AdminAccount.new)
          .toList();

  Future<AdminAccount> detail(int id) async => AdminAccount(await AdminApi.map('GET', '$_base/$id'));

  /// ระงับ (`suspended` · ตัดทุก token) / คืนสิทธิ์ (`active`) · ระงับตัวเองได้ `CANNOT_SUSPEND_SELF`
  /// เปิดบัญชีที่สมาชิกลบเอง (deleted → active) และระงับ superadmin ทำได้เฉพาะ superadmin (403 `SUPERADMIN_REQUIRED`)
  Future<AdminAccount> setStatus(int id, String status) async =>
      AdminAccount(await AdminApi.map('POST', '$_base/$id/status', body: {'status': status}));

  /// ล้างตัวนับ PIN ผิด/ปลดล็อก
  Future<AdminAccount> unlockPin(int id) async => AdminAccount(await AdminApi.map('POST', '$_base/$id/unlock-pin'));

  /// ตั้ง/ถอดสิทธิ์ (`customer` / `admin` / `superadmin`) เฉพาะ superadmin (403 `SUPERADMIN_REQUIRED`)
  /// ตัวเองได้ `CANNOT_CHANGE_OWN_ROLE` · บัญชีไม่ active ได้ `ACCOUNT_NOT_ACTIVE`
  Future<AdminAccount> setRole(int id, String role) async =>
      AdminAccount(await AdminApi.map('PUT', '$_base/$id/role', body: {'role': role}));

  /// เบอร์เต็ม (เซิร์ฟเวอร์ลง audit `account.phone_viewed`) · แสดงแล้วไม่เก็บ
  Future<String> revealPhone(int id) async => (await AdminApi.map('POST', '$_base/$id/reveal-phone')).str('phone');

  /// อีเมลเต็ม (audit `account.email_viewed`) · ไม่มีอีเมลได้ `NO_EMAIL`
  Future<String> revealEmail(int id) async => (await AdminApi.map('POST', '$_base/$id/reveal-email')).str('email');

  /// ล้างอีเมลของสมาชิก (audit `account.email_cleared`)
  Future<AdminAccount> clearEmail(int id) async => AdminAccount(await AdminApi.map('POST', '$_base/$id/clear-email'));
}
