import 'package:e_auction/views/first_page/widget_home_cm/bottom_navigation_bar.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// แถบล่างต้องสูงเท่าเดิมไม่ว่าคีย์บอร์ดเปิดหรือปิด
/// (Android ตั้ง padding ล่างเป็น 0 ตอนคีย์บอร์ดขึ้น ถ้าแถบล่างใช้ padding จะสูงขึ้นกระทันหันหลังคีย์บอร์ดปิด
/// ปุ่มขยับใต้นิ้ว แตะครั้งแรกไม่ติด · รายงานไล่ใช้แอป 2 ธ.ค.)
void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  Future<Rect> navRect(WidgetTester tester, {required bool keyboard}) async {
    const safeBottom = 34.0;
    final data = MediaQueryData(
      size: const Size(400, 800),
      viewPadding: const EdgeInsets.only(bottom: safeBottom),
      // คีย์บอร์ดขึ้น: ระบบกิน padding ล่างไปหมด (padding = 0) และมี viewInsets
      padding: EdgeInsets.only(bottom: keyboard ? 0 : safeBottom),
      viewInsets: EdgeInsets.only(bottom: keyboard ? 300 : 0),
    );
    await tester.pumpWidget(MaterialApp(
      home: MediaQuery(
        data: data,
        child: Scaffold(
          body: const SizedBox.expand(),
          bottomNavigationBar: CustomBottomNavigationBar(currentIndex: 0, onItemTapped: (_) {}),
        ),
      ),
    ));
    await tester.pump();
    return tester.getRect(find.text('บริการ'));
  }

  testWidgets('ตำแหน่งปุ่มบนแถบล่างไม่ขยับตอนคีย์บอร์ดปิด', (tester) async {
    final open = await navRect(tester, keyboard: true);
    final closed = await navRect(tester, keyboard: false);
    expect(closed, open, reason: 'ปุ่มต้องอยู่ที่เดิม ไม่งั้นแตะครั้งแรกหลังปิดคีย์บอร์ดพลาด');
    // ปิด timer นับข้อความแชทของแถบล่าง
    await tester.pumpWidget(const SizedBox());
  });
}
