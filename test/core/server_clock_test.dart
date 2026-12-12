import 'dart:io' show HttpDate;

import 'package:e_auction/core/server_clock.dart';
import 'package:e_auction/services/product_service.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  tearDown(() => ServerClock.offset = Duration.zero);

  test('จำส่วนต่างจาก header Date ของเซิร์ฟเวอร์', () {
    final device = DateTime.utc(2026, 11, 22, 10);
    ServerClock.sync(HttpDate.format(device.subtract(const Duration(hours: 3))), deviceNow: device);
    expect(ServerClock.offset, const Duration(hours: -3));
  });

  test('ต่างไม่ถึง 5 วินาทีถือว่าตรง · header ผิดรูปแบบไม่เปลี่ยนค่าเดิม', () {
    final device = DateTime.utc(2026, 11, 22, 10);
    ServerClock.sync(HttpDate.format(device.add(const Duration(seconds: 2))), deviceNow: device);
    expect(ServerClock.offset, Duration.zero);
    ServerClock.offset = const Duration(minutes: 1);
    ServerClock.sync('ไม่ใช่วันที่');
    ServerClock.sync(null);
    expect(ServerClock.offset, const Duration(minutes: 1));
  });

  test('AuctionFeed แยกแท็บตามเวลาที่ให้ ไม่ใช่นาฬิกาเครื่อง', () {
    final now = DateTime(2026, 11, 22, 12);
    Map<String, dynamic> p(String id, int startH, int endH) => {
          'quotation_id': id,
          'auction_start_date': now.add(Duration(hours: startH)).toIso8601String(),
          'auction_end_date': now.add(Duration(hours: endH)).toIso8601String(),
        };
    final feed = AuctionFeed.split([p('now', -1, 1), p('soon', 1, 2), p('done', -3, -1), {'quotation_id': 'x'}], now);
    expect(feed.current.map((e) => e['quotation_id']), ['now']);
    expect(feed.upcoming.map((e) => e['quotation_id']), ['soon']);
  });

  test('ProductService คิดสถานะ เวลาที่เหลือ และวันเริ่มด้วยเวลาเซิร์ฟเวอร์ (นาฬิกาเครื่องเร็วไป 3 ชม.)', () {
    String at(Duration d) => DateTime.now().add(d).toIso8601String().substring(0, 19);
    ServerClock.offset = const Duration(hours: -3);
    final m = ProductService(baseUrl: 'http://erp.test').convertToAppFormat({
      'quotation_id': '1', 'short_text': 'นาฬิกา', 'auction_start_date': at(const Duration(hours: -1)),
      'auction_end_date': at(const Duration(hours: 1)),
    });
    expect(m['status'], 'upcoming', reason: 'ตามเวลาเซิร์ฟเวอร์ยังไม่ถึงเวลาเริ่ม');
    expect(m['timeRemaining'], startsWith('เหลือ 3 ชั่วโมง'), reason: 'เครื่องคิดได้แค่ 1 ชม.');
    expect(m['timeUntilStart'], isNot('เริ่มแล้ว'));
  });
}
