import 'dart:async' show unawaited;
import 'dart:io' show Platform;

import 'package:shared_preferences/shared_preferences.dart';

import '../../core/app_error.dart';
import '../../core/biometric_lock.dart';
import '../../core/app_log.dart';
import '../../core/cm_api.dart';
import '../push_notification_service.dart';
import '../../core/token_store.dart';
import '../../utils/user_data_manager.dart';

/// ผลการขอ OTP
class OtpRequest {
  const OtpRequest({
    required this.ref,
    required this.resendIn,
    required this.length,
    this.sent = true,
    this.expiresIn = 300,
  });

  /// เลขอ้างอิงที่แสดงคู่กับช่องกรอกรหัส
  final String ref;

  /// ขอรหัสใหม่ได้อีกกี่วินาที
  final int resendIn;

  /// จำนวนหลักของรหัส
  final int length;

  /// false = ขอซ้ำก่อนครบเวลารอ เซิร์ฟเวอร์ไม่ส่ง SMS ใหม่ ได้ ref เดิม (รหัสเดิมยังใช้ได้)
  final bool sent;

  /// รหัสใช้ได้อีกกี่วินาที
  final int expiresIn;
}

/// ผล login สำเร็จ (ยืนยัน OTP หรือ เบอร์ + PIN)
class LoginResult {
  const LoginResult({required this.isNew, required this.hasPin, this.pinResetUntil});

  /// สมาชิกใหม่
  final bool isNew;

  /// ตั้ง PIN แล้วหรือยัง · false = พาไปหน้าตั้ง PIN
  final bool hasPin;

  /// มาจากลืม PIN: ตั้ง PIN ใหม่ได้โดยไม่ต้องใส่ PIN เดิมถึงเวลานี้ (เฉพาะ otp/verify)
  final DateTime? pinResetUntil;

  /// ยังอยู่ในช่วงตั้ง PIN ใหม่โดยไม่ต้องใส่ PIN เดิม
  bool canResetPinAt(DateTime now) => pinResetUntil != null && now.isBefore(pinResetUntil!);
}

/// ผลตั้ง/เปลี่ยน PIN
class SetPinResult {
  const SetPinResult({required this.mode, required this.revokedTokens});

  /// `first` ตั้งครั้งแรก · `reset` ตั้งใหม่หลังยืนยัน OTP · `change` เปลี่ยนด้วย PIN เดิม
  final String mode;

  /// จำนวนเครื่องอื่นที่ถูกออกจากระบบ (เฉพาะ reset)
  final int revokedTokens;
}

/// เครื่องที่เข้าสู่ระบบอยู่ 1 เครื่อง (token ของ cm-api · `GET /core/auth/tokens`)
class DeviceSession {
  const DeviceSession({
    required this.id,
    required this.deviceName,
    required this.current,
    this.createdAt,
    this.lastUsedAt,
    this.expiresAt,
  });

  factory DeviceSession.fromJson(Map<String, dynamic> json) => DeviceSession(
        id: (json['id'] as num?)?.toInt() ?? 0,
        deviceName: json['device_name']?.toString() ?? '',
        current: json['current'] == true,
        createdAt: _time(json['created_at']),
        lastUsedAt: _time(json['last_used_at']),
        expiresAt: _time(json['expires_at']),
      );

  static DateTime? _time(Object? raw) => raw == null ? null : DateTime.tryParse(raw.toString())?.toLocal();

  final int id;
  final String deviceName;

  /// เครื่องที่กำลังใช้อยู่ (token ที่แนบไปกับคำขอนี้)
  final bool current;
  final DateTime? createdAt;
  final DateTime? lastUsedAt;
  final DateTime? expiresAt;

  /// ชื่อที่แสดง · เครื่องที่ login ก่อนแอปส่งชื่อเครื่อง ('BidDee app' / 'mobile') ไม่รู้ว่าเป็นรุ่นไหน
  String get label {
    if (deviceName.isEmpty || deviceName == 'BidDee app' || deviceName == 'mobile') return 'มือถือ (ไม่ทราบรุ่น)';
    return deviceName;
  }

  /// เวลาใช้ล่าสุดแบบอ่านง่าย · ยังไม่เคยใช้ (เพิ่ง login) ใช้เวลาที่เข้าสู่ระบบแทน
  String lastActiveLabel([DateTime? now]) {
    final at = lastUsedAt ?? createdAt;
    if (at == null) return 'ไม่ทราบเวลา';
    final current = now ?? DateTime.now();
    final diff = current.difference(at);
    if (diff.inMinutes < 1) return 'เมื่อสักครู่';
    if (diff.inMinutes < 60) return '${diff.inMinutes} นาทีที่แล้ว';
    if (diff.inHours < 24) return '${diff.inHours} ชม.ที่แล้ว';
    if (diff.inDays < 7) return '${diff.inDays} วันที่แล้ว';
    return '${at.day} ${_months[at.month - 1]} ${at.year + 543}';
  }

  static const _months = ['ม.ค.', 'ก.พ.', 'มี.ค.', 'เม.ย.', 'พ.ค.', 'มิ.ย.', 'ก.ค.', 'ส.ค.', 'ก.ย.', 'ต.ค.', 'พ.ย.', 'ธ.ค.'];
}

/// login / ข้อมูลตัวเอง / ออกจากระบบ ผ่าน cm-api (ขั้น 2 · แทน HR-API-morket)
///
/// ตัวตนมาจาก token เท่านั้น · token เก็บใน [TokenStore] (Keychain/Keystore)
/// ส่วนข้อมูลผู้ใช้ยังบันทึกผ่าน [UserDataManager] ด้วยคีย์เดิม (`id` = customer_id,
/// `phone_number`, `is_admin` ...) เพื่อให้หน้าอื่นที่ยังไม่ย้ายใช้ต่อได้
class CmAuthService {
  const CmAuthService();

  /// ค่าใน `token_otp` เดิม บอกว่า token จริงอยู่ใน [TokenStore] (ไม่ใช่ token)
  static const String tokenMarker = 'cm-api';

  /// คีย์ใน SharedPreferences ของเบอร์ที่ login ล่าสุด (ไม่ถูกล้างตอนออกจากระบบ · ไม่เก็บ PIN)
  static const String lastPhoneKey = 'cm_last_login_phone';

  /// เบอร์บัญชีทดสอบของผู้รีวิวสโตร์ (ไม่ใช่เบอร์มือถือจริง แต่เซิร์ฟเวอร์รับ)
  static const Set<String> demoPhones = {'0001112345'};

  static final RegExp _mobile = RegExp(r'^0[689]\d{8}$');

  /// เบอร์มือถือไทย 06/08/09 (10 หลัก) หรือเบอร์ทดสอบ · ตรวจก่อนส่งเพื่อไม่ให้เปลืองคำขอ
  static bool isValidPhone(String phone) => _mobile.hasMatch(phone) || demoPhones.contains(phone);

  /// ชื่อเครื่องที่ส่งตอน login · แสดงในหน้า "เครื่องที่เข้าสู่ระบบ" ให้แยกได้ว่าเป็น iPhone หรือ Android
  /// (เดิมส่ง 'BidDee app' ทุกเครื่อง · test บนเครื่องพัฒนายังได้ 'BidDee app')
  static String get deviceName {
    if (Platform.isIOS) return 'BidDee บน iPhone/iPad';
    if (Platform.isAndroid) return 'BidDee บน Android';
    return 'BidDee app';
  }

  /// ขอ OTP · ขอถี่เกินได้ [AppError] ที่มี `retryAfter`
  Future<OtpRequest> requestOtp(String phone) async {
    final data = await CmApi.publicCall('POST', '/core/auth/otp/request',
        body: {'app': CmApi.app, 'phone': phone}) as Map;
    return OtpRequest(
      ref: data['ref']?.toString() ?? '',
      resendIn: (data['resend_in'] as num?)?.toInt() ?? 60,
      length: (data['length'] as num?)?.toInt() ?? 5,
      sent: data['sent'] != false,
      expiresIn: (data['expires_in'] as num?)?.toInt() ?? 300,
    );
  }

  /// ยืนยัน OTP แล้วเก็บ token + ข้อมูลผู้ใช้ลงเครื่อง (หลังยืนยันผ่านเท่านั้น)
  Future<LoginResult> verifyOtp(String phone, String code, {String? ref}) async {
    final data = await CmApi.publicCall('POST', '/core/auth/otp/verify', body: {
      'app': CmApi.app,
      'phone': phone,
      'code': code,
      if (ref != null && ref.isNotEmpty) 'ref': ref,
      'device_name': deviceName,
    }) as Map;
    return _completeLogin(phone, data);
  }

  /// login ด้วยเบอร์ + PIN 6 หลัก (ไม่ส่ง SMS) · PIN ไม่ถูกเก็บในเครื่อง
  /// ผิดได้ `PIN_INVALID` ([AppError.attemptsLeft]) · ถูกล็อกได้ `PIN_LOCKED` ([AppError.waitFor])
  Future<LoginResult> loginWithPin(String phone, String pin) async {
    final data = await CmApi.publicCall('POST', '/core/auth/pin/login', body: {
      'app': CmApi.app,
      'phone': phone,
      'pin': pin,
      'device_name': deviceName,
    }) as Map;
    return _completeLogin(phone, data);
  }

  /// รูปแบบอีเมลคร่าวๆ (ตรวจก่อนส่ง · เซิร์ฟเวอร์ตรวจละเอียดอีกชั้น)
  static final RegExp _email = RegExp(r'^[^\s@]+@[^\s@]+\.[^\s@]{2,}$');

  /// อีเมลรูปแบบถูกไหม (ตัดช่องว่างหน้าหลังแล้ว)
  static bool isValidEmail(String email) => _email.hasMatch(email.trim());

  /// คีย์ใน SharedPreferences ของอีเมลที่ login ล่าสุด และวิธีที่ใช้ (`phone` / `email`)
  static const String lastEmailKey = 'cm_last_login_email';
  static const String lastMethodKey = 'cm_last_login_method';

  /// login ด้วยอีเมลที่ยืนยันแล้ว + PIN (`identifier` = อีเมล) · อีเมลที่ไม่มี/ยังไม่ยืนยันได้ `PIN_INVALID` เหมือน PIN ผิด
  /// ตัวนับผิดและการล็อกใช้ร่วมกับทางเบอร์ (บัญชีเดียวกัน)
  Future<LoginResult> loginWithEmail(String email, String pin) async {
    final normalized = email.trim().toLowerCase();
    final data = await CmApi.publicCall('POST', '/core/auth/pin/login', body: {
      'app': CmApi.app,
      'identifier': normalized,
      'pin': pin,
      'device_name': deviceName,
    }) as Map;
    final result = await _completeLogin(null, data);
    await rememberEmail(normalized);
    return result;
  }

  /// ขอรหัสยืนยันอีเมล 6 หลัก (ต้อง login) · ถี่เกินได้ `EMAIL_CODE_COOLDOWN` / `EMAIL_CODE_DAILY_LIMIT` · ยืนยันแล้วได้ `EMAIL_ALREADY_VERIFIED`
  Future<OtpRequest> requestEmailCode(String email) async {
    final data = await CmApi.call('POST', '/core/auth/email/request',
        body: {'email': email.trim().toLowerCase()}) as Map;
    return _emailCode(data);
  }

  /// ยืนยันรหัสอีเมล แล้วอัปเดตข้อมูลในเครื่อง (`email_verified` = true)
  /// ผิดได้ `EMAIL_CODE_INVALID` ([AppError.attemptsLeft]) · หมดอายุ `EMAIL_CODE_EXPIRED` · ใช้กับบัญชีอื่นแล้ว `EMAIL_TAKEN`
  Future<void> verifyEmail(String email, String code, {String? ref}) async {
    final account = Map<String, dynamic>.from(await CmApi.call('POST', '/core/auth/email/verify', body: {
      'email': email.trim().toLowerCase(),
      'code': code,
      if (ref != null && ref.isNotEmpty) 'ref': ref,
    }) as Map);
    await _saveAccount(account);
  }

  /// ลบอีเมลของบัญชี (DELETE /biddee/me/email) แล้วอัปเดตข้อมูลในเครื่อง · ลืมอีเมลที่ใช้ login ล่าสุดถ้าเป็นอีเมลนี้
  /// ไม่มีทาง login อื่น (ไม่มีเบอร์) ได้ AppError `EMAIL_ONLY_LOGIN` (409)
  Future<void> removeEmail() async {
    final before = (await savedEmail()).email.trim().toLowerCase();
    final account = Map<String, dynamic>.from(await CmApi.call('DELETE', '/biddee/me/email') as Map);
    await _saveAccount({...account, if (!account.containsKey('email')) 'email': null, 'email_verified': account['email_verified'] == true});
    final prefs = await SharedPreferences.getInstance();
    final last = prefs.getString(lastEmailKey)?.trim().toLowerCase() ?? '';
    if (last.isNotEmpty && last == before) {
      await prefs.remove(lastEmailKey);
      if (prefs.getString(lastMethodKey) == 'email') await prefs.setString(lastMethodKey, 'phone');
    }
  }

  /// ลืม PIN ทางอีเมล (ไม่ต้อง login) · เซิร์ฟเวอร์ตอบ `sent` = true ทุกกรณี ไม่บอกว่าอีเมลมีในระบบไหม
  Future<OtpRequest> requestPinResetByEmail(String email) async {
    final data = await CmApi.publicCall('POST', '/core/auth/email/pin-reset/request',
        body: {'app': CmApi.app, 'email': email.trim().toLowerCase()}) as Map;
    return _emailCode(data);
  }

  /// ยืนยันรหัสลืม PIN ทางอีเมล → ได้ token ช่วงสั้นสำหรับตั้ง PIN ใหม่ (ไม่ต้องใส่ PIN เดิม)
  /// แล้วเรียก [setPin] ต่อ (เซิร์ฟเวอร์ออกจากระบบเครื่องอื่นให้)
  Future<LoginResult> verifyPinResetByEmail(String email, String code, {String? ref}) async {
    final normalized = email.trim().toLowerCase();
    final data = await CmApi.publicCall('POST', '/core/auth/email/pin-reset/verify', body: {
      'app': CmApi.app,
      'email': normalized,
      'code': code,
      if (ref != null && ref.isNotEmpty) 'ref': ref,
      'device_name': deviceName,
    }) as Map;
    final result = await _completeLogin(null, data);
    await rememberEmail(normalized);
    return result;
  }

  OtpRequest _emailCode(Map data) => OtpRequest(
        ref: data['ref']?.toString() ?? '',
        resendIn: (data['resend_in'] as num?)?.toInt() ?? 60,
        length: (data['length'] as num?)?.toInt() ?? 6,
        sent: data['sent'] != false,
        expiresIn: (data['expires_in'] as num?)?.toInt() ?? 600,
      );

  /// จำอีเมลล่าสุดและวิธี login ไว้กรอกให้ครั้งหน้า (ไม่เก็บ PIN)
  Future<void> rememberEmail(String email) async {
    if (email.isEmpty) return;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(lastEmailKey, email);
    await prefs.setString(lastMethodKey, 'email');
  }

  /// อีเมลที่ login ล่าสุด ไม่มีคืน null
  Future<String?> lastEmail() async {
    final email = (await SharedPreferences.getInstance()).getString(lastEmailKey);
    return (email == null || email.isEmpty) ? null : email;
  }

  /// login ครั้งล่าสุดใช้อีเมลหรือไม่ (หน้า login เปิดแท็บเดิมให้)
  Future<bool> lastUsedEmail() async =>
      (await SharedPreferences.getInstance()).getString(lastMethodKey) == 'email';

  /// อีเมลของบัญชีในเครื่องและยืนยันแล้วหรือยัง (อ่านจากที่บันทึกตอน login / GET /biddee/me)
  static Future<({String email, bool verified})> savedEmail() async {
    final prefs = await SharedPreferences.getInstance();
    return (email: prefs.getString('email') ?? '', verified: prefs.getBool(emailVerifiedKey) ?? false);
  }

  /// key ใน SharedPreferences: รับข่าวสาร/โปรโมชันหรือไม่ (ค่าจากเซิร์ฟเวอร์ · opt-out ค่าเริ่มต้นรับ ตั้งแต่ 8 ธ.ค. 2026)
  static const marketingOptInKey = 'cm_marketing_opt_in';

  /// key ใน SharedPreferences: รับสรุปประมูลใหม่รายวันหรือไม่ (`notify_daily_new` · ค่าเริ่มต้นรับ)
  static const dailyNewKey = 'cm_notify_daily_new';

  /// key ใน SharedPreferences: อีเมลของบัญชียืนยันแล้วหรือยัง
  static const emailVerifiedKey = 'cm_email_verified';

  /// ตั้ง PIN ครั้งแรก / ตั้งใหม่หลังลืม PIN (ไม่ต้องส่ง [currentPin]) / เปลี่ยน PIN (ต้องส่ง [currentPin])
  /// PIN ง่ายหรือไม่ตรงกันได้ `VALIDATION_ERROR` ([AppError.fieldError] `pin` / `current_pin`)
  Future<SetPinResult> setPin(String pin, String confirmation, {String? currentPin}) async {
    final data = await CmApi.call('POST', '/core/auth/pin/set', body: {
      'pin': pin,
      'pin_confirmation': confirmation,
      if (currentPin != null && currentPin.isNotEmpty) 'current_pin': currentPin,
    });
    final map = data is Map ? data : const {};
    return SetPinResult(
      mode: map['mode']?.toString() ?? '',
      revokedTokens: (map['revoked_tokens'] as num?)?.toInt() ?? 0,
    );
  }

  /// เก็บ token + ข้อมูลผู้ใช้ (หลังเซิร์ฟเวอร์ยืนยันแล้วเท่านั้น) และจำเบอร์ล่าสุด
  /// [phone] = null เมื่อ login ทางอีเมล (ใช้เบอร์ของบัญชีแทน)
  Future<LoginResult> _completeLogin(String? phone, Map data) async {
    final token = data['token']?.toString() ?? '';
    final account = Map<String, dynamic>.from(data['account'] as Map);
    if (token.isEmpty || account['customer_id'] == null) {
      // ทั้งแอปยังใช้ customer_id เป็นตัวตน (เสนอราคา หัวข้อ push) ไม่มีแล้วใช้งานไม่ได้
      AppLog.e('login ได้บัญชีที่ไม่มี customer_id');
      throw const AppError(AppErrorKind.rejected,
          serverMessage: 'เข้าสู่ระบบไม่สำเร็จ บัญชียังไม่พร้อมใช้งาน ลองใหม่อีกครั้ง');
    }
    await TokenStore.instance.write(token);
    await _saveAccount(account);
    if (phone != null) {
      await rememberPhone(phone);
      await (await SharedPreferences.getInstance()).setString(lastMethodKey, 'phone');
    }
    return LoginResult(
      isNew: data['is_new'] == true,
      hasPin: (data['has_pin'] ?? account['has_pin']) != false,
      pinResetUntil: DateTime.tryParse(data['pin_reset_expires_at']?.toString() ?? ''),
    );
  }

  /// จำเบอร์ล่าสุดไว้กรอกให้ในหน้า login ครั้งหน้า
  Future<void> rememberPhone(String phone) async {
    if (phone.isEmpty) return;
    await (await SharedPreferences.getInstance()).setString(lastPhoneKey, phone);
  }

  /// เบอร์ที่ login ล่าสุด (ยังอยู่แม้ออกจากระบบ) ไม่มีคืน null
  Future<String?> lastPhone() async {
    final phone = (await SharedPreferences.getInstance()).getString(lastPhoneKey);
    return (phone == null || phone.isEmpty) ? null : phone;
  }

  /// ถามเซิร์ฟเวอร์ว่า token ยังใช้ได้และบัญชียังอยู่ แล้วอัปเดตข้อมูลในเครื่อง
  /// คืน `has_pin` ของบัญชี (false = ชวนตั้ง PIN · ไม่มีช่องนี้ถือว่ามีแล้ว ไม่ชวนซ้ำ)
  /// 401 = [AppErrorKind.notLoggedIn] · 403 = บัญชีถูกลบ/ระงับ ([AppError.code])
  Future<bool> refreshMe() async {
    final account = Map<String, dynamic>.from(await CmApi.call('GET', '/biddee/me') as Map);
    await _saveAccount(account);
    return account['has_pin'] != false;
  }

  /// ถามเซิร์ฟเวอร์ว่ายังเป็นแอดมินไหม (GET /biddee/me → is_admin) แล้วอัปเดตในเครื่อง (B2)
  /// ใช้ก่อนเปิดหน้าแอดมิน ค่าในเครื่องใช้แค่ซ่อน/แสดงเมนู · เน็ตไม่ได้โยน AppError (ไม่เปิดให้)
  Future<bool> isAdminOnServer() async {
    final account = Map<String, dynamic>.from(await CmApi.call('GET', '/biddee/me') as Map);
    await _saveAccount(account);
    return account['is_admin'] == true;
  }

  /// มี token ของ cm-api อยู่ในเครื่องไหม (อ่านพลาดถือว่าไม่มี · ใช้กับงานที่ไม่ตัดสินว่าจะพาไป login)
  Future<bool> hasToken() async => (await TokenStore.instance.read())?.isNotEmpty ?? false;

  /// ใช้ตอนเปิดแอป: true มี token · false ไม่มีจริง · null อ่านที่เก็บของเครื่องไม่ได้แม้ลองซ้ำ
  /// (null ไม่ควรพาไปขอ OTP ทันที เพราะ token อาจยังอยู่ ให้ลองใหม่หรือเข้าด้วย PIN)
  Future<bool?> tokenState() async {
    try {
      return (await TokenStore.instance.readStrict())?.isNotEmpty ?? false;
    } on TokenReadException catch (error) {
      AppLog.w('อ่าน token ไม่ได้: $error');
      return null;
    }
  }

  /// เพิกถอน token บนเซิร์ฟเวอร์ (ถ้าเน็ตไม่ได้ก็ข้าม) แล้วล้าง token ในเครื่อง
  Future<void> logout() async {
    if (await hasToken()) {
      try {
        await CmApi.call('POST', '/core/auth/logout');
      } catch (error) {
        AppLog.w('logout บนเซิร์ฟเวอร์ไม่สำเร็จ: $error');
      }
    }
    await TokenStore.instance.clear();
    // ล็อก Face ID / ลายนิ้วมือผูกกับ token ที่เพิ่งล้าง · คนที่เข้าครั้งหน้าต้องเลือกเปิดเอง
    try {
      await BiometricLock.instance.setEnabled(false);
    } catch (_) {}
  }

  /// ออกจากระบบ จุดเดียวของทั้งแอป (ใช้ได้ทั้งทางเดิมและ cm-api)
  /// เพิกถอน token บนเซิร์ฟเวอร์ถ้ามี แล้วล้างเฉพาะข้อมูลผู้ใช้ (ไม่ล้างค่าอื่นของแอป เช่น เคยถามสิทธิ์แจ้งเตือนแล้ว)
  Future<void> signOut() async {
    await PushNotificationService.instance.unregisterDevice(); // ก่อนเพิกถอน token
    await logout();
    await UserDataManager.clearUserData();
  }

  /// เครื่องที่เข้าสู่ระบบด้วยบัญชีนี้ทั้งหมด (เครื่องนี้มี `current` = true) เรียงตามใช้ล่าสุด
  Future<List<DeviceSession>> devices() async {
    final rows = await CmApi.call('GET', '/core/auth/tokens') as List;
    return [for (final row in rows) DeviceSession.fromJson(Map<String, dynamic>.from(row as Map))];
  }

  /// ออกจากระบบเครื่องอื่นทีละเครื่อง · ไม่พบ (ถูกยกเลิกไปแล้ว) ได้ AppError 404
  Future<void> revokeDevice(int id) async {
    await CmApi.call('DELETE', '/core/auth/tokens/$id');
  }

  /// ออกจากระบบทุกเครื่องรวมเครื่องนี้ แล้วล้างข้อมูลผู้ใช้ในเครื่องแบบเดียวกับ [signOut]
  ///
  /// ยกเลิก push ของเครื่องนี้ก่อน (ต้องใช้ token) · เซิร์ฟเวอร์ไม่สำเร็จจะ throw และลงทะเบียน push คืน
  /// (ยัง login อยู่เหมือนเดิม) · สำเร็จแล้ว token ถูกเพิกถอนทั้งหมด จึงไม่เรียก logout ซ้ำ
  Future<int> logoutAllDevices() async {
    await PushNotificationService.instance.unregisterDevice();
    final Object? data;
    try {
      data = await CmApi.call('POST', '/core/auth/logout-all');
    } catch (_) {
      unawaited(PushNotificationService.instance.registerDevice());
      rethrow;
    }
    await TokenStore.instance.clear();
    try {
      await BiometricLock.instance.setEnabled(false);
    } catch (_) {}
    await UserDataManager.clearUserData();
    return data is Map ? (data['revoked'] as num?)?.toInt() ?? 0 : 0;
  }

  /// ลบบัญชีของตัวเองบน cm-api แล้วออกจากระบบ
  Future<void> deleteAccount() async {
    await CmApi.call('DELETE', '/biddee/me');
    await signOut();
  }

  /// อัปโหลดรูปโปรไฟล์ (POST /biddee/me/avatar ช่อง `image`) → `avatar_url` ใหม่ (บันทึกในเครื่องด้วย)
  /// เซิร์ฟเวอร์ตัดจัตุรัส ย่อ 512 px ตัด EXIF · ไม่ใช่รูป/เล็ก/ใหญ่เกินได้ AppError code `INVALID_IMAGE` ฯลฯ
  Future<String?> uploadAvatar(String path) async {
    final account = Map<String, dynamic>.from(
        await CmApi.multipart('/biddee/me/avatar', files: [MapEntry('image', path)]) as Map);
    await _saveAccount(account);
    final url = account['avatar_url']?.toString() ?? '';
    return url.isEmpty ? null : url;
  }

  /// ลบรูปโปรไฟล์ (DELETE /biddee/me/avatar) ไม่มีรูปอยู่แล้วก็สำเร็จ
  Future<void> deleteAvatar() async {
    final account = Map<String, dynamic>.from(await CmApi.call('DELETE', '/biddee/me/avatar') as Map);
    await _saveAccount(account);
  }

  /// โปรไฟล์สำหรับฟอร์มที่อยู่ผู้ชนะ (GET /biddee/me) ในรูปคีย์เดิมของ get_customer_data.php
  /// เพื่อให้หน้าเดิมใช้ต่อได้โดยไม่ต้องรื้อฟอร์ม
  Future<Map<String, dynamic>> profileForForm() async {
    final account = Map<String, dynamic>.from(await CmApi.call('GET', '/biddee/me') as Map);
    await _saveAccount(account);
    return legacyProfile(account);
  }

  /// แปลงบัญชี cm-api เป็นคีย์เดิม (ค่าว่างเป็น '' เหมือนของเดิม)
  static Map<String, dynamic> legacyProfile(Map<String, dynamic> account) {
    final address = account['address'] is Map ? Map<String, dynamic>.from(account['address'] as Map) : <String, dynamic>{};
    String v(Object? x) => x?.toString() ?? '';
    final first = v(account['first_name']);
    final last = v(account['last_name']);
    return {
      'id': v(account['customer_id']),
      'phone': v(account['phone']),
      'fullname': [first, last].where((e) => e.isNotEmpty).join(' '),
      'name': first,
      'lastname': last,
      'email': v(account['email']),
      'type': v(account['customer_type']),
      'tax_number': v(account['tax_number']),
      'address': v(address['address_line']),
      'village': v(address['village']),
      'road': v(address['road']),
      // ซอย (cm-api `address.soi` 8 ธ.ค. 2026) = ช่อง `sub` ของรูปแบบเดิม (ฟอร์มผู้ชนะใช้ `sub` เป็นซอยอยู่แล้ว)
      'sub': v(address['soi']),
      'province_id': v(address['province_id']),
      'district_id': v(address['district_id']),
      'sub_district_id': v(address['sub_district_id']),
      'postal_code': v(address['postal_code']),
    };
  }

  /// บันทึกชื่อและที่อยู่ (PUT /biddee/me) จากข้อมูลรูปแบบเดิมของ save_user.php
  /// เซิร์ฟเวอร์อัปเดตแถวลูกค้าเดิมใน ERP ให้ · ช่องผิดได้ AppError code VALIDATION_ERROR
  Future<Map<String, dynamic>> saveLegacyProfile(Map<String, dynamic> info) async {
    String? text(String key) {
      final value = info[key]?.toString().trim() ?? '';
      return value.isEmpty ? null : value;
    }

    int? number(String key) => int.tryParse(info[key]?.toString() ?? '');
    final fullname = text('fullname') ?? '';
    final space = fullname.indexOf(' ');
    final body = <String, Object?>{
      if (fullname.isNotEmpty) 'first_name': space < 0 ? fullname : fullname.substring(0, space),
      if (fullname.isNotEmpty) 'last_name': space < 0 ? null : fullname.substring(space + 1).trim(),
      if (text('email') != null) 'email': text('email'),
      if (text('tax_number') != null) 'tax_number': text('tax_number'),
      if (text('addr') != null) 'address_line': text('addr'),
      'village': text('village'),
      'road': text('road'),
      'soi': text('sub'),
      'province_id': number('province_id'),
      'district_id': number('district_id'),
      'sub_district_id': number('sub_district_id'),
      if (text('postal_code') != null) 'postal_code': text('postal_code'),
    };
    final account = Map<String, dynamic>.from(await CmApi.call('PUT', '/biddee/me', body: body) as Map);
    await _saveAccount(account);
    return {'success': true, 'data': legacyProfile(account)};
  }

  /// key ใน SharedPreferences: โปรไฟล์ครบหรือยัง (cm-api ต้องครบก่อนเสนอราคา/จอง/ลงขาย · 403 PROFILE_INCOMPLETE)
  static const profileCompleteKey = 'cm_profile_complete';

  /// บันทึกชื่อ-นามสกุล (PUT /biddee/me) ให้โปรไฟล์ครบ · ชื่อว่าง/ผิดได้ AppError VALIDATION_ERROR
  Future<void> saveName(String firstName, String lastName) async {
    final last = lastName.trim();
    final account = Map<String, dynamic>.from(await CmApi.call('PUT', '/biddee/me', body: {
      'first_name': firstName.trim(),
      'last_name': last.isEmpty ? null : last,
    }) as Map);
    await _saveAccount(account);
  }

  /// เซิร์ฟเวอร์ตอบ PROFILE_INCOMPLETE: จำไว้ ครั้งหน้าแอปถามชื่อก่อนส่ง
  static Future<void> markProfileIncomplete() async =>
      (await SharedPreferences.getInstance()).setBool(profileCompleteKey, false);

  Future<void> _saveAccount(Map<String, dynamic> account) async {
    final address = account['address'] is Map ? account['address'] as Map : const {};
    if (account.containsKey('marketing_opt_in')) {
      await (await SharedPreferences.getInstance()).setBool(marketingOptInKey, account['marketing_opt_in'] == true);
    }
    if (account['notify_daily_new'] is bool) {
      await (await SharedPreferences.getInstance()).setBool(dailyNewKey, account['notify_daily_new'] as bool);
    }
    if (account.containsKey('email_verified')) {
      await (await SharedPreferences.getInstance()).setBool(emailVerifiedKey, account['email_verified'] == true);
    }
    if (account.containsKey('profile_complete')) {
      await (await SharedPreferences.getInstance()).setBool(profileCompleteKey, account['profile_complete'] == true);
    }
    await UserDataManager.saveUserData({
      'id': account['customer_id']?.toString() ?? '',
      'phone_number': account['phone']?.toString() ?? '',
      'token_otp': tokenMarker,
      'email': account['email']?.toString() ?? '',
      'role': account['role']?.toString() ?? 'customer',
      'is_admin': account['is_admin'] == true,
      'is_superadmin': account['is_superadmin'] == true,
      'name': account['display_name']?.toString() ?? account['first_name']?.toString() ?? '',
      'profile_picture': account['avatar_url']?.toString() ?? '',
      'type': account['customer_type']?.toString() ?? '',
      'address': address['address_line']?.toString() ?? '',
      'status': account['status']?.toString() ?? '',
    });
  }
}
