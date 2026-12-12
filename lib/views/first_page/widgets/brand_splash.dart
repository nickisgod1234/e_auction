import 'package:e_auction/theme/app_theme.dart';
import 'package:flutter/material.dart';

/// หน้าโหลดตอนเปิดแอป (ระหว่างตรวจการเข้าสู่ระบบ ก่อนถึงหน้า login)
///
/// ต่อจากหน้าเปิดของเครื่อง (iOS LaunchScreen / Android launch_background / ไอคอนหน้าเปิดของ Android 12+)
/// ใช้ภาพโลโก้พร้อมชื่อ BidDee ผืน 192x192 ชุดเดียวกับหน้าเปิดของเครื่อง (tool/make_splash.py) วางกลางจอเหมือนกัน
/// โลโก้และชื่อจึงอยู่ที่เดิม ขนาดเดิม ไม่กระโดดตอนเปลี่ยนจากหน้าเปิดของเครื่องมาหน้านี้
/// วงโหลดอยู่ใต้ผืนภาพ ไม่ดันโลโก้ขยับ · พื้นเป็นสีหลักของธีมที่ผู้ใช้เลือก ชื่อสีขาวหรือสีเข้มตามสีตัวอักษรบนสีหลัก
class BrandSplash extends StatelessWidget {
  const BrandSplash({super.key});

  /// ขนาดผืนภาพ (ตรงกับ CANVAS ใน tool/make_splash.py และภาพหน้าเปิดของเครื่อง)
  static const double markSize = 192;

  @override
  Widget build(BuildContext context) {
    final bp = context.bp;
    final lightText = bp.onPrimary.computeLuminance() > 0.5;
    return Scaffold(
      backgroundColor: bp.primary,
      // เต็มจอแล้ววางกลาง (Stack เปล่าจะหดเท่าภาพแล้วไปอยู่มุมซ้ายบน)
      body: SizedBox.expand(
        child: Stack(
          alignment: Alignment.center,
          children: [
            Image.asset(
              lightText ? 'assets/images/splash/splash_mark_light.png' : 'assets/images/splash/splash_mark_dark.png',
              width: markSize,
              height: markSize,
              semanticLabel: AppTheme.appTitle,
            ),
            // วงโหลดใต้ผืนภาพ (ห่างจากกลางจอครึ่งผืน + 24)
            Transform.translate(
              offset: const Offset(0, markSize / 2 + 24 + 14),
              child: SizedBox(
                width: 28,
                height: 28,
                child: CircularProgressIndicator(strokeWidth: 3, color: bp.onPrimary),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
