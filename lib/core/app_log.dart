import 'package:flutter/foundation.dart';

/// ตัวเขียน log กลางของแอป ใช้แทน `print` (ข้อ S7)
///
/// - พิมพ์เฉพาะตอน debug ใน release ไม่พิมพ์อะไรเลย
/// - ปิดบังเบอร์โทรให้เหลือ 4 ตัวท้ายก่อนพิมพ์ทุกครั้ง
/// - [e] ส่ง error ไปที่ [errorReporter] (main.dart ผูกไว้กับ Crashlytics)
///   จึงยังเห็น error ใน release แม้ไม่ได้พิมพ์ log
class AppLog {
  AppLog._();

  /// เปิด/ปิดการพิมพ์ log (ค่าเริ่มต้นคือเปิดเฉพาะ debug) test ใช้เปลี่ยนค่าได้
  static bool printEnabled = kDebugMode;

  /// ที่ส่งข้อความไปพิมพ์ test เปลี่ยนเพื่อดักข้อความได้
  static void Function(String message) printer = _defaultPrinter;

  /// ที่ส่ง error ไปรายงาน (เช่น Crashlytics) ถ้ายังไม่ผูกจะไม่ส่งไปไหน
  static void Function(Object error, StackTrace? stack, String reason)?
      errorReporter;

  static void _defaultPrinter(String message) => debugPrint(message);

  /// รายละเอียดสำหรับไล่โค้ด
  static void d(String message) => _print('D', message);

  /// เหตุการณ์ทั่วไป เช่น โหลดข้อมูลเสร็จ
  static void i(String message) => _print('I', message);

  /// สิ่งผิดปกติที่แอปยังทำงานต่อได้
  static void w(String message) => _print('W', message);

  /// error ที่ควรมีคนรู้ พิมพ์ตอน debug และส่งไปรายงานทุก build
  static void e(String message, [Object? error, StackTrace? stack]) {
    final detail = error == null ? message : '$message: $error';
    _print('E', detail);
    final reporter = errorReporter;
    if (reporter != null) {
      try {
        reporter(error ?? message, stack, mask(message));
      } catch (_) {
        // ระบบรายงานพังต้องไม่ทำให้แอปพังตาม
      }
    }
  }

  static void _print(String level, String message) {
    if (!printEnabled) return;
    printer('[$level] ${mask(message)}');
  }

  // เบอร์ไทย: 0 นำหน้า 9–10 หลัก, +66/66 นำหน้า, หรือ 9 หลักที่ ERP ส่งมาโดยตัด 0 ออก
  static final RegExp _phone =
      RegExp(r'(?<!\d)(?:\+?66\d{8,9}|0\d{8,9}|[689]\d{8})(?!\d)');

  /// ปิดบังเบอร์โทรในข้อความ เหลือ 4 ตัวท้าย เช่น 0812345678 → ******5678
  static String mask(String text) => text.replaceAllMapped(_phone, (m) {
        final digits = m[0]!;
        return '${'*' * (digits.length - 4)}${digits.substring(digits.length - 4)}';
      });
}
