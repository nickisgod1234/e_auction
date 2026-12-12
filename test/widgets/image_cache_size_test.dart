import 'dart:ui' show Size;

import 'package:e_auction/views/first_page/widgets/image_cache_size.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('F4: ขนาดถอดรหัสรูปไม่เกินจอและไม่เกิน 1440 พิกเซล', (tester) async {
    tester.view.physicalSize = const Size(1440, 3120);
    tester.view.devicePixelRatio = 3.75;
    addTearDown(tester.view.reset);
    expect(imageCacheWidth(), 1440);
    expect(imageCacheWidth(double.infinity), 1440);
    expect(imageCacheWidth(80), 600); // 80 × 3.75 × 2
    expect(imageCacheWidth(1000), 1440);
    expect(imageCacheWidth(100, 400), 400);
  });
}
