import 'dart:convert';

import 'package:e_auction/core/api_client.dart';
import 'package:e_auction/core/app_error.dart';
import 'package:e_auction/services/user_bid_history_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

/// ให้ ApiClient ตอบตามที่กำหนด และเก็บ URL ที่ถูกเรียกไว้ตรวจ
List<Uri> fakeServer(http.Response Function(Uri url) respond) {
  final calls = <Uri>[];
  ApiClient.instance = ApiClient(client: MockClient((request) async {
    calls.add(request.url);
    return respond(request.url);
  }));
  return calls;
}

void main() {
  final original = ApiClient.instance;
  tearDown(() => ApiClient.instance = original);

  group('getUserBidHistory', () {
    test('เรียก action และ bidder_id ถูกต้อง', () async {
      final calls = fakeServer((_) => http.Response('[]', 200));
      await UserBidHistoryService.getUserBidHistory('42');
      expect(calls.single.queryParameters,
          {'action': 'user_bid_history', 'bidder_id': '42'});
      expect(calls.single.path, endsWith('list_quotation_type_auction_price_controller.php'));
    });

    test('เซิร์ฟเวอร์ส่ง List มา แปลงเป็นรูป status/data เหมือนเดิม', () async {
      fakeServer((_) => http.Response(jsonEncode([{'bid_id': 1}]), 200));
      final result = await UserBidHistoryService.getUserBidHistory('42');
      expect(result['status'], 'success');
      expect(result['data']['bid_history'], [{'bid_id': 1}]);
    });

    test('เซิร์ฟเวอร์ส่ง Map มา คืนตามนั้น', () async {
      fakeServer((_) => http.Response(
          jsonEncode({'status': 'error', 'message': 'x'}), 200));
      final result = await UserBidHistoryService.getUserBidHistory('42');
      expect(result['status'], 'error');
    });

    test('เซิร์ฟเวอร์ล่ม โยน AppError ให้หน้าจอแสดงข้อความได้', () async {
      fakeServer((_) => http.Response('down', 503));
      await expectLater(UserBidHistoryService.getUserBidHistory('42'),
          throwsA(isA<AppError>().having((e) => e.statusCode, 'status', 503)));
    });
  });

  group('getUserBidRanking', () {
    test('ส่ง id และ action แล้วคืน List', () async {
      final calls = fakeServer((_) => http.Response(jsonEncode([{'rank': 1}]), 200));
      final result = await UserBidHistoryService.getUserBidRanking('7');
      expect(calls.single.queryParameters, {'id': '7', 'action': 'user_bid_ranking'});
      expect(result, [{'rank': 1}]);
    });

    test('ดึงไม่ได้คืนรายการว่าง ไม่ทำให้หน้าพัง', () async {
      fakeServer((_) => http.Response('oops', 500));
      expect(await UserBidHistoryService.getUserBidRanking('7'), isEmpty);
    });
  });

  test('getUserBidStats คืน Map ที่เซิร์ฟเวอร์ส่งมา', () async {
    fakeServer((_) => http.Response(jsonEncode({'total_bids': 3}), 200));
    expect(await UserBidHistoryService.getUserBidStats('42'), {'total_bids': 3});
  });
}
