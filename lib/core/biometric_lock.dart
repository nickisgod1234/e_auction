import 'dart:io' show Platform;

import 'package:local_auth/local_auth.dart';
import 'package:local_auth_android/local_auth_android.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:e_auction/core/app_log.dart';

/// ล็อกแอปตอนเปิดด้วย Face ID / ลายนิ้วมือ (ขั้น 2 · กล่อง BIO)
///
/// - เซิร์ฟเวอร์ไม่มี endpoint ไบโอเมตริก จึงเป็นแค่ "ด่านในเครื่อง" ก่อนใช้ token ที่เก็บไว้
/// - ค่าเริ่มต้นปิด ผู้ใช้เปิดเองในหน้าตั้งค่า (หรือตอบรับหลังตั้ง PIN)
/// - สแกนไม่ผ่าน / ยกเลิก / เครื่องไม่มีไบโอเมตริกแล้ว → ต้องเข้าด้วยเบอร์ + PIN
/// - ไม่เก็บข้อมูลไบโอเมตริกใดๆ เก็บแค่ค่าเปิด/ปิด
abstract class BiometricLock {
  /// ตัวที่ทั้งแอปใช้ test เปลี่ยนเป็น [FakeBiometricLock] ได้
  static BiometricLock instance = DeviceBiometricLock();

  /// คีย์ใน SharedPreferences ของค่าเปิด/ปิด
  static const enabledKey = 'cm_biometric_lock_enabled';

  /// เครื่องนี้สแกนได้ไหม (มีฮาร์ดแวร์และลงทะเบียนใบหน้า/นิ้วไว้แล้ว)
  Future<bool> isAvailable();

  /// ชื่อที่แสดงให้ผู้ใช้ เช่น "Face ID" หรือ "ลายนิ้วมือ"
  Future<String> label();

  /// สแกน · true = ผ่าน · false = ไม่ผ่าน/ยกเลิก/ใช้ไม่ได้ (ไม่โยน error)
  Future<bool> authenticate(String reason);

  Future<bool> isEnabled() async {
    try {
      return (await SharedPreferences.getInstance()).getBool(enabledKey) ?? false;
    } catch (_) {
      return false;
    }
  }

  Future<void> setEnabled(bool value) async {
    final prefs = await SharedPreferences.getInstance();
    if (value) {
      await prefs.setBool(enabledKey, true);
    } else {
      await prefs.remove(enabledKey);
    }
  }
}

/// ใช้ local_auth ของเครื่องจริง
class DeviceBiometricLock extends BiometricLock {
  DeviceBiometricLock([LocalAuthentication? auth]) : _auth = auth ?? LocalAuthentication();

  final LocalAuthentication _auth;

  @override
  Future<bool> isAvailable() async {
    try {
      if (!await _auth.isDeviceSupported()) return false;
      if (!await _auth.canCheckBiometrics) return false;
      return (await _auth.getAvailableBiometrics()).isNotEmpty;
    } catch (error) {
      AppLog.w('ตรวจไบโอเมตริกไม่ได้: $error');
      return false;
    }
  }

  @override
  Future<String> label() async {
    try {
      final types = await _auth.getAvailableBiometrics();
      if (types.contains(BiometricType.face)) return Platform.isIOS ? 'Face ID' : 'สแกนใบหน้า';
      if (types.isNotEmpty) return 'ลายนิ้วมือ';
    } catch (_) {}
    return 'Face ID / ลายนิ้วมือ';
  }

  @override
  Future<bool> authenticate(String reason) async {
    try {
      return await _auth.authenticate(
        localizedReason: reason,
        // ไม่ยอมรับรหัสเครื่องแทน: สแกนไม่ได้ให้ใช้ PIN ของบัญชี
        options: const AuthenticationOptions(biometricOnly: true, stickyAuth: true),
        authMessages: const [
          AndroidAuthMessages(
            signInTitle: 'ยืนยันตัวตนเพื่อเข้า BidDee',
            biometricHint: 'แตะเซ็นเซอร์หรือมองที่กล้อง',
            biometricNotRecognized: 'ไม่ตรง ลองอีกครั้ง',
            biometricSuccess: 'ยืนยันแล้ว',
            biometricRequiredTitle: 'ยังไม่ได้ตั้งไบโอเมตริก',
            cancelButton: 'ใช้ PIN แทน',
            goToSettingsButton: 'ไปที่ตั้งค่า',
            goToSettingsDescription: 'ยังไม่ได้ตั้งใบหน้าหรือลายนิ้วมือในเครื่อง ไปตั้งที่การตั้งค่าของเครื่อง',
          ),
        ],
      );
    } catch (error) {
      AppLog.w('สแกนไบโอเมตริกไม่สำเร็จ: $error');
      return false;
    }
  }
}

/// สำหรับ test: กำหนดผลเองได้
class FakeBiometricLock extends BiometricLock {
  FakeBiometricLock({this.available = true, this.result = true, this.name = 'Face ID'});

  bool available;
  bool result;
  String name;

  /// จำนวนครั้งที่ถูกสั่งสแกน
  int prompts = 0;

  @override
  Future<bool> isAvailable() async => available;

  @override
  Future<String> label() async => name;

  @override
  Future<bool> authenticate(String reason) async {
    prompts++;
    return available && result;
  }
}
