// รูปสินค้าโหลดไม่ได้ในหน้ารายละเอียด (กว้างไม่จำกัด) ต้องแสดงไอคอนแทนได้ ไม่พัง
import 'package:e_auction/views/first_page/widgets/auction_image_widget.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('รูปว่างและกว้างไม่จำกัด: ไอคอนแทนรูปมีขนาดจำกัด ไม่พัง', (tester) async {
    await tester.pumpWidget(const MaterialApp(
      home: Scaffold(
        body: SizedBox(
          height: 300,
          child: AuctionImageWidget(imagePath: '', width: double.infinity, height: 300),
        ),
      ),
    ));
    expect(tester.takeException(), isNull);
    // ไม่มีรูป: กรอบตามธีม ไอคอน + ข้อความไทย (แทนรูป noimage.jpg ที่เป็นภาษาอังกฤษ)
    final icon = tester.widget<Icon>(find.byIcon(Icons.image_outlined));
    expect(icon.size, 56);
    expect(find.text('ไม่มีรูปสินค้า'), findsOneWidget);
  });

  testWidgets('ส่งรูป noimage.jpg มา: วาดกรอบแทน ไม่ใช้รูปภาษาอังกฤษ', (tester) async {
    await tester.pumpWidget(const MaterialApp(
      home: Scaffold(
        body: AuctionImageWidget(imagePath: 'assets/images/noimage.jpg', width: 200, height: 200),
      ),
    ));
    expect(find.byType(Image), findsNothing);
    expect(find.text('ไม่มีรูปสินค้า'), findsOneWidget);
  });

  testWidgets('รูปเล็กในรายการ (สูงไม่ถึง 100): แสดงแค่ไอคอน ไม่มีข้อความ', (tester) async {
    await tester.pumpWidget(const MaterialApp(
      home: Scaffold(
        body: AuctionImageWidget(imagePath: 'assets/images/noimage.jpg', width: 60, height: 60),
      ),
    ));
    expect(find.text('ไม่มีรูปสินค้า'), findsNothing);
    expect(find.byIcon(Icons.image_outlined), findsOneWidget);
  });
}
