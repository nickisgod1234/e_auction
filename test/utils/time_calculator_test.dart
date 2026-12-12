// ข้อความเวลาที่เหลือ: เว้นวรรคระหว่างตัวเลขกับหน่วย (รายงานไล่ใช้แอป 2 ธ.ค. 2026 ข้อ 13)
import 'package:e_auction/core/server_clock.dart';
import 'package:e_auction/utils/time_calculator.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  setUp(() => ServerClock.offset = Duration.zero);

  test('เหลือมากกว่า 1 วัน: "เหลือ 1 วัน 11 ชม. 57 นาที"', () {
    final now = DateTime.now();
    final end = now.add(const Duration(days: 1, hours: 11, minutes: 57, seconds: 30));
    final text = TimeCalculator.calculateTimeRemaining(
        startDate: now.subtract(const Duration(hours: 1)), endDate: end, status: 'current');
    expect(text, 'เหลือ 1 วัน 11 ชม. 57 นาที');
  });

  test('เหลือไม่ถึงชั่วโมง: นาทีกับวินาทีเว้นวรรค', () {
    final now = DateTime.now();
    final end = now.add(const Duration(minutes: 5, seconds: 10, milliseconds: 500));
    final text = TimeCalculator.calculateTimeRemaining(
        startDate: now.subtract(const Duration(hours: 1)), endDate: end, status: 'current');
    expect(text, 'เหลือ 5 นาที 10 วินาที');
  });
}
