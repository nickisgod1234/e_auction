// T5: รายการที่ฉันเสนอราคา · สถานะ · เลือกราคาที่ดีที่สุดต่อประมูล (AS02 ต่ำสุด)
import 'package:e_auction/core/server_clock.dart';
import 'package:e_auction/models/auction.dart';
import 'package:e_auction/models/bid_record.dart';
import 'package:e_auction/services/user_bid_history_service.dart';
import 'package:flutter_test/flutter_test.dart';

BidRecord _row(Map<String, dynamic> m) => UserBidHistoryService.toBidRecords([m]).single;

void main() {
  final future = DateTime.now().add(const Duration(days: 2)).toIso8601String();
  final past = DateTime.now().subtract(const Duration(days: 1)).toIso8601String();

  tearDown(() => ServerClock.offset = Duration.zero);

  test('แปลงแถวดิบเป็นค่ามีชนิด', () {
    final b = _row({
      'quotation_more_information_id': '410', 'quotation_id': '600', 'bid_id': '9', 'short_text': 'นาฬิกา',
      'quotation_type_code': 'AS01', 'bid_amount': '550', 'current_price': '550', 'star_price': '500',
      'minimum_increase': '50', 'auction_end_date': future,
    });
    expect(b.infoId, '410');
    expect(b.quotationId, '600');
    expect(b.bidId, '9');
    expect(b.title, 'นาฬิกา');
    expect(b.type, AuctionType.priceUp);
    expect(b.myBid, 550);
    expect(b.currentPrice, 550);
    expect(b.startingPrice, 500);
    expect(b.minimumIncrease, 50);
    expect(b.status, MyBidStatus.winning);
    expect(b.hasEndedAt(), isFalse);
  });

  test('toMap() ได้ Map เดิม การ์ดที่ยังไม่ย้ายใช้ต่อได้', () {
    final raw = {'quotation_more_information_id': '410', 'bid_amount': '100', 'auction_end_date': future};
    final map = UserBidHistoryService.convertBidHistoryToAppFormat([raw]).single;
    expect(BidRecord.fromApp(map).toMap(), map);
  });

  test('สถานะ: รหัส → ข้อความไทย · รหัสแปลกเป็นไม่ทราบสถานะ', () {
    expect(MyBidStatus.fromCode('outbid').label, 'ถูกแซง');
    expect(MyBidStatus.fromCode('won').label, 'ชนะการประมูล');
    expect(MyBidStatus.fromCode('x'), MyBidStatus.unknown);
    expect(_row({'quotation_type_code': 'AS01', 'bid_amount': '400', 'current_price': '500', 'auction_end_date': past}).status,
        MyBidStatus.lost);
  });

  test('ปิดแล้วหรือยังใช้เวลาเซิร์ฟเวอร์', () {
    final soon = DateTime.now().add(const Duration(minutes: 30)).toIso8601String();
    final b = _row({'auction_end_date': soon});
    expect(b.hasEndedAt(), isFalse);
    ServerClock.offset = const Duration(hours: 1); // นาฬิกาเครื่องช้าไป 1 ชม.
    expect(b.hasEndedAt(), isTrue);
    expect(_row({}).hasEndedAt(), isFalse);
  });

  test('ราคาที่ดีที่สุดต่อประมูล: AS01 สูงสุด · AS02 ต่ำสุด (เดิมเลือกสูงสุดเสมอ)', () {
    final rows = UserBidHistoryService.toBidRecords([
      {'quotation_id': 'A', 'quotation_type_code': 'AS01', 'bid_amount': '100', 'bid_id': '1'},
      {'quotation_id': 'A', 'quotation_type_code': 'AS01', 'bid_amount': '300', 'bid_id': '2'},
      {'quotation_id': 'A', 'quotation_type_code': 'AS01', 'bid_amount': '200', 'bid_id': '3'},
      {'quotation_id': 'B', 'quotation_type_code': 'AS02', 'bid_amount': '900', 'bid_id': '4'},
      {'quotation_id': 'B', 'quotation_type_code': 'AS02', 'bid_amount': '700', 'bid_id': '5'},
      {'quotation_id': 'B', 'quotation_type_code': 'AS02', 'bid_amount': '800', 'bid_id': '6'},
    ]);
    final best = BidRecord.bestPerAuction(rows);
    expect(best.map((b) => b.bidId), ['2', '5']);
  });

  test('ข้อมูลว่างไม่พัง', () {
    final b = BidRecord.fromApp(const {});
    expect(b.myBid, 0);
    expect(b.status, MyBidStatus.unknown);
    expect(b.image, 'assets/images/noimage.jpg');
    expect(b.type, AuctionType.unknown);
  });
}
