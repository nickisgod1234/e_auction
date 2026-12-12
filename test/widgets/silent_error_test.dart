// T4: เกิดข้อผิดพลาดแล้วแอปต้องไม่เงียบ
// เปิดหน้า "ประมูลของฉัน" ตอนเน็ตหลุด ต้องเห็นข้อความภาษาไทยพร้อมปุ่มลองใหม่ (เดิมรายการว่างเงียบๆ)

import 'package:e_auction/core/api_client.dart';
import 'package:e_auction/views/first_page/auction_page/my_auctions_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;

import '../flows/fakes.dart';

void main() {
  testWidgets('หน้าประมูลของฉัน: เน็ตหลุด → แจ้งเชื่อมต่อไม่ได้ พร้อมปุ่มลองใหม่', (tester) async {
    seedLoggedInUser();
    // ทุกคำขอทำเหมือนต่อเซิร์ฟเวอร์ไม่ได้
    final offline = FakeBackendClient((method, url, body) => const FakeReply.offline());
    final saved = ApiClient.instance;
    ApiClient.instance = ApiClient(client: offline);
    addTearDown(() => ApiClient.instance = saved);

    await http.runWithClient(() async {
      await tester.pumpWidget(const MaterialApp(home: MyAuctionsPage()));
      for (var i = 0; i < 20; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
    }, () => offline);

    expect(find.text('เชื่อมต่ออินเทอร์เน็ตไม่ได้ ตรวจสอบเน็ตแล้วลองใหม่'), findsOneWidget);
    expect(find.widgetWithText(SnackBarAction, 'ลองใหม่'), findsOneWidget);

    // ปิดหน้าให้ timer ที่ค้างหยุด
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 5));
  });
}
