import 'package:e_auction/core/app_log.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late List<String> printed;
  late List<String> reported;

  setUp(() {
    printed = [];
    reported = [];
    AppLog.printer = printed.add;
    AppLog.printEnabled = true;
    AppLog.errorReporter = (error, stack, reason) => reported.add(reason);
  });

  tearDown(() {
    AppLog.printEnabled = false;
    AppLog.errorReporter = null;
  });

  group('ปิดบังเบอร์โทร', () {
    test('เบอร์ 10 หลักเหลือ 4 ตัวท้าย', () {
      expect(AppLog.mask('โทร 0812345678 ได้'), 'โทร ******5678 ได้');
    });

    test('เบอร์ +66 และเบอร์ 9 หลักที่ ERP ส่งมา', () {
      expect(AppLog.mask('+66812345678'), '********5678');
      expect(AppLog.mask('805400699'), '*****0699');
    });

    test('ไม่แตะตัวเลขอื่น เช่น id ราคา และวันที่', () {
      const text = 'id=123 ราคา 15000 วันที่ 2026-11-19';
      expect(AppLog.mask(text), text);
    });
  });

  test('พิมพ์พร้อมระดับและปิดบังเบอร์', () {
    AppLog.i('login 0812345678');
    expect(printed, ['[I] login ******5678']);
  });

  test('ปิดการพิมพ์แล้วไม่พิมพ์อะไรเลย (เหมือน release)', () {
    AppLog.printEnabled = false;
    AppLog.d('x');
    AppLog.w('y');
    expect(printed, isEmpty);
  });

  test('error ส่งไปรายงานแม้ปิดการพิมพ์ และปิดบังเบอร์ในเหตุผล', () {
    AppLog.printEnabled = false;
    AppLog.e('เสนอราคาไม่สำเร็จ 0812345678', Exception('timeout'));
    expect(printed, isEmpty);
    expect(reported, ['เสนอราคาไม่สำเร็จ ******5678']);
  });

  test('ระบบรายงานพังต้องไม่ทำให้แอปพัง', () {
    AppLog.errorReporter = (_, __, ___) => throw StateError('boom');
    expect(() => AppLog.e('x'), returnsNormally);
  });
}
