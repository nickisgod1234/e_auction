// test ของ login ทางเดิม (HR-API-morket) ใช้ตอนไม่ได้ตั้ง CM_API_BASE (build สโตร์ระหว่างที่ cm-api ยังไม่ขึ้นเซิร์ฟเวอร์)
// ลบไฟล์นี้พร้อมทางเดิมเมื่อ cm-api ขึ้นเซิร์ฟเวอร์จริง · เดิมคือ flow test ขั้น 2 ก่อนย้าย (รหัสกล่องตามส่วน chg-2 ในแผนภาพ)
// รหัสกล่องตรงกับ flow ขั้น 2 ในแผนภาพ: A B H1 X1 C D1 E X2 R1 R2 S O V F Z
// backend ปลอมตอบแทน HR-API-morket (check_phone / request_otp / verify_otp)

import 'package:e_auction/main.dart';
import 'package:e_auction/views/first_page/home_screen.dart';
import 'package:e_auction/views/first_page/request_otp_page/request_otp_login.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../flows/fakes.dart';
import '../flows/flow_harness.dart';

const _phone = '0812345678';

/// เปิดหน้า login แบบที่ main.dart เปิด
Future<void> _openLogin(WidgetTester tester, FakeBackend backend) async {
  await backend.run(() async {
    await tester.pumpWidget(
        MaterialApp(navigatorKey: navigatorKey, home: RequestOtpLoginPage()));
  });
  await settle(tester);
}

/// กด "ล็อกอินด้วยเบอร์โทร" กรอกเบอร์ แล้วกด "ตกลง"
Future<void> _submitPhone(WidgetTester tester, FakeBackend backend, String phone) async {
  await backend.run(() async {
    await tester.tap(find.text('ล็อกอินด้วยเบอร์โทร'));
    await settle(tester);
    await tester.enterText(find.byType(TextField).first, phone);
    await tester.tap(find.text('ตกลง'));
    await settle(tester);
  });
}

/// กรอก OTP 5 ช่องในป๊อปอัป แล้วกด ยืนยันรหัส
Future<void> _enterOtp(WidgetTester tester, FakeBackend backend, String code) async {
  await backend.run(() async {
    final boxes = find.descendant(of: find.byType(Dialog), matching: find.byType(TextField));
    for (var i = 0; i < code.length; i++) {
      await tester.enterText(boxes.at(i), code[i]);
      await tester.pump();
    }
    await tester.tap(find.text('ยืนยันรหัส'));
    await settle(tester);
  });
}

FakeBackend _memberBackend({bool verifyOk = true}) => FakeBackend()
  ..routes['check_phone.php'] = {
    'success': true,
    'data': {'status': 'exists', 'id': 4321, 'phone_number': _phone, 'name': 'สมาชิกเดิม'},
  }
  ..routes['request_otp.php'] = {'success': true, 'refno': 'AB12', 'token': 'otp-token'}
  ..routes['verify_otp.php'] =
      verifyOk ? {'success': true, 'id': 4321} : {'success': false, 'message': 'รหัสไม่ถูกต้อง'};

void main() {
  setUp(() {
    PackageInfo.setMockInitialValues(
      appName: 'e_auction',
      packageName: 'com.cloudmate.th.e_auction',
      version: '1.1.1',
      buildNumber: '24',
      buildSignature: '',
    );
    useFakePermission(AuthorizationStatus.authorized);
  });

  flowTest(2, 'P0', 'เคย login ไว้ → เข้าหน้าแรกทันที ไม่ถามเซิร์ฟเวอร์', (tester, path) async {
    seedLoggedInUser();
    final backend = FakeBackend();

    await path.step('A', 'เปิดหน้า login', () async {
      await _openLogin(tester, backend);
    });
    await path.step('B', 'เจอเบอร์ + token_otp + id ในเครื่อง', () async {
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getString('token_otp'), isNotNull);
    });
    await path.step('H1', 'เข้าหน้าแรกทันที โดยไม่เรียกเซิร์ฟเวอร์ตรวจบัญชี', () async {
      expect(find.byType(HomeScreen), findsOneWidget);
      expect(backend.calls.where((c) => c.contains('login_phone_auction')), isEmpty);
    }, note: '⚠1 บัญชีที่ถูกลบหลัง login ยังเข้าได้');
  });

  flowTest(2, 'P1', 'ในเครื่องจำว่าบัญชีถูกลบ → ล้างข้อมูลและแจ้ง', (tester, path) async {
    seedLoggedInUser({'isdelete': 'true'});
    final backend = FakeBackend();

    await path.step('A', 'เปิดหน้า login', () async {
      await _openLogin(tester, backend);
    });
    await path.step('B', 'เจอ isdelete = true ในเครื่อง', () async {});
    await path.step('X1', 'ล้างข้อมูลในเครื่อง แจ้งว่าบัญชีถูกลบ อยู่หน้า login', () async {
      expect(find.text('บัญชีนี้ถูกลบแล้ว กรุณาติดต่อผู้ดูแลระบบ'), findsOneWidget);
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getString('token_otp'), isNull);
      expect(find.byType(HomeScreen), findsNothing);
    });
  });

  flowTest(2, 'P2', 'เบอร์ทดสอบ 0001112345 → OTP 12345 ในเครื่อง → หน้าแรก', (tester, path) async {
    SharedPreferences.setMockInitialValues({});
    final backend = FakeBackend();

    await path.step('A', 'เปิดหน้า login', () async {
      await _openLogin(tester, backend);
    });
    await path.step('B', 'ไม่มีข้อมูล login ในเครื่อง อยู่หน้า login', () async {
      expect(find.byType(RequestOtpLoginPage), findsOneWidget);
    });
    await path.step('C', 'กรอกเบอร์ทดสอบแล้วกดตกลง', () async {
      await _submitPhone(tester, backend, '0001112345');
    });
    await path.step('D1', 'บัญชีทดสอบไม่เรียกเซิร์ฟเวอร์ ป๊อปอัป OTP ขึ้นทันที', () async {
      expect(find.text('ยืนยันรหัส'), findsOneWidget);
      expect(backend.calls.where((c) => c.contains('login_phone_auction')), isEmpty);
    }, note: 'ใครรู้เบอร์ก็เข้าได้ (ข้อ S5)');
    await path.step('Z', 'กรอก 12345 แล้วเข้าหน้าแรก', () async {
      await _enterOtp(tester, backend, '12345');
      expect(find.byType(HomeScreen), findsOneWidget);
    });
  });

  flowTest(2, 'P3', 'สมาชิกเดิม → check_phone → ขอ OTP → ยืนยันผ่าน → หน้าแรก', (tester, path) async {
    SharedPreferences.setMockInitialValues({});
    final backend = _memberBackend();

    await path.step('A', 'เปิดหน้า login', () async {
      await _openLogin(tester, backend);
    });
    await path.step('B', 'ไม่มีข้อมูล login ในเครื่อง', () async {});
    await path.step('C', 'กรอกเบอร์ 10 หลักแล้วกดตกลง', () async {
      await _submitPhone(tester, backend, _phone);
    });
    await path.step('E', 'เรียก check_phone.php', () async {
      expect(backend.calls.any((c) => c.contains('check_phone.php')), isTrue);
    });
    await path.step('S', 'บันทึกผู้ใช้ลงเครื่องก่อนยืนยัน OTP', () async {
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getString('id'), '4321');
    }, note: '⚠2 ถ้ายืนยันไม่ผ่าน ข้อมูลค้างในเครื่อง');
    await path.step('O', 'เรียก request_otp.php ได้เลขอ้างอิง', () async {
      expect(backend.calls.any((c) => c.contains('request_otp.php')), isTrue);
      expect(find.text('ยืนยันรหัส'), findsOneWidget);
    });
    await path.step('V', 'กรอก OTP แล้วเรียก verify_otp.php', () async {
      await _enterOtp(tester, backend, '54321');
      expect(backend.calls.any((c) => c.contains('verify_otp.php')), isTrue);
    });
    await path.step('Z', 'ผ่านแล้วเข้าหน้าแรก', () async {
      expect(find.byType(HomeScreen), findsOneWidget);
    });
  });

  flowTest(2, 'P4', 'ยืนยัน OTP ไม่ผ่าน → แจ้งไม่สำเร็จ', (tester, path) async {
    SharedPreferences.setMockInitialValues({});
    final backend = _memberBackend(verifyOk: false);

    await path.step('A', 'เปิดหน้า login', () async {
      await _openLogin(tester, backend);
    });
    await path.step('C', 'กรอกเบอร์แล้วกดตกลง', () async {
      await _submitPhone(tester, backend, _phone);
    });
    await path.step('E', 'เรียก check_phone.php', () async {});
    await path.step('S', 'บันทึกผู้ใช้ลงเครื่อง', () async {});
    await path.step('O', 'ขอ OTP', () async {});
    await path.step('V', 'กรอก OTP ผิด', () async {
      await _enterOtp(tester, backend, '00000');
    });
    await path.step('F', 'แจ้งยืนยันไม่สำเร็จ ยังอยู่หน้า login', () async {
      // snackbar "ส่ง OTP แล้ว" อาจยังค้างอยู่ ข้อความนี้ต่อคิวหลังมัน จึงรอดูทีละวินาที
      final msg = find.text('ยืนยันไม่สำเร็จ กรุณาลองอีกครั้ง');
      for (var i = 0; i < 6 && msg.evaluate().isEmpty; i++) {
        await tester.pump(const Duration(seconds: 1));
      }
      expect(msg, findsOneWidget);
      expect(find.byType(HomeScreen), findsNothing);
    });
  });

  flowTest(2, 'P5', 'เบอร์ที่ถูกลบ → แจ้งให้ติดต่อผู้ดูแล', (tester, path) async {
    SharedPreferences.setMockInitialValues({});
    final backend = FakeBackend()
      ..routes['check_phone.php'] = {
        'success': true,
        'data': {'status': 'deleted'},
      };

    await path.step('A', 'เปิดหน้า login', () async {
      await _openLogin(tester, backend);
    });
    await path.step('C', 'กรอกเบอร์แล้วกดตกลง', () async {
      await _submitPhone(tester, backend, _phone);
    });
    await path.step('E', 'check_phone.php ตอบว่าถูกลบ', () async {});
    await path.step('X2', 'แจ้งให้ติดต่อผู้ดูแล ไม่ขอ OTP', () async {
      expect(find.text('เบอร์นี้ถูกลบไปแล้ว กรุณาติดต่อผู้ดูแลระบบ'), findsOneWidget);
      expect(backend.calls.any((c) => c.contains('request_otp.php')), isFalse);
    });
  });

  flowTest(2, 'P6', 'เบอร์ใหม่ → ถามลงทะเบียน → OTP ลงทะเบียน → หน้าแรก', (tester, path) async {
    SharedPreferences.setMockInitialValues({});
    final backend = FakeBackend()
      ..routes['check_phone.php'] = {
        'success': true,
        'data': {'status': 'not_found'},
      }
      ..routes['request_otp.php'] = {'success': true, 'refno': 'NEW1', 'token': 'otp-token'}
      ..routes['verify_otp.php'] = {'success': true, 'id': 9001, 'phone_number': _phone};

    await path.step('A', 'เปิดหน้า login', () async {
      await _openLogin(tester, backend);
    });
    await path.step('C', 'กรอกเบอร์ใหม่แล้วกดตกลง', () async {
      await _submitPhone(tester, backend, _phone);
    });
    await path.step('E', 'check_phone.php ตอบว่าไม่พบ', () async {});
    await path.step('R1', 'ถามว่าจะลงทะเบียนไหม', () async {
      expect(find.text('ไม่พบเบอร์โทรในระบบ'), findsOneWidget);
    });
    await path.step('R2', 'กดตกลงแล้วขอ OTP ลงทะเบียน', () async {
      await backend.run(() async {
        await tester.tap(find.text('ตกลง').last);
        await settle(tester);
      });
      expect(find.text('ยืนยันการลงทะเบียน'), findsOneWidget);
    });
    await path.step('V', 'กรอก OTP แล้วยืนยัน', () async {
      await backend.run(() async {
        await tester.enterText(
            find.descendant(of: find.byType(AlertDialog), matching: find.byType(TextField)), '11111');
        await tester.tap(find.text('ยืนยัน'));
        await settle(tester);
      });
    });
    await path.step('Z', 'ลงทะเบียนสำเร็จ เข้าหน้าแรก', () async {
      expect(find.byType(HomeScreen), findsOneWidget);
    });
  });
}
