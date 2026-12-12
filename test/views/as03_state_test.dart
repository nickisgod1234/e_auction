// หน้าจอง AS03 ทาง cm-api (F1): ถามสถานะย่อ (state + ETag) ดึงเต็มเฉพาะเมื่อ version เปลี่ยน
// push reservation_result ปลุก · จองครบ (sold_out) หยุดถาม
import 'dart:convert';

import 'package:e_auction/core/api_client.dart';
import 'package:e_auction/core/cm_api.dart';
import 'package:e_auction/core/token_store.dart';
import 'package:e_auction/services/push_notification_service.dart';
import 'package:e_auction/views/first_page/auction_page/quantity_reduction_auction_detail_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  late List<String> calls;
  late List<String?> ifNoneMatch;
  late String version;
  late String state;
  late int reserved;
  late int failDetails;
  final endsAt = DateTime.now().add(const Duration(days: 1));

  Map<String, Object?> auction() => {
        'id': 520, 'product_id': 700, 'type': 'AS03', 'title': 'แก้วกาแฟ', 'description': '', 'images': [],
        'state': state, 'starts_at': '2026-01-01T10:00:00+07:00', 'ends_at': endsAt.toIso8601String(),
        'start_price': 10, 'current_price': 10, 'step': 0, 'bid_count': reserved, 'bidder_count': reserved,
        'quantity': {'total': 5, 'reserved': reserved},
      };

  setUp(() {
    calls = [];
    ifNoneMatch = [];
    version = 'v1';
    state = 'live';
    reserved = 0;
    failDetails = 0;
    CmApi.baseUrl = 'http://cm.test/api/v1';
    TokenStore.instance = MemoryTokenStore('T');
    SharedPreferences.setMockInitialValues({'id': '900', 'phone_number': '0812345678'});
    ApiClient.instance = ApiClient(client: MockClient((req) async {
      final path = req.url.path.replaceFirst('/api/v1', '');
      calls.add('${req.method} $path');
      const json = {'content-type': 'application/json; charset=utf-8'};
      if (path == '/biddee/auctions/520/state') {
        ifNoneMatch.add(req.headers['If-None-Match']);
        final etag = '"$version"';
        if (req.headers['If-None-Match'] == etag) return http.Response('', 304, headers: {'etag': etag});
        return http.Response.bytes(
            utf8.encode(jsonEncode({
              'ok': true,
              'data': {
                'version': version, 'auction_id': 520, 'type': 'AS03', 'state': state, 'current_price': 10,
                'ends_at': endsAt.toIso8601String(), 'bid_count': reserved, 'last_bid_id': reserved == 0 ? null : reserved,
                'remaining_qty': 5 - reserved, 'announced': false,
              }
            })),
            200,
            headers: {...json, 'etag': etag});
      }
      Object? data;
      if (path == '/biddee/auctions/520' && failDetails > 0) {
        failDetails--;
        return http.Response('', 503);
      }
      if (path == '/biddee/auctions/520') data = auction();
      return http.Response.bytes(utf8.encode(jsonEncode({'ok': true, 'data': data ?? []})), 200, headers: json);
    }));
  });

  tearDown(() {
    CmApi.baseUrl = const String.fromEnvironment('CM_API_BASE');
    ApiClient.instance = ApiClient();
  });

  int states() => calls.where((c) => c == 'GET /biddee/auctions/520/state').length;
  int details() => calls.where((c) => c == 'GET /biddee/auctions/520').length;

  Future<void> open(WidgetTester tester) async {
    tester.view.physicalSize = const Size(1290, 2796);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    final original = FlutterError.onError;
    FlutterError.onError = (d) {
      if (d.exceptionAsString().contains('overflowed')) return;
      original?.call(d);
    };
    addTearDown(() => FlutterError.onError = original);
    await tester.pumpWidget(MaterialApp(
        home: QuantityReductionAuctionDetailPage(auctionData: {
      'id': '520', 'quotation_more_information_id': '520', 'quotation_type_code': 'AS03', 'title': 'แก้วกาแฟ',
      'end_date': endsAt.toIso8601String(), 'start_date': '2026-01-01T10:00:00+07:00',
    })));
    for (var i = 0; i < 5; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
  }

  Future<void> close(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 20));
  }

  testWidgets('เปิดหน้า: สถานะย่อแล้วดึงเต็มครั้งเดียว · ไม่เปลี่ยน 304 · ไม่ดึงทุก 15 วิแบบเดิม', (tester) async {
    await open(tester);
    expect(states(), 1);
    expect(details(), 1);
    await tester.pump(const Duration(seconds: 10));
    await tester.pump(const Duration(milliseconds: 200));
    expect(states(), 2);
    expect(ifNoneMatch.last, '"v1"');
    expect(details(), 1, reason: '304 ไม่ดึงเต็ม');
    await close(tester);
  });

  testWidgets('push reservation_result ของประมูลนี้ → ถามทันที เปลี่ยนแล้วดึงเต็ม · จองครบ (sold_out) หยุดถาม', (tester) async {
    await open(tester);
    PushNotificationService.publish({'type': 'reservation_result', 'auction_id': '999'});
    await tester.pump(const Duration(milliseconds: 200));
    expect(states(), 1);
    version = 'v2';
    reserved = 5;
    state = 'sold_out';
    PushNotificationService.publish({'type': 'reservation_result', 'auction_id': '520'});
    await tester.pump(const Duration(milliseconds: 300));
    expect(states(), 2);
    expect(details(), 2);
    await tester.pump(const Duration(minutes: 2));
    expect(states(), 2, reason: 'จองครบแล้วไม่ถามต่อ');
    await close(tester);
  });

  testWidgets('version เปลี่ยนแต่ดึงเต็มล้ม → ลืม ETag รอบถัดไปดึงเต็มอีก (จำนวนเหลือไม่ค้าง)', (tester) async {
    await open(tester);
    version = 'v2';
    reserved = 2;
    failDetails = 1;
    PushNotificationService.publish({'type': 'reservation_result', 'auction_id': '520'});
    await tester.pump(const Duration(seconds: 1));
    expect(details(), 2, reason: 'พยายามดึงเต็มแล้วแต่ล้ม');
    await tester.pump(const Duration(seconds: 3));
    await tester.pump(const Duration(seconds: 1));
    expect(ifNoneMatch.sublist(0, 3), [null, '"v1"', null], reason: 'ลืม ETag หลังดึงเต็มล้ม รอบถัดไปไม่ได้ 304');
    expect(details(), 3);
    await close(tester);
  });
}
