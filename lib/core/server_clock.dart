import 'dart:io' show HttpDate;

import 'app_log.dart';

/// เวลาของเซิร์ฟเวอร์ (ข้อ ⚠2 ขั้น 3)
///
/// แอปเดิมใช้นาฬิกาในเครื่องแยกว่าประมูล "กำลังประมูล" หรือ "กำลังจะมาถึง" และหมดเวลาหรือยัง
/// ถ้าเครื่องตั้งเวลาผิด ผู้ใช้จะเห็นประมูลผิดแท็บ · ตัวนี้จำส่วนต่างจาก header `Date`
/// ที่เซิร์ฟเวอร์ส่งมากับทุกคำตอบ ([ApiClient] เรียก [sync] ให้) แล้วใช้ [now] แทน `DateTime.now()`
class ServerClock {
  ServerClock._();

  /// เวลาเซิร์ฟเวอร์ − เวลาเครื่อง
  static Duration offset = Duration.zero;

  /// ส่วนต่างที่น้อยกว่านี้ไม่นับ (header `Date` ละเอียดแค่วินาที และมีเวลาเดินทางของคำขอ)
  static const tolerance = Duration(seconds: 5);

  static DateTime now() => DateTime.now().add(offset);

  /// อ่าน header `Date` (RFC 1123) · อ่านไม่ได้ก็ไม่เปลี่ยนค่าเดิม
  static void sync(String? dateHeader, {DateTime? deviceNow}) {
    if (dateHeader == null || dateHeader.isEmpty) return;
    try {
      final server = HttpDate.parse(dateHeader);
      final diff = server.difference((deviceNow ?? DateTime.now()).toUtc());
      final next = diff.abs() < tolerance ? Duration.zero : diff;
      if ((next - offset).abs() >= tolerance) {
        AppLog.i('นาฬิกาเครื่องต่างจากเซิร์ฟเวอร์ ${next.inSeconds} วินาที');
      }
      offset = next;
    } catch (_) {
      // header ผิดรูปแบบ ใช้ค่าเดิม
    }
  }
}
