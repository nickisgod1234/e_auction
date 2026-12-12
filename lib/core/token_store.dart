import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// ที่เก็บ token ของ cm-api
///
/// เก็บใน Keychain (iOS) / Keystore (Android) ผ่าน flutter_secure_storage
/// ไม่เก็บใน SharedPreferences เพราะไฟล์นั้นอ่านได้ถ้าเครื่องถูกเจาะหรือสำรองข้อมูลออกไป
abstract class TokenStore {
  /// ตัวที่ทั้งแอปใช้ test เปลี่ยนเป็น [MemoryTokenStore] ได้
  static TokenStore instance = SecureTokenStore();

  /// อ่าน token แบบแยกผล: คืน token หรือ null = ไม่มี token จริง (ยังไม่ login / ติดตั้งใหม่)
  /// ถ้าอ่านพลาดแม้ลองซ้ำแล้ว โยน [TokenReadException]
  /// ใช้ตอนตัดสินว่าจะพาไปหน้า login หรือไม่ เพื่อไม่ให้อ่านพลาดชั่วคราวแล้วต้องขอ OTP ใหม่ (เปลือง SMS)
  Future<String?> readStrict();

  /// อ่าน token สำหรับแนบไปกับคำขอ · อ่านพลาดคืน null (คำขอจะได้ 401 แทนแอปล่ม)
  Future<String?> read() async {
    try {
      return await readStrict();
    } on TokenReadException {
      return null;
    }
  }

  Future<void> write(String token);
  Future<void> clear();
}

/// อ่าน token ไม่ได้ทั้งที่ลองซ้ำแล้ว (เช่น Keystore ยังไม่พร้อมตอนเปิดเครื่อง) · ไม่ได้แปลว่าไม่มี token
class TokenReadException implements Exception {
  const TokenReadException(this.cause);

  final Object cause;

  @override
  String toString() => 'TokenReadException: $cause';
}

/// เก็บจริงในที่เก็บที่ปลอดภัยของเครื่อง
class SecureTokenStore extends TokenStore {
  SecureTokenStore([FlutterSecureStorage? storage, this.retryDelays = const [Duration(milliseconds: 150), Duration(milliseconds: 400)]])
      : _storage = storage ?? const FlutterSecureStorage();

  /// เวลารอก่อนลองอ่านซ้ำแต่ละรอบ (จำนวนรอบที่ลองทั้งหมด = ความยาว + 1)
  final List<Duration> retryDelays;

  static const _key = 'cm_api_token';

  /// ธงใน SharedPreferences ว่า token ใน Keychain เป็นของการติดตั้งครั้งนี้
  /// iOS ไม่ลบ Keychain ตอนถอนแอป ถ้าไม่เช็ค ลงแอปใหม่แล้วจะ login ค้างด้วย token เก่า
  /// ส่วน SharedPreferences ถูกลบไปพร้อมแอป จึงใช้แยกได้ว่าเป็นการติดตั้งใหม่
  static const installFlagKey = 'cm_api_token_installed';
  final FlutterSecureStorage _storage;

  @override
  Future<String?> readStrict() async {
    final prefs = await _retry(SharedPreferences.getInstance);
    if (prefs.getBool(installFlagKey) != true) {
      // ติดตั้งใหม่: token ที่ค้างใน Keychain เป็นของการติดตั้งก่อน ล้างทิ้ง
      try {
        await _storage.delete(key: _key);
      } catch (_) {}
      return null;
    }
    return _retry(() => _storage.read(key: _key));
  }

  /// ลองซ้ำตาม [retryDelays] · พลาดทุกรอบโยน [TokenReadException]
  Future<T> _retry<T>(Future<T> Function() action) async {
    for (var attempt = 0;; attempt++) {
      try {
        return await action();
      } catch (error) {
        if (attempt >= retryDelays.length) throw TokenReadException(error);
        await Future<void>.delayed(retryDelays[attempt]);
      }
    }
  }

  @override
  Future<void> write(String token) async {
    await _storage.write(key: _key, value: token);
    // ต้องรอให้ธงบันทึกจริง ไม่งั้นปิดแอปเร็วๆ แล้วเปิดใหม่จะถูกนับเป็นติดตั้งใหม่และ token ถูกล้าง
    await (await SharedPreferences.getInstance()).setBool(installFlagKey, true);
  }

  @override
  Future<void> clear() async {
    try {
      await _storage.delete(key: _key);
    } catch (_) {}
  }
}

/// เก็บในหน่วยความจำ สำหรับ test
class MemoryTokenStore extends TokenStore {
  MemoryTokenStore([this.token]);

  String? token;

  /// จำนวนครั้งถัดไปที่ให้อ่านพลาด (จำลองที่เก็บของเครื่องยังไม่พร้อม)
  int failNextReads = 0;

  @override
  Future<String?> readStrict() async {
    if (failNextReads > 0) {
      failNextReads--;
      throw const TokenReadException('จำลองอ่านพลาด');
    }
    return token;
  }

  @override
  Future<void> write(String token) async => this.token = token;

  @override
  Future<void> clear() async => token = null;
}
