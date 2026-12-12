// ราคา realtime ทาง cm-api (F1): ถามสถานะย่อ (state + ETag) ดึงรายละเอียดเต็มเฉพาะเมื่อ version เปลี่ยน
// ช่วงถาม 3 วิเมื่อใกล้ปิด/มีคนเพิ่งเสนอ นอกนั้น 10 วิ · push outbid ปลุก · เบื้องหลังหยุด · ปิดประมูลแล้วหยุด
import 'dart:convert';

import 'package:e_auction/core/api_client.dart';
import 'package:e_auction/core/cm_api.dart';
import 'package:e_auction/core/token_store.dart';
import 'package:e_auction/services/bid_service.dart';
import 'package:e_auction/services/push_notification_service.dart';
import 'package:e_auction/views/first_page/auction_page/auction_detail_view_page.dart';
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
  late DateTime endsAt;
  late List<Map<String, Object?>> bids;
  late int failDetails;

  Map<String, Object?> auction() => {
        'id': 410, 'product_id': 600, 'type': 'AS01', 'title': 'นาฬิกา', 'description': '', 'images': [],
        'state': state, 'starts_at': '2026-01-01T10:00:00+07:00', 'ends_at': endsAt.toIso8601String(),
        'start_price': 900, 'current_price': bids.isEmpty ? 900 : bids.last['amount'], 'step': 50,
        'bid_count': bids.length, 'bidder_count': bids.length,
      };

  setUp(() {
    calls = [];
    ifNoneMatch = [];
    failDetails = 0;
    version = 'v1';
    state = 'live';
    endsAt = DateTime.now().add(const Duration(days: 1));
    bids = [
      {'id': 1, 'amount': 1000, 'bidder': 'ผู้ประมูล 1', 'is_mine': false, 'bid_at': '2026-01-01T10:00:00+07:00'}
    ];
    CmApi.baseUrl = 'http://cm.test/api/v1';
    TokenStore.instance = MemoryTokenStore('T');
    SharedPreferences.setMockInitialValues({'id': '900', 'phone_number': '0812345678'});
    ApiClient.instance = ApiClient(client: MockClient((req) async {
      final path = req.url.path.replaceFirst('/api/v1', '');
      calls.add('${req.method} $path');
      const json = {'content-type': 'application/json; charset=utf-8'};
      Object? data;
      if (path == '/biddee/auctions/410/state') {
        ifNoneMatch.add(req.headers['If-None-Match']);
        final etag = '"$version"';
        if (req.headers['If-None-Match'] == etag) {
          return http.Response('', 304, headers: {'etag': etag});
        }
        return http.Response.bytes(
            utf8.encode(jsonEncode({
              'ok': true,
              'data': {
                'version': version, 'auction_id': 410, 'type': 'AS01', 'state': state,
                'current_price': auction()['current_price'], 'ends_at': endsAt.toIso8601String(),
                'bid_count': bids.length, 'last_bid_id': bids.isEmpty ? null : bids.last['id'],
                'remaining_qty': null, 'announced': false,
              }
            })),
            200,
            headers: {...json, 'etag': etag});
      }
      if (path == '/biddee/auctions/410' && failDetails > 0) {
        failDetails--;
        return http.Response('', 503);
      }
      if (path == '/biddee/auctions/410') data = auction();
      if (path == '/biddee/auctions/410/bids') data = bids;
      return http.Response.bytes(utf8.encode(jsonEncode({'ok': true, 'data': data ?? []})), 200, headers: json);
    }));
  });

  tearDown(() {
    CmApi.baseUrl = const String.fromEnvironment('CM_API_BASE');
    ApiClient.instance = ApiClient();
  });

  int count(String path) => calls.where((c) => c == path).length;
  int states() => count('GET /biddee/auctions/410/state');
  int details() => count('GET /biddee/auctions/410');

  Future<void> open(WidgetTester tester) async {
    tester.view.physicalSize = const Size(1290, 2796);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    // ล้นจอจากฟอนต์ทดสอบ (กว้างกว่าฟอนต์จริง) ไม่นับ
    final original = FlutterError.onError;
    FlutterError.onError = (d) {
      if (d.exceptionAsString().contains('overflowed')) return;
      original?.call(d);
    };
    addTearDown(() => FlutterError.onError = original);
    await tester.pumpWidget(const MaterialApp(
        home: Scaffold(
            body: SingleChildScrollView(
                child: RealtimeAuctionPriceWidget(quotationId: '410', baseUrl: 'http://erp.test', auctionTitle: 'นาฬิกา')))));
    for (var i = 0; i < 5; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
  }

  Future<void> close(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 15));
  }

  testWidgets('เปิดหน้า: ถามสถานะย่อแล้วดึงเต็มครั้งเดียว · ไม่เปลี่ยน = 304 ไม่ดึงเต็ม · ห่าง 10 วิ', (tester) async {
    await open(tester);
    expect(states(), 1);
    expect(ifNoneMatch.first, isNull);
    expect(details(), 1);
    expect(count('GET /biddee/auctions/410/bids'), 1);
    expect(find.textContaining('1,000'), findsWidgets);

    // ประวัติเก่า (ไม่มีคนเพิ่งเสนอ) และยังไม่ใกล้ปิด → รอบละ 10 วิ
    await tester.pump(const Duration(seconds: 3));
    expect(states(), 1, reason: 'ยังไม่ครบ 10 วิ');
    await tester.pump(const Duration(seconds: 7));
    expect(states(), 2);
    expect(ifNoneMatch.last, '"v1"', reason: 'ส่ง ETag ของรอบก่อน');
    await tester.pump(const Duration(milliseconds: 200));
    expect(details(), 1, reason: '304 ไม่ดึงรายละเอียดซ้ำ');
    await close(tester);
  });

  testWidgets('version เปลี่ยน (มีคนเสนอ) → ดึงเต็ม แล้วถามถี่ขึ้นเป็น 3 วิ', (tester) async {
    await open(tester);
    version = 'v2';
    bids = [...bids, {'id': 2, 'amount': 1100, 'bidder': 'ผู้ประมูล 2', 'is_mine': false, 'bid_at': '2026-01-01T10:05:00+07:00'}];
    await tester.pump(const Duration(seconds: 10));
    await tester.pump(const Duration(milliseconds: 300));
    expect(details(), 2);
    expect(find.textContaining('1,100'), findsWidgets);
    final at = states();
    await tester.pump(const Duration(seconds: 3));
    expect(states(), at + 1, reason: 'มีคนเพิ่งเสนอภายใน 1 นาที ถามทุก 3 วิ');
    await close(tester);
  });

  testWidgets('version เปลี่ยนแต่ดึงเต็มล้ม → รอบถัดไปไม่ส่ง ETag ใหม่ (ไม่ได้ 304) แล้วดึงเต็มอีกจนราคาขึ้น', (tester) async {
    await open(tester);
    version = 'v2';
    bids = [...bids, {'id': 2, 'amount': 1100, 'bidder': 'ผู้ประมูล 2', 'is_mine': false, 'bid_at': '2026-01-01T10:05:00+07:00'}];
    failDetails = 1;
    await tester.pump(const Duration(seconds: 10));
    await tester.pump(const Duration(seconds: 1));
    expect(details(), 2, reason: 'พยายามดึงเต็มแล้วแต่ล้ม');
    expect(find.textContaining('1,100'), findsNothing);
    await tester.pump(const Duration(seconds: 10));
    await tester.pump(const Duration(seconds: 1));
    expect(ifNoneMatch.sublist(0, 3), [null, '"v1"', null], reason: 'ลืม ETag หลังดึงเต็มล้ม รอบถัดไปไม่ได้ 304');
    expect(details(), greaterThanOrEqualTo(3));
    expect(find.textContaining('1,100'), findsWidgets);
    await close(tester);
  });

  testWidgets('เหลือไม่ถึง 5 นาที ถามทุก 3 วิ', (tester) async {
    endsAt = DateTime.now().add(const Duration(minutes: 4));
    await open(tester);
    final at = states();
    await tester.pump(const Duration(seconds: 3));
    expect(states(), at + 1);
    await tester.pump(const Duration(seconds: 3));
    expect(states(), at + 2);
    await close(tester);
  });

  testWidgets('push outbid ของประมูลนี้ปลุกให้ถามทันที · ประมูลอื่นไม่สน', (tester) async {
    await open(tester);
    final at = states();
    PushNotificationService.publish({'type': 'outbid', 'auction_id': '999'});
    await tester.pump(const Duration(milliseconds: 200));
    expect(states(), at);
    version = 'v2';
    PushNotificationService.publish({'type': 'outbid', 'auction_id': '410'});
    await tester.pump(const Duration(milliseconds: 300));
    expect(states(), at + 1);
    expect(details(), 2);
    await close(tester);
  });

  testWidgets('แอปอยู่เบื้องหลังไม่ถาม · กลับมาเปิดถามทันที', (tester) async {
    await open(tester);
    final at = states();
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    await tester.pump(const Duration(minutes: 1));
    expect(states(), at);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pump(const Duration(milliseconds: 200));
    expect(states(), at + 1);
    await close(tester);
  });

  testWidgets('ปิดประมูลแล้ว (state ended) หยุดถาม', (tester) async {
    await open(tester);
    state = 'ended';
    version = 'v9';
    await tester.pump(const Duration(seconds: 10));
    await tester.pump(const Duration(milliseconds: 300));
    final at = states();
    await tester.pump(const Duration(minutes: 2));
    expect(states(), at);
    await close(tester);
  });

  test('ช่วงถาม: ≤ 5 นาที หรือเสนอภายใน 1 นาที = 3 วิ · นอกนั้น 10 วิ', () {
    final now = DateTime(2026, 12, 8, 17, 0);
    expect(AuctionStateWatch.interval(endsAt: now.add(const Duration(minutes: 5)), now: now), AuctionStateWatch.fast);
    expect(AuctionStateWatch.interval(endsAt: now.add(const Duration(minutes: 6)), now: now), AuctionStateWatch.slow);
    expect(AuctionStateWatch.interval(endsAt: now.subtract(const Duration(minutes: 1)), now: now), AuctionStateWatch.slow);
    expect(AuctionStateWatch.interval(lastBidAt: now.subtract(const Duration(seconds: 50)), now: now), AuctionStateWatch.fast);
    expect(AuctionStateWatch.interval(lastBidAt: now.subtract(const Duration(minutes: 2)), now: now), AuctionStateWatch.slow);
    expect(AuctionStateWatch.interval(now: now), AuctionStateWatch.slow);
  });
}
