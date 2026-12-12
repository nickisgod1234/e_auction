import 'package:e_auction/theme/app_theme.dart';
import 'package:e_auction/views/first_page/widgets/brand_splash.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// หน้าโหลดใน Flutter ต้องวางผืนโลโก้ + ชื่อ (192x192) กลางจอ ขนาดเดียวกับหน้าเปิดของเครื่อง
/// (iOS LaunchScreen / Android launch_background / ไอคอน Android 12+ ใช้ภาพผืนเดียวกันจาก tool/make_splash.py วางกลางจอ)
/// ถ้าตำแหน่งหรือขนาดต่างกัน โลโก้จะกระโดดตอนเปลี่ยนจากหน้าเปิดของเครื่องมาหน้านี้
void main() {
  for (final size in const [Size(440, 956), Size(384, 832)]) {
    testWidgets('ผืนโลโก้อยู่กลางจอ ขนาด 192 · จอ ${size.width.toInt()}x${size.height.toInt()}', (tester) async {
      tester.view.physicalSize = size * 3;
      tester.view.devicePixelRatio = 3;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(MaterialApp(theme: AppTheme.build(AppThemeId.current), home: const BrandSplash()));
      final mark = find.byType(Image);
      expect(mark, findsOneWidget);
      final rect = tester.getRect(mark);
      expect(rect.size, const Size(BrandSplash.markSize, BrandSplash.markSize));
      expect(rect.center, Offset(size.width / 2, size.height / 2));
      // วงโหลดอยู่ใต้ผืนภาพ ไม่ทับโลโก้หรือชื่อ
      expect(tester.getRect(find.byType(CircularProgressIndicator)).top, greaterThan(rect.bottom));
    });
  }

  testWidgets('ชื่อสีขาวบนสีหลักเข้ม · สีเข้มบนสีหลักอ่อน (ธีม noir) อ่านออกทุกธีม', (tester) async {
    for (final id in AppThemeId.values) {
      await tester.pumpWidget(MaterialApp(theme: AppTheme.build(id), home: const BrandSplash()));
      await tester.pump(const Duration(seconds: 1)); // รอธีมเปลี่ยนเสร็จ (MaterialApp ค่อยๆ เปลี่ยนสี)
      final image = tester.widget<Image>(find.byType(Image)).image as AssetImage;
      final p = BidPalette.of(id);
      final scaffold = tester.widget<Scaffold>(find.byType(Scaffold));
      expect(scaffold.backgroundColor, p.primary, reason: id.name);
      final light = p.onPrimary.computeLuminance() > 0.5;
      expect(image.assetName, light ? contains('splash_mark_light') : contains('splash_mark_dark'), reason: id.name);
    }
    expect(BidPalette.of(AppThemeId.noir).onPrimary.computeLuminance() < 0.5, isTrue,
        reason: 'ธีม noir สีหลักทอง ต้องใช้ชื่อสีเข้ม');
  });
}
