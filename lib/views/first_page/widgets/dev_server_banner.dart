import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'package:e_auction/core/cm_api.dart';

/// แถบเตือนบนสุดทุกหน้า เมื่อ build ชี้ cm-api ตัว dev ([CmApi.isDevServer])
///
/// - ให้ผู้ทดสอบ TestFlight รู้ว่ากำลังใช้ข้อมูลทดสอบ ไม่ใช่ระบบที่ลูกค้าใช้อยู่
/// - วางเหนือเนื้อหา (ดันหน้าลงเท่าความสูงแถบ) ไม่ทับแถบหัวหรือปุ่มใดๆ
/// - build ตัวจริงหรือไม่ใส่ CM_API_BASE = ไม่แสดงอะไรเลย
class DevServerBanner extends StatelessWidget {
  const DevServerBanner({super.key, required this.child});

  final Widget child;

  static const double height = 18;
  static const Color color = Color(0xFFB45309); // ส้มเข้ม
  static const String label = 'ทดสอบ · เซิร์ฟเวอร์ dev';

  @override
  Widget build(BuildContext context) {
    if (!CmApi.isDevServer) return child;
    final media = MediaQuery.of(context);
    return Column(
      children: [
        AnnotatedRegion<SystemUiOverlayStyle>(
          value: SystemUiOverlayStyle.light,
          child: Material(
            key: const ValueKey('dev_server_banner'),
            color: color,
            child: Padding(
              padding: EdgeInsets.only(top: media.padding.top),
              child: const SizedBox(
                height: height,
                width: double.infinity,
                child: Center(
                  child: Text(
                    label,
                    style: TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.bold, height: 1.1),
                  ),
                ),
              ),
            ),
          ),
        ),
        // เนื้อหาเริ่มใต้แถบ จึงไม่ต้องเว้นที่ให้แถบสถานะซ้ำ
        Expanded(
          child: MediaQuery(
            data: media.removePadding(removeTop: true).removeViewPadding(removeTop: true),
            child: child,
          ),
        ),
      ],
    );
  }
}
