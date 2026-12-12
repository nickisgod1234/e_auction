import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// แชร์ประมูล: คัดลอกข้อความ (ชื่อ ราคา ทางเข้าแอป) ลงคลิปบอร์ด แล้วบอกผู้ใช้
/// แอปยังไม่มีแพ็กเกจเปิดหน้าแชร์ของระบบ (share_plus) และกติกาห้ามเพิ่มแพ็กเกจ จึงให้ผู้ใช้วางในแชทเอง
/// ใช้ร่วมกันทั้งหน้าประมูลราคา (AS01/AS02) และประมูลแบบลดจำนวน (AS03)
class AuctionShare {
  AuctionShare._();

  static const appHint = 'ดูและร่วมประมูลได้ในแอป BidDee (ค้นหา "BidDee" ใน App Store หรือ Google Play)';
  static const copiedMessage = 'คัดลอกข้อความแชร์แล้ว นำไปวางในแชทได้เลย';

  /// ประกอบข้อความแชร์ · [lines] = บรรทัดรายละเอียดของประมูล ต่อท้ายด้วยทางเข้าแอป
  static String text(List<String> lines) => [...lines, appHint].join('\n');

  static Future<void> copy(BuildContext context, List<String> lines) async {
    final messenger = ScaffoldMessenger.of(context);
    await Clipboard.setData(ClipboardData(text: text(lines)));
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(const SnackBar(content: Text(copiedMessage)));
  }
}
