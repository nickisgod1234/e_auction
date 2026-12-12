// T5: ผู้ชนะ · รวมคีย์ชื่อผู้ชนะหลายแบบเป็นช่องเดียว · ราคา · เบอร์ปิดบัง · ปิดแล้วหรือยัง
import 'package:e_auction/core/server_clock.dart';
import 'package:e_auction/models/winner.dart';
import 'package:e_auction/services/winner_service.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  tearDown(() => ServerClock.offset = Duration.zero);

  test('แปลงข้อมูลผู้ชนะดิบ: ชื่อจากชื่อ+นามสกุล ราคาที่ชนะ', () {
    final w = WinnerService.toWinners([
      {
        'quotation_more_information_id': '410', 'short_text': 'นาฬิกา', 'winning_amount': '1500',
        'winner_firstname': 'สมชาย', 'winner_lastname': 'ใจดี', 'winner_phone': '0812345678',
        'winner_bidder_id': '17', 'auction_end_time': '2026-11-23T10:00:00+07:00',
      }
    ]).single;
    expect(w.id, '410');
    expect(w.title, 'นาฬิกา');
    expect(w.winnerName, 'สมชาย ใจดี');
    expect(w.winnerBidderId, '17');
    expect(w.finalPrice, 1500);
    expect(w.maskedPhone, '081234 xxxx');
    expect(w.endAt, DateTime.parse('2026-11-23T10:00:00+07:00'));
  });

  test('ชื่อผู้ชนะ: winner → winnerName → winner_name → ชื่อ+นามสกุล → winnerBidderName', () {
    expect(Winner.fromApp({'winner': 'ก', 'winnerName': 'ข'}).winnerName, 'ก');
    expect(Winner.fromApp({'winnerName': 'ข', 'winner_name': 'ค'}).winnerName, 'ข');
    expect(Winner.fromApp({'winner_name': 'ค'}).winnerName, 'ค');
    expect(Winner.fromApp({'winner_firstname': 'ง', 'winner_lastname': ''}).winnerName, 'ง');
    expect(Winner.fromApp({'winnerBidderName': 'จ'}).winnerName, 'จ');
    expect(Winner.fromApp({'winner': '  '}).winnerName, '');
  });

  test('ราคา: ไล่คีย์ตามลำดับเดิม ไม่มีเลย = null', () {
    expect(Winner.fromApp({'finalPrice': 900.0}).finalPrice, 900);
    expect(Winner.fromApp({'winner_price': '700'}).finalPrice, 700);
    expect(Winner.fromApp({'currentPrice': 1, 'finalPrice': 2}).finalPrice, 1);
    expect(Winner.fromApp(const {}).finalPrice, isNull);
  });

  test('เบอร์สั้นกว่า 4 ตัวไม่ปิดบัง · ไม่มีเบอร์ = ว่าง', () {
    expect(Winner.fromApp({'winnerPhone': '123'}).maskedPhone, '123');
    expect(Winner.fromApp(const {}).maskedPhone, '');
  });

  test('ปิดแล้วหรือยังใช้เวลาเซิร์ฟเวอร์', () {
    final soon = DateTime.now().add(const Duration(minutes: 30)).toIso8601String();
    final w = Winner.fromApp({'auction_end_date': soon});
    expect(w.hasEndedAt(), isFalse);
    ServerClock.offset = const Duration(hours: 1);
    expect(w.hasEndedAt(), isTrue);
    expect(Winner.fromApp(const {}).hasEndedAt(), isFalse);
  });

  test('วันจบสำหรับแสดงผล', () {
    expect(Winner.fromApp({'completedDate': '2 วันที่แล้ว'}).completedText, '2 วันที่แล้ว');
    expect(Winner.fromApp({'auction_end_date': '2026-11-23', 'completedDate': 'x'}).completedText, '2026-11-23');
    expect(Winner.fromApp(const {}).completedText, '');
  });
}
