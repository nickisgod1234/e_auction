// หน้า "รายละเอียดการประมูล" (DetailCompleted) หลังกดการ์ดชนะ
// AS03 (ผลรูปใหม่ cm-api 5 ธ.ค. 2026): แสดงจำนวน/ยอดรวมที่ฉันจองได้แทนชื่อผู้จองรายแรก · AS01 คงแถวเดิม
import 'package:e_auction/views/first_page/detail_page/detail_completed.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  Future<void> open(WidgetTester tester, Map<String, dynamic> data) async {
    await tester.pumpWidget(MaterialApp(home: DetailCompleted(auctionData: data)));
    await tester.pump();
  }

  testWidgets('AS03: จำนวนที่ฉันจอง ยอดรวม ราคาต่อชิ้น ยอดจองทั้งรอบ ไม่มีแถวผู้ชนะ', (tester) async {
    await open(tester, {
      'title': 'ปูนซีเมนต์',
      'image': '',
      'quotation_type_code': 'AS03',
      'finalPrice': 150,
      'unit_price': 50,
      'my_quantity': 3,
      'my_total_amount': 150,
      'total_reserved_quantity': 10,
      'reserver_count': 4,
      'winner_firstname': 'คุณ',
    });
    expect(find.text('จำนวนที่คุณจองได้'), findsOneWidget);
    expect(find.text('3 ชิ้น'), findsOneWidget);
    expect(find.text('ยอดรวมของคุณ'), findsOneWidget);
    expect(find.text('ราคาต่อชิ้น'), findsOneWidget);
    expect(find.text('10 ชิ้น จาก 4 คน'), findsOneWidget);
    expect(find.text('ผู้ชนะการประมูล'), findsNothing);
  });

  testWidgets('AS03 ทางเดิม (ไม่มีช่องใหม่ มีจำนวนจากแท็บชนะ) ไม่พัง แสดงจำนวนของฉัน', (tester) async {
    await open(tester, {'title': 'x', 'image': '', 'quotation_type_code': 'AS03', 'finalPrice': 80, 'reservedQuantity': '2'});
    expect(find.text('2 ชิ้น'), findsOneWidget);
    expect(find.text('ราคาต่อชิ้น'), findsNothing);
    expect(find.text('จองทั้งรอบ'), findsNothing);
  });

  testWidgets('AS01: แถวเดิม (ผู้ชนะ เบอร์ ราคาสุดท้าย)', (tester) async {
    await open(tester, {'title': 'x', 'image': '', 'quotation_type_code': 'AS01', 'finalPrice': 1300, 'winner_firstname': 'คุณ'});
    expect(find.text('ผู้ชนะการประมูล'), findsOneWidget);
    expect(find.text('ราคาสุดท้าย'), findsOneWidget);
    expect(find.text('จำนวนที่คุณจองได้'), findsNothing);
  });
}
