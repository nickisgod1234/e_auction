import 'package:flutter/material.dart';

import '../utils/user_data_manager.dart';
import 'app_error.dart';

/// ผู้ใช้ที่ login อยู่ ณ ตอนนี้ (อ่านจาก [UserDataManager] ซึ่งยังเป็นตัวบันทึกข้อมูล)
///
/// ใช้แทนการอ่าน SharedPreferences เองในแต่ละหน้า เช่น `prefs.getString('id')`
/// และใช้กันการทำรายการที่ต้อง login ก่อน (ข้อ T8)
class Session {
  const Session({
    required this.userId,
    required this.phone,
    this.name = '',
    this.isAdmin = false,
    this.isSuperAdmin = false,
  });

  /// id ผู้ใช้ (ใช้เป็น bidder_id / customer_id)
  final String userId;
  final String phone;
  final String name;

  /// ใช้ตัดสินแค่ว่าจะแสดงเมนูแอดมินหรือไม่ ห้ามใช้เป็นการตรวจสิทธิ์จริง
  /// เพราะแก้ค่าในเครื่องได้ เซิร์ฟเวอร์ต้องตรวจเอง (ข้อ B2)
  final bool isAdmin;

  /// superadmin (ตั้ง/ถอดสิทธิ์ · เปิดบัญชีที่สมาชิกลบเอง · ปิดบริการ) ใช้ซ่อน/แสดงปุ่มเท่านั้น เหมือน [isAdmin]
  final bool isSuperAdmin;

  /// ผู้ใช้ปัจจุบัน หรือ null ถ้ายังไม่ login
  ///
  /// ต่างจาก `UserDataManager.isLoggedIn` ตรงที่ id หรือเบอร์ที่เป็นค่าว่าง
  /// ถือว่ายังไม่ login (ของเดิมนับว่า login แล้ว เพราะบันทึกค่าว่างไว้)
  static Future<Session?> current() async {
    final data = await UserDataManager.getUserData();
    String text(String key) => (data[key] as String?)?.trim() ?? '';

    final userId = text('id');
    final phone = text('phone_number');
    if (userId.isEmpty || phone.isEmpty || data['token_otp'] == null) {
      return null;
    }
    return Session(
      userId: userId,
      phone: phone,
      name: text('name'),
      isAdmin: data['is_admin'] == true,
      isSuperAdmin: data['is_superadmin'] == true,
    );
  }

  static Future<bool> isLoggedIn() async => await current() != null;

  /// เรียกก่อนทำรายการที่ต้อง login (เสนอราคา จอง ลงขาย)
  /// ถ้ายังไม่ login จะแสดงข้อความ "กรุณาเข้าสู่ระบบก่อน" แล้วคืน null
  static Future<Session?> requireLogin(BuildContext context) async {
    final session = await current();
    if (session == null && context.mounted) {
      showAppError(context, const AppError(AppErrorKind.notLoggedIn));
    }
    return session;
  }
}
