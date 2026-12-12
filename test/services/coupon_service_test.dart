// คูปองทาง cm-api (T6): รายการ · รายละเอียด · กรอกรหัส · quote · ใช้กับประมูลที่ชนะ · ประมูลที่ชนะ
// ผู้ใช้มาจาก token (ไม่ส่ง user_id) · error ของเซิร์ฟเวอร์เป็นข้อความไทย
import 'dart:convert';

import 'package:e_auction/core/api_client.dart';
import 'package:e_auction/core/app_error.dart';
import 'package:e_auction/core/cm_api.dart';
import 'package:e_auction/core/token_store.dart';
import 'package:e_auction/models/coupon_model.dart';
import 'package:e_auction/services/coupon_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';


Map<String, Object?> coupon(String code, String status, {double? percent = 10, double? used, String? ref}) => {
      'id': code.hashCode, 'code': code, 'type': 'promotion', 'name': 'ลด $code', 'description': null,
      'status': status, 'quotation_id': null, 'discount_percent': percent, 'discount_amount': percent == null ? 100.0 : null,
      'min_purchase_amount': 0.0, 'max_discount_amount': 500.0, 'created_at': '2026-11-29T10:00:00+07:00',
      'expires_at': '2026-12-29T10:00:00+07:00', 'used_at': used == null ? null : '2026-11-30T10:00:00+07:00',
      'used_in_order_id': ref, 'used_discount': used,
    };

void main() {
  final calls = <String>[];
  final bodies = <String, Object?>{};
  late Map<String, Object> routes;
  late Map<String, (int, Map<String, Object?>)> errors;

  setUp(() {
    calls.clear();
    bodies.clear();
    routes = {};
    errors = {};
    SharedPreferences.setMockInitialValues({'id': '900'});
    CmApi.baseUrl = 'http://cm.test/api/v1';
    TokenStore.instance = MemoryTokenStore('T');
    ApiClient.instance = ApiClient(client: MockClient((req) async {
      final key = '${req.method} ${req.url.path.replaceFirst('/api/v1', '')}';
      calls.add(key);
      expect(req.headers['Authorization'], 'Bearer T');
      if (req.body.isNotEmpty) bodies[key] = jsonDecode(req.body);
      final err = errors[key];
      if (err != null) {
        return http.Response.bytes(utf8.encode(jsonEncode({'ok': false, 'error': err.$2})), err.$1,
            headers: {'content-type': 'application/json; charset=utf-8'});
      }
      final data = routes[key];
      return http.Response.bytes(utf8.encode(jsonEncode(data == null ? {'ok': false, 'error': {'code': 'NOT_FOUND', 'message': 'ไม่พบ'}} : {'ok': true, 'data': data})),
          data == null ? 404 : 200,
          headers: {'content-type': 'application/json; charset=utf-8'});
    }));
  });

  tearDown(() {
    CmApi.baseUrl = const String.fromEnvironment('CM_API_BASE');
    ApiClient.instance = ApiClient();
  });

  test('รายการ: แปลงช่องของ cm-api และนับตามสถานะ', () async {
    routes['GET /biddee/coupons'] = [
      coupon('BDAAAA1111', 'active'),
      coupon('BDBBBB2222', 'used', used: 120, ref: 'auction:410'),
      coupon('BDCCCC3333', 'expired'),
      coupon('BDDDDD4444', 'cancelled', percent: null),
    ];
    final list = await CouponService.list();
    expect(list.map((c) => c.code), ['BDAAAA1111', 'BDBBBB2222', 'BDCCCC3333', 'BDDDDD4444']);
    expect(list[0].canUse, isTrue);
    expect(list[0].displayName, 'ลด BDAAAA1111');
    expect(list[1].usedDiscount, 120);
    expect(list[1].usedAuctionId, '410');
    expect(list[1].statusText, 'ใช้แล้ว');
    expect(list[2].statusText, 'หมดอายุ');
    expect(list[3].statusText, 'ยกเลิก');
    expect(list[3].discountAmount, 100);
    final stats = CouponStats.of(list);
    expect([stats.total, stats.active, stats.used, stats.expired, stats.cancelled], [4, 1, 1, 1, 1]);
    expect(await CouponService.activeCount(), 1);
  });

  test('ไม่ใช้ cm-api หรือโหลดไม่ได้: ตัวเลขหน้าแรกเป็น 0 ไม่เรียก API', () async {
    CmApi.baseUrl = '';
    expect(await CouponService.activeCount(), 0);
    expect(calls, isEmpty);
    CmApi.baseUrl = 'http://cm.test/api/v1';
    errors['GET /biddee/coupons'] = (500, {'code': 'SERVER_ERROR', 'message': 'ผิดพลาด'});
    expect(await CouponService.activeCount(), 0);
  });

  test('กรอกรหัส: ส่งแค่รหัส (ตัดช่องว่าง) · ไม่พบได้ข้อความไทยของเซิร์ฟเวอร์', () async {
    routes['POST /biddee/coupons/claim'] = coupon('BDNEW00001', 'active');
    final c = await CouponService.claim('  promo10 ');
    expect(c.code, 'BDNEW00001');
    expect(bodies['POST /biddee/coupons/claim'], {'code': 'promo10'});

    errors['POST /biddee/coupons/claim'] = (404, {'code': 'COUPON_NOT_FOUND', 'message': 'ไม่พบรหัสคูปอง หรือคูปองหมดเขตแล้ว'});
    final e = await CouponService.claim('XXX').then<AppError?>((_) => null, onError: (Object e) => AppError.from(e));
    expect(e!.code, 'COUPON_NOT_FOUND');
    expect(e.message, 'ไม่พบรหัสคูปอง หรือคูปองหมดเขตแล้ว');
  });

  test('รายละเอียด · quote · ใช้: ส่ง amount / auction_id เป็นตัวเลข', () async {
    routes['GET /biddee/coupons/BDAAAA1111'] = coupon('BDAAAA1111', 'active');
    routes['POST /biddee/coupons/BDAAAA1111/quote'] = {'amount': 2000, 'discount': 200, 'total': 1800};
    routes['POST /biddee/coupons/BDAAAA1111/use'] = coupon('BDAAAA1111', 'used', used: 200, ref: 'auction:410');

    expect((await CouponService.detail('BDAAAA1111')).code, 'BDAAAA1111');
    final q = await CouponService.quote('BDAAAA1111', 2000);
    expect([q.amount, q.discount, q.total], [2000, 200, 1800]);
    expect(bodies['POST /biddee/coupons/BDAAAA1111/quote'], {'amount': 2000.0});
    final used = await CouponService.use('BDAAAA1111', '410');
    expect(used.isUsed, isTrue);
    expect(bodies['POST /biddee/coupons/BDAAAA1111/use'], {'auction_id': 410});

    errors['POST /biddee/coupons/BDAAAA1111/use'] = (409, {'code': 'AUCTION_NOT_WON', 'message': 'ใช้คูปองได้กับประมูลที่คุณชนะหรือจองได้แล้วเท่านั้น'});
    final e = await CouponService.use('BDAAAA1111', '411').then<AppError?>((_) => null, onError: (Object e) => AppError.from(e));
    expect(e!.code, 'AUCTION_NOT_WON');
  });

  test('ประมูลที่ชนะ: เฉพาะ won = true และตัดประมูลที่ใช้คูปองไปแล้ว', () async {
    Map<String, Object?> a(int id, String type, bool won, num total) => {
          'id': id, 'product_id': id + 1000, 'type': type, 'title': 'สินค้า $id', 'state': 'ended',
          'my': {'bid_count': 1, 'best_bid': total, 'reserved_quantity': 1, 'total_amount': total, 'is_leading': won, 'won': won},
        };
    routes['GET /biddee/me/bids'] = [a(410, 'AS01', true, 2000), a(411, 'AS02', false, 900), a(412, 'AS03', true, 1500), a(413, 'AS01', true, 700)];
    final won = await CouponService.wonAuctions(exclude: {'413'});
    expect(won.map((w) => w.auctionId), ['410', '412']);
    expect(won.first.title, 'สินค้า 410');
    expect(won.last.amount, 1500);
  });

  test('ประมูลที่ใช้คูปองแล้ว: นับเฉพาะคูปอง used (คูปองที่ถูกยกเลิกไม่กันประมูล เหมือนเซิร์ฟเวอร์)', () {
    final list = [
      Coupon.fromJson(coupon('A', 'used', used: 130, ref: 'auction:416')),
      Coupon.fromJson(coupon('B', 'cancelled', used: 130, ref: 'auction:417')),
      Coupon.fromJson(coupon('C', 'active')),
      Coupon.fromJson(coupon('D', 'used', used: 50, ref: 'order:9')),
    ];
    expect(CouponService.usedAuctionIds(list), {'416'});
  });
}
