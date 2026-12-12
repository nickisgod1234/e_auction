// ประมูลทาง cm-api: แปลงเป็นรูปแบบเดิม · เสนอราคา/จองส่งแค่ราคา/จำนวน · error ของเซิร์ฟเวอร์เป็นข้อความไทย
import 'dart:convert';

import 'package:e_auction/core/api_client.dart';
import 'package:e_auction/core/cm_api.dart';
import 'package:e_auction/core/token_store.dart';
import 'package:e_auction/services/bid_service.dart';
import 'package:e_auction/services/product_service.dart';
import 'package:e_auction/services/user_bid_history_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

Map<String, Object?> _auction({int id = 410, String type = 'AS01', String state = 'live', Map? quantity}) => {
      'id': id, 'product_id': 600, 'type': type, 'title': 'นาฬิกา', 'description': 'สภาพดี', 'notes': 'ส่งฟรี',
      'images': ['https://cm.test/u/a.jpg'], 'state': state,
      'starts_at': '2026-11-22T10:00:00+07:00', 'ends_at': '2026-11-23T10:00:00+07:00',
      'start_price': 900, 'current_price': 1000, 'step': 50, 'bid_count': 2, 'bidder_count': 2,
      'quantity': quantity, 'seller_customer_id': 17, 'server_time': '2026-11-22T12:00:00+07:00',
    };

void main() {
  final calls = <String>[];
  final bodies = <String, Object?>{};
  late Map<String, Object> routes;
  late Map<String, (int, Map)> errors;

  setUp(() {
    calls.clear();
    bodies.clear();
    routes = {};
    errors = {};
    CmApi.baseUrl = 'http://cm.test/api/v1';
    TokenStore.instance = MemoryTokenStore('T');
    SharedPreferences.setMockInitialValues({'id': '900', 'phone_number': '0812345678'});
    ApiClient.instance = ApiClient(client: MockClient((req) async {
      final key = '${req.method} ${req.url.path.replaceFirst('/api/v1', '')}';
      calls.add('$key?${req.url.query}');
      if (req.body.isNotEmpty) bodies[key] = jsonDecode(req.body);
      final err = errors[key];
      if (err != null) {
        return http.Response.bytes(utf8.encode(jsonEncode({'ok': false, 'error': err.$2})), err.$1,
            headers: {'content-type': 'application/json; charset=utf-8'});
      }
      final data = routes[key] ?? [];
      return http.Response.bytes(utf8.encode(jsonEncode({'ok': true, 'data': data})), 200,
          headers: {'content-type': 'application/json; charset=utf-8'});
    }));
  });

  tearDown(() {
    CmApi.baseUrl = const String.fromEnvironment('CM_API_BASE');
    ApiClient.instance = ApiClient();
  });

  test('หน้าแรก: โหลดเฉพาะ live + upcoming จากเซิร์ฟเวอร์ แปลงเป็นช่องเดิม รูปเป็น URL เต็ม', () async {
    routes['GET /biddee/auctions'] = [_auction()];
    final svc = ProductService(baseUrl: 'http://erp.test');
    final list = await svc.getAllAuctionProducts();
    expect(calls.where((c) => c.contains('/biddee/auctions')).map((c) => RegExp(r'state=(\w+)').firstMatch(c)!.group(1)),
        ['live', 'upcoming']);
    expect(list, hasLength(2), reason: "ของปลอมตอบรายการเดียวกันทั้งสองสถานะ");
    final q = list!.first;
    expect(q['quotation_more_information_id'], '410');
    expect(q['quotation_type_code'], 'AS01');
    expect(q['current_price'], 1000);
    expect(q['minimum_increase'], 50);
    final app = svc.convertToAppFormat(q);
    expect(app['images'], ['https://cm.test/u/a.jpg']);
    expect(app['image'], 'https://cm.test/u/a.jpg', reason: 'ห้ามต่อ URL ซ้อน');
    expect(app['title'], 'นาฬิกา');
  });

  test('รายละเอียด: ประวัติเรียงเก่า→ใหม่ ของฉันมีรหัสและเบอร์ของฉัน ของคนอื่นชื่อปิดบัง', () async {
    routes['GET /biddee/auctions/410'] = _auction();
    routes['GET /biddee/auctions/410/bids'] = [
      {'id': 2, 'amount': 1000, 'quantity': 1, 'bidder': 'xxx-xxx-1111', 'is_mine': false, 'bid_at': '2026-11-22T11:00:00+07:00'},
      {'id': 1, 'amount': 950, 'quantity': 1, 'bidder': 'xxx-xxx-5678', 'is_mine': true, 'bid_at': '2026-11-22T10:30:00+07:00'},
    ];
    final d = (await const BidService().latest('410'))!;
    final bids = d['bid_history'] as List;
    expect(bids.map((b) => b['bid_amount']), [950, 1000]);
    expect(bids.first['bidder_id'], '900');
    expect(bids.first['bidder_name'], '0812345678');
    expect(bids.last['bidder_name'], 'xxx-xxx-1111');
    expect(bids.last['bidder_id'], '');
  });

  test('เสนอราคา: ส่งแค่ amount · ราคาต่ำไปได้เหตุผลจากเซิร์ฟเวอร์ · คูปองรางวัล', () async {
    routes['POST /biddee/auctions/410/bids'] = {'bid': {}, 'auction': _auction(), 'coupon': {'code': 'C1', 'name': 'ลด 5%'}};
    final ok = await const BidService()
        .place(quotationId: '410', minimumIncrease: '50', bidAmount: '1050', bidderId: '900', bidderName: 'x');
    expect(ok.success, isTrue);
    expect(bodies['POST /biddee/auctions/410/bids'], {'amount': 1050});
    expect(BidService.lastCoupon?['name'], 'ลด 5%');

    errors['POST /biddee/auctions/410/bids'] = (422, {'code': 'BID_TOO_LOW', 'message': 'ราคาต้องไม่ต่ำกว่า 1,050 บาท', 'details': {'min_amount': 1050}});
    final no = await const BidService()
        .place(quotationId: '410', minimumIncrease: '50', bidAmount: '1000', bidderId: '900', bidderName: 'x');
    expect(no.success, isFalse);
    expect(no.message, 'ราคาต้องไม่ต่ำกว่า 1,050 บาท');
  });

  test('จอง AS03: ส่งแค่ quantity · ของไม่พอโยน ReservationRejected พร้อมเหตุผล', () async {
    routes['POST /biddee/auctions/411/reservations'] = {
      'bid': {}, 'auction': _auction(id: 411, type: 'AS03', quantity: {'total': 10, 'reserved': 4, 'remaining': 6}), 'coupon': null,
    };
    final a = await const BidService().reserve(quotationId: '411', quantity: 3, price: 500, bidderId: '900', bidderName: 'x');
    expect(bodies['POST /biddee/auctions/411/reservations'], {'quantity': 3});
    expect(a!['current_quantity_sold'], 4);
    expect(a['max_quantity_available'], 10);

    errors['POST /biddee/auctions/411/reservations'] = (409, {'code': 'NOT_ENOUGH_STOCK', 'message': 'เหลือ 2 ชิ้น'});
    expect(
      () => const BidService().reserve(quotationId: '411', quantity: 3, price: 500, bidderId: '900', bidderName: 'x'),
      throwsA(isA<ReservationRejected>().having((e) => e.message, 'message', 'เหลือ 2 ชิ้น')),
    );
  });

  test('ประวัติของฉัน: จาก /me/bids ด้วย token แปลงเป็นแถวแบบเดิม', () async {
    routes['GET /biddee/me/bids'] = [
      {
        ..._auction(),
        'my': {'bid_count': 2, 'best_bid': 1000, 'reserved_quantity': 0, 'total_amount': 0, 'last_bid_at': '2026-11-22T11:00:00+07:00', 'is_leading': true, 'won': false},
      }
    ];
    final r = await UserBidHistoryService.getUserBidHistory('ไม่ถูกใช้');
    final rows = UserBidHistoryService.convertBidHistoryToAppFormat(r['data']['bid_history'] as List);
    expect(rows.single['myBid'], 1000);
    expect(rows.single['image'], 'https://cm.test/u/a.jpg');
    expect(calls.single, contains('/biddee/me/bids'));
  });
}
