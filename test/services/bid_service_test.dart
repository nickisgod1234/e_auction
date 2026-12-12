// เสนอราคา (ขั้น 4): ตรวจ login/เวลาก่อนเปิดช่องกรอก · ผลจาก ERP
import 'dart:convert';

import 'package:e_auction/core/api_client.dart';
import 'package:e_auction/core/app_error.dart';
import 'package:e_auction/services/bid_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  final now = DateTime(2026, 11, 22, 12);
  Map<String, dynamic> auction(int startH, int endH) => {
        'auction_start_date': now.add(Duration(hours: startH)).toIso8601String(),
        'auction_end_date': now.add(Duration(hours: endH)).toIso8601String(),
      };

  tearDown(() => ApiClient.instance = ApiClient());

  test('ตรวจเวลา: กำลังประมูล · ยังไม่เริ่ม · หมดเวลา · ใช้คีย์ของการ์ดได้', () {
    expect(BidService.timeBlock(auction(-1, 1), now: now), isNull);
    expect(BidService.timeBlock(auction(1, 2), now: now), BidBlock.notStarted);
    expect(BidService.timeBlock(auction(-2, -1), now: now), BidBlock.ended);
    expect(BidService.timeBlock({'end_date': now.toIso8601String()}, now: now), BidBlock.ended,
        reason: 'ถึงเวลาปิดพอดีถือว่าปิด');
  });

  test('ยังไม่ login ห้ามเสนอราคา', () async {
    SharedPreferences.setMockInitialValues({});
    expect(await BidService.check(auction(-1, 1), now: now), BidBlock.notLoggedIn);
    SharedPreferences.setMockInitialValues({'id': '4321'});
    expect(await BidService.check(auction(-1, 1), now: now), isNull);
  });

  test('ส่งราคา: สำเร็จ / ERP ไม่รับ / เซิร์ฟเวอร์ล่ม', () async {
    var reply = http.Response(jsonEncode({'status': 'success', 'data': {'calculation': 'x'}}), 200);
    Map<String, dynamic>? sent;
    ApiClient.instance = ApiClient(client: MockClient((req) async {
      expect(req.method, 'POST');
      expect(req.url.queryParameters['id'], '101');
      sent = jsonDecode(req.body) as Map<String, dynamic>;
      return reply;
    }));
    Future<BidResult> place() => const BidService()
        .place(quotationId: '101', minimumIncrease: '50', bidAmount: '1100', bidderId: '4321', bidderName: '0812345678');

    final ok = await place();
    expect(ok.success, isTrue);
    expect(sent!['bid_amount'], '1100');

    reply = http.Response.bytes(utf8.encode(jsonEncode({'status': 'error', 'message': 'ราคาต่ำไป'})), 200);
    final no = await place();
    expect(no.success, isFalse);
    expect(no.message, 'ราคาต่ำไป');

    reply = http.Response('error', 500);
    expect(place, throwsA(isA<AppError>()));
  });

  test('ประวัติผู้จอง AS03 (ทางเดิม): GET action=bid_history ผ่านตัวเชื่อมต่อกลาง · ล่ม/รูปแบบผิดคืน null', () async {
    final urls = <Uri>[];
    var reply = http.Response(jsonEncode([{'bidder_name': '081xxx', 'quantity': 2}]), 200);
    ApiClient.instance = ApiClient(client: MockClient((req) async {
      urls.add(req.url);
      return reply;
    }));
    final rows = await const BidService().bidHistory('201');
    expect(rows, hasLength(1));
    expect(urls.single.queryParameters, {'id': '201', 'action': 'bid_history'});
    expect(urls.single.path, endsWith('list_quotation_type_auction_price_controller.php'));
    reply = http.Response(jsonEncode({'status': 'error'}), 200);
    expect(await const BidService().bidHistory('201'), isNull);
    reply = http.Response('error', 500);
    expect(await const BidService().bidHistory('201'), isNull);
  });
}
