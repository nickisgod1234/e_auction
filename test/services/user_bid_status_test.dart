// T13: สถานะในประมูลของฉัน (เดิมคืน active ทุกแถว) และเวลาที่เหลือ (เดิม 'เหลือ 2:30:45' ตายตัว)
import 'package:e_auction/services/user_bid_history_service.dart';
import 'package:flutter_test/flutter_test.dart';

Map<String, dynamic> row(Map<String, dynamic> m) =>
    UserBidHistoryService.convertBidHistoryToAppFormat([m]).single;

void main() {
  final future = DateTime.now().add(const Duration(days: 2)).toIso8601String();
  final past = DateTime.now().subtract(const Duration(days: 1)).toIso8601String();

  test('AS01 ราคาของฉันเท่าราคานำ = กำลังชนะ · ต่ำกว่า = ถูกแซง', () {
    expect(row({'quotation_type_code': 'AS01', 'bid_amount': '500', 'current_price': '500', 'auction_end_date': future})['status'], 'winning');
    expect(row({'quotation_type_code': 'AS01', 'bid_amount': '400', 'current_price': '500', 'auction_end_date': future})['status'], 'outbid');
  });

  test('AS02 ประมูลย้อนกลับ ต่ำสุดนำ', () {
    expect(row({'quotation_type_code': 'AS02', 'bid_amount': '300', 'current_price': '300', 'auction_end_date': future})['status'], 'winning');
    expect(row({'quotation_type_code': 'AS02', 'bid_amount': '350', 'current_price': '300', 'auction_end_date': future})['status'], 'outbid');
  });

  test('ปิดแล้ว: นำอยู่ = ชนะ · ไม่นำ = ไม่ชนะ', () {
    expect(row({'quotation_type_code': 'AS01', 'bid_amount': '500', 'current_price': '500', 'auction_end_date': past})['status'], 'won');
    expect(row({'quotation_type_code': 'AS01', 'bid_amount': '400', 'current_price': '500', 'auction_end_date': past})['status'], 'lost');
  });

  test('cm-api ส่ง is_leading / won มา ใช้ค่าจากเซิร์ฟเวอร์', () {
    expect(row({'quotation_type_code': 'AS01', 'bid_amount': 100, 'current_price': 500, 'is_leading': true, 'auction_end_date': future})['status'], 'winning');
    expect(row({'quotation_type_code': 'AS01', 'bid_amount': 500, 'current_price': 500, 'is_leading': false, 'auction_end_date': future})['status'], 'outbid');
    expect(row({'quotation_type_code': 'AS01', 'won': true, 'auction_end_date': past})['status'], 'won');
  });

  test('AS03 จองตามจำนวน และข้อมูลราคาไม่ครบ = กำลังประมูล', () {
    expect(row({'quotation_type_code': 'AS03', 'bid_amount': '100', 'current_price': '100', 'auction_end_date': future})['status'], 'active');
    expect(row({'quotation_type_code': 'AS01', 'auction_end_date': future})['status'], 'active');
  });

  test('เวลาที่เหลือคำนวณจากวันปิดจริง', () {
    expect(row({'auction_end_date': future})['timeRemaining'], startsWith('เหลือ'));
    expect(row({'auction_end_date': future})['timeRemaining'], isNot('เหลือ 2:30:45'));
    expect(row({'auction_end_date': past})['timeRemaining'], 'สิ้นสุดแล้ว');
    expect(row({})['timeRemaining'], 'ไม่ระบุเวลา');
  });
}
