// flow test ขั้น 2: Login ด้วยเบอร์ + PIN (OTP เฉพาะสมัคร / ลืม PIN) ผ่าน cm-api
// รหัสกล่องตรงกับ flow ขั้น 2 ในแผนภาพ: A T BIO ME HP SP H1 X1 X2 OFF C PL PF PK OC O OW V F RN XD S NP NE NR Z CP LO
// PIN ในไฟล์นี้เป็นเลขสมมติของ backend ปลอม ไม่ใช่ PIN ของบัญชีจริง
// backend ปลอมตอบแทน cm-api (รูปแบบ ok/data/error) · token เก็บใน TokenStore ปลอม

import 'dart:convert';
import 'dart:io';

import 'package:e_auction/views/first_page/setting_page/profile_avatar_card.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:image_picker/image_picker.dart';
import 'package:e_auction/core/api_client.dart';
import 'package:e_auction/core/biometric_lock.dart';
import 'package:e_auction/core/cm_api.dart';
import 'package:e_auction/core/token_store.dart';
import 'package:e_auction/main.dart';
import 'package:e_auction/services/auth_service/cm_auth_service.dart';
import 'package:e_auction/views/first_page/home_screen.dart';
import 'package:e_auction/views/first_page/request_otp_page/pin_login_page.dart';
import 'package:e_auction/views/first_page/request_otp_page/pin_widgets.dart';
import 'package:e_auction/views/first_page/request_otp_page/set_pin_page.dart';
import 'package:e_auction/views/first_page/request_otp_page/email_pin_reset_page.dart';
import 'package:e_auction/views/first_page/setting_page/email_settings_page.dart';
import 'package:e_auction/views/first_page/request_otp_page/request_otp_login.dart';
import 'package:e_auction/views/first_page/setting_page/setting_page.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fakes.dart';
import 'flow_harness.dart';

const _phone = '0812345678';
const _otpRequest = '/core/auth/otp/request';
const _otpVerify = '/core/auth/otp/verify';
const _me = '/biddee/me';
const _pinLogin = '/core/auth/pin/login';
const _pinSet = '/core/auth/pin/set';
const _fakePin = '908172'; // PIN สมมติ

Map<String, dynamic> _account({int customerId = 4321}) => {
      'id': 7,
      'customer_id': customerId,
      'phone': _phone,
      'display_name': 'สมาชิกทดสอบ',
      'role': 'customer',
      'is_admin': false,
      'status': 'active',
      'profile_complete': true,
    };

Map<String, dynamic> _ok(Object? data) => {'ok': true, 'data': data};
FakeReply _err(int status, String code, String message,
        {Map<String, dynamic>? details, Map<String, String> headers = const {}}) =>
    FakeReply(status, {
      'ok': false,
      'error': {'code': code, 'message': message, if (details != null) 'details': details},
    }, headers: headers);

late MemoryTokenStore _tokens;
late FakeBiometricLock _bio;

FakeBackend _backend(Map<String, Object> routes) {
  final backend = FakeBackend()..routes.addAll(routes);
  ApiClient.instance = ApiClient(client: backend.client());
  return backend;
}

Future<void> _openLogin(WidgetTester tester, FakeBackend backend) async {
  await backend.run(() async {
    await tester.pumpWidget(MaterialApp(navigatorKey: navigatorKey, home: loginEntryPage()));
  });
  await settle(tester);
}

/// หน้าเบอร์ + PIN → กด "สมัคร / เข้าด้วย OTP" (หรือ "ลืม PIN") → กรอกเบอร์ → ขอรหัส OTP (OC)
Future<void> _submitPhone(WidgetTester tester, FakeBackend backend, String phone,
    {String link = 'สมัคร / เข้าด้วย OTP'}) async {
  await backend.run(() async {
    await tester.tap(find.text(link));
    await settle(tester);
    await tester.enterText(find.byType(TextField).first, phone);
    await tester.tap(find.text('ขอรหัส OTP'));
    await settle(tester);
  });
}

Finder _field(Type type) => find.descendant(of: find.byType(type), matching: find.byType(TextField));

/// หน้าเบอร์ + PIN: กรอกเบอร์และ PIN แล้วกดเข้าสู่ระบบ (C)
Future<void> _loginPin(WidgetTester tester, FakeBackend backend, String phone, String pin) async {
  await backend.run(() async {
    await tester.enterText(_field(PhoneTextField), phone);
    await tester.enterText(_field(PinTextField), pin);
    await tester.tap(find.widgetWithText(ElevatedButton, 'เข้าสู่ระบบ'));
    await settle(tester);
  });
}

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

/// หน้าตั้ง PIN: กรอก 2 ช่องแล้วกดบันทึก
Future<void> _setPin(WidgetTester tester, FakeBackend backend, String pin, String confirm) async {
  await backend.run(() async {
    final boxes = _field(PinTextField);
    await tester.enterText(boxes.at(0), pin);
    await tester.enterText(boxes.at(1), confirm);
    await tester.tap(find.widgetWithText(ElevatedButton, 'บันทึก PIN'));
    await settle(tester);
  });
}

/// snackbar ต่อคิวกัน จึงรอดูทีละวินาทีจนเจอข้อความ
Future<void> _expectSnack(WidgetTester tester, String text) async {
  final f = find.textContaining(text);
  for (var i = 0; i < 8 && f.evaluate().isEmpty; i++) {
    await tester.pump(const Duration(seconds: 1));
  }
  expect(f, findsWidgets);
}

bool _called(FakeBackend b, String path) => b.calls.any((c) => c.contains(path));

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
    CmApi.baseUrl = 'http://cm.test/api/v1';
    _tokens = MemoryTokenStore();
    TokenStore.instance = _tokens;
    PinLoginPage.pinPromptShown = false; // แต่ละ test = เปิดแอปรอบใหม่
    // ค่าเริ่มต้น: เครื่องไม่มี Face ID / ลายนิ้วมือ (ไม่มีป๊อปอัปชวนเปิด) test ของ BIO ค่อยเปิดเอง
    _bio = FakeBiometricLock(available: false);
    BiometricLock.instance = _bio;
  });

  tearDown(() {
    CmApi.baseUrl = const String.fromEnvironment('CM_API_BASE');
    ApiClient.instance = ApiClient();
  });

  /// ผู้ใช้ที่ login ไว้แล้ว: มี token และข้อมูลในเครื่อง
  void seedToken() {
    _tokens.token = 'T-saved';
    seedLoggedInUser({'token_otp': 'cm-api', 'id': '4321'});
  }

  flowTest(2, 'P0', 'login ค้างไว้ → ถามเซิร์ฟเวอร์ → เข้าหน้าแรก', (tester, path) async {
    seedToken();
    final backend = _backend({_me: _ok(_account(customerId: 5555))});

    await path.step('A', 'เปิดหน้า login', () async {
      await _openLogin(tester, backend);
    });
    await path.step('T', 'เจอ token ใน secure storage', () async {
      expect(_tokens.token, 'T-saved');
    });
    await path.step('ME', 'ถาม GET /biddee/me ทุกครั้งที่เปิด', () async {
      expect(_called(backend, _me), isTrue);
    });
    await path.step('H1', 'อัปเดตข้อมูลในเครื่องจากเซิร์ฟเวอร์ แล้วเข้าหน้าแรก', () async {
      expect(find.byType(HomeScreen), findsOneWidget);
      expect((await SharedPreferences.getInstance()).getString('id'), '5555');
    });
  });

  flowTest(2, 'P1', 'token หมดอายุ/ถูกเพิกถอน → ล้างข้อมูล อยู่หน้า login', (tester, path) async {
    seedToken();
    final backend = _backend({_me: _err(401, 'UNAUTHENTICATED', 'กรุณาเข้าสู่ระบบใหม่')});

    await path.step('A', 'เปิดหน้า login', () async {
      await _openLogin(tester, backend);
    });
    await path.step('T', 'เจอ token', () async {});
    await path.step('ME', 'เซิร์ฟเวอร์ตอบ 401', () async {
      expect(_called(backend, _me), isTrue);
    });
    await path.step('X1', 'ล้าง token และข้อมูลผู้ใช้ ยังอยู่หน้า login', () async {
      expect(_tokens.token, isNull);
      expect((await SharedPreferences.getInstance()).getString('id'), isNull);
      expect(find.byType(HomeScreen), findsNothing);
      expect(find.byType(PinLoginPage), findsOneWidget);
    });
  });

  flowTest(2, 'P2', 'บัญชีถูกลบหลัง login → ล้างข้อมูล แจ้งข้อความจากเซิร์ฟเวอร์', (tester, path) async {
    seedToken();
    final backend =
        _backend({_me: _err(403, 'ACCOUNT_DELETED', 'บัญชีนี้ถูกลบแล้ว กรุณาติดต่อผู้ดูแลระบบ')});

    await path.step('A', 'เปิดหน้า login', () async {
      await _openLogin(tester, backend);
    });
    await path.step('T', 'เจอ token', () async {});
    await path.step('ME', 'เซิร์ฟเวอร์ตอบ 403 ACCOUNT_DELETED', () async {});
    await path.step('X2', 'ล้างข้อมูล แจ้งข้อความ ไม่เข้าหน้าแรก', () async {
      await _expectSnack(tester, 'บัญชีนี้ถูกลบแล้ว');
      expect(_tokens.token, isNull);
      expect(find.byType(HomeScreen), findsNothing);
    }, note: 'แก้ ⚠1 ของ flow เดิม');
  });

  flowTest(2, 'P3', 'เน็ตไม่ได้ตอนเปิดแอป → เข้าหน้าแรกด้วยข้อมูลเดิม', (tester, path) async {
    seedToken();
    final backend = _backend({_me: const FakeReply.offline()});

    await path.step('A', 'เปิดหน้า login', () async {
      await _openLogin(tester, backend);
    });
    await path.step('T', 'เจอ token', () async {});
    await path.step('ME', 'ถามเซิร์ฟเวอร์แล้วต่อไม่ได้', () async {});
    await path.step('OFF', 'เข้าหน้าแรกด้วยข้อมูลเดิม token ยังอยู่', () async {
      expect(find.byType(HomeScreen), findsOneWidget);
      expect(_tokens.token, 'T-saved');
    });
  });

  flowTest(2, 'P4', 'ยังไม่ login → ขอ OTP → ยืนยันผ่าน → เก็บ token → หน้าแรก', (tester, path) async {
    SharedPreferences.setMockInitialValues({});
    final backend = _backend({
      _otpRequest: _ok({'ref': 'AB12', 'expires_in': 300, 'resend_in': 60, 'length': 5}),
      _otpVerify: _ok({'token': 'T-new', 'is_new': false, 'account': _account()}),
    });

    await path.step('A', 'เปิดหน้า login', () async {
      await _openLogin(tester, backend);
    });
    await path.step('T', 'ไม่มี token อยู่หน้าเบอร์ + PIN', () async {
      expect(find.byType(PinLoginPage), findsOneWidget);
      expect(_called(backend, _me), isFalse);
    });
    await path.step('OC', 'กด "สมัคร / เข้าด้วย OTP" กรอกเบอร์ 10 หลักแล้วกดขอรหัส', () async {
      await _submitPhone(tester, backend, _phone);
    });
    await path.step('O', 'ขอ OTP ที่ cm-api โดยไม่เช็คเบอร์ก่อน', () async {
      expect(_called(backend, _otpRequest), isTrue);
      expect(_called(backend, 'check_phone'), isFalse);
      expect((await SharedPreferences.getInstance()).getString('id'), isNull,
          reason: 'ยังไม่ยืนยัน ห้ามบันทึกผู้ใช้ (แก้ ⚠2)');
    });
    await path.step('V', 'ป๊อปอัป OTP 5 หลัก กรอกแล้วยืนยัน', () async {
      expect(find.text('ยืนยันรหัส'), findsOneWidget);
      await _enterOtp(tester, backend, '12345');
      expect(_called(backend, _otpVerify), isTrue);
    });
    await path.step('S', 'เก็บ token ใน secure storage และข้อมูลผู้ใช้ด้วยคีย์เดิม', () async {
      expect(_tokens.token, 'T-new');
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getString('id'), '4321');
      expect(prefs.getString('token_otp'), 'cm-api');
    });
    await path.step('Z', 'เข้าหน้าแรก', () async {
      expect(find.byType(HomeScreen), findsOneWidget);
    });
  });

  flowTest(2, 'P5', 'ขอ OTP ถี่เกิน → แจ้งให้รอ', (tester, path) async {
    SharedPreferences.setMockInitialValues({});
    final backend = _backend({
      _otpRequest: _err(429, 'TOO_MANY_REQUESTS', 'ขอรหัสถี่เกินไป', headers: {'retry-after': '45'}),
    });

    await path.step('A', 'เปิดหน้า login', () async {
      await _openLogin(tester, backend);
    });
    await path.step('OC', 'ไปทาง OTP กรอกเบอร์แล้วกดขอรหัส', () async {
      await _submitPhone(tester, backend, _phone);
    });
    await path.step('O', 'ขอ OTP', () async {
      expect(_called(backend, _otpRequest), isTrue);
    });
    await path.step('OW', 'แจ้งข้อความจากเซิร์ฟเวอร์และวินาทีที่ต้องรอ ไม่เปิดช่องกรอกรหัส', () async {
      await _expectSnack(tester, 'ลองใหม่ได้ใน 45 วินาที');
      expect(find.text('ยืนยันรหัส'), findsNothing);
    });
  });

  Map<String, Object> otpThen(FakeReply verify) => {
        _otpRequest: _ok({'ref': 'AB12', 'resend_in': 60, 'length': 5}),
        _otpVerify: verify,
      };

  flowTest(2, 'P6', 'รหัสผิด → แจ้งจำนวนครั้งที่เหลือ เปิดช่องกรอกใหม่', (tester, path) async {
    SharedPreferences.setMockInitialValues({});
    final backend = _backend(otpThen(_err(422, 'OTP_INVALID', 'รหัสไม่ถูกต้อง เหลืออีก 2 ครั้ง',
        details: {'attempts_left': 2})));

    await path.step('A', 'เปิดหน้า login', () async {
      await _openLogin(tester, backend);
    });
    await path.step('OC', 'ไปทาง OTP กรอกเบอร์', () async {
      await _submitPhone(tester, backend, _phone);
    });
    await path.step('O', 'ขอ OTP', () async {});
    await path.step('V', 'กรอกรหัสผิด', () async {
      await _enterOtp(tester, backend, '00000');
    });
    await path.step('F', 'แจ้งรหัสผิดและจำนวนครั้งที่เหลือ ช่องกรอกเปิดให้ใหม่ ไม่เก็บ token', () async {
      await _expectSnack(tester, 'เหลืออีก 2 ครั้ง');
      expect(find.text('ยืนยันรหัส'), findsOneWidget);
      expect(_tokens.token, isNull);
      await tester.pump(const Duration(seconds: 61)); // ให้ตัวนับขอรหัสใหม่ในป๊อปอัปจบก่อนปิด test
    });
  });

  flowTest(2, 'P7', 'รหัสหมดอายุ → ให้ขอรหัสใหม่', (tester, path) async {
    SharedPreferences.setMockInitialValues({});
    final backend = _backend(otpThen(_err(422, 'OTP_EXPIRED', 'รหัสหมดอายุ กรุณาขอรหัสใหม่')));

    await path.step('A', 'เปิดหน้า login', () async {
      await _openLogin(tester, backend);
    });
    await path.step('OC', 'ไปทาง OTP กรอกเบอร์', () async {
      await _submitPhone(tester, backend, _phone);
    });
    await path.step('O', 'ขอ OTP', () async {});
    await path.step('V', 'กรอกรหัส', () async {
      await _enterOtp(tester, backend, '12345');
    });
    await path.step('RN', 'แจ้งให้ขอรหัสใหม่ ป๊อปอัปเปิดอีกครั้งพร้อมปุ่มขอรหัสใหม่ที่กดได้ทันที', () async {
      await _expectSnack(tester, 'รหัสหมดอายุ');
      final before = backend.calls.where((c) => c.contains(_otpRequest)).length;
      await backend.run(() async {
        await tester.tap(find.text('ขอรหัสใหม่'));
        await settle(tester);
      });
      expect(backend.calls.where((c) => c.contains(_otpRequest)).length, before + 1);
      await tester.pump(const Duration(seconds: 61)); // ให้ตัวนับขอรหัสใหม่จบก่อนปิด test
    });
  });

  flowTest(2, 'P8', 'บัญชีถูกลบ/ระงับ → แจ้งให้ติดต่อผู้ดูแล', (tester, path) async {
    SharedPreferences.setMockInitialValues({});
    final backend = _backend(
        otpThen(_err(403, 'ACCOUNT_DELETED', 'บัญชีนี้ถูกลบแล้ว กรุณาติดต่อผู้ดูแลระบบ')));

    await path.step('A', 'เปิดหน้า login', () async {
      await _openLogin(tester, backend);
    });
    await path.step('OC', 'ไปทาง OTP กรอกเบอร์', () async {
      await _submitPhone(tester, backend, _phone);
    });
    await path.step('O', 'ขอ OTP', () async {});
    await path.step('V', 'กรอกรหัส', () async {
      await _enterOtp(tester, backend, '12345');
    });
    await path.step('XD', 'แจ้งข้อความจากเซิร์ฟเวอร์ ไม่เข้าหน้าแรก ไม่เก็บ token', () async {
      await _expectSnack(tester, 'กรุณาติดต่อผู้ดูแลระบบ');
      expect(find.byType(HomeScreen), findsNothing);
      expect(_tokens.token, isNull);
    });
  });

  flowTest(2, 'P9', 'ออกจากระบบจากหน้าตั้งค่า → เพิกถอน token บนเซิร์ฟเวอร์ ล้างข้อมูลผู้ใช้', (tester, path) async {
    seedToken();
    SharedPreferences.setMockInitialValues({
      CmAuthService.lastPhoneKey: _phone,
      'phone_number': _phone,
      'token_otp': 'cm-api',
      'id': '4321',
      'name': 'สมาชิกทดสอบ',
      'userConsent': true,
      'notify_asked_count': 1,
    });
    final backend = _backend({'/core/auth/logout': _ok(null)});

    await path.step('Z', 'login อยู่ เปิดหน้าตั้งค่า', () async {
      await backend.run(() async {
        await tester.pumpWidget(MaterialApp(navigatorKey: navigatorKey, home: SettingPage()));
      });
      await settle(tester);
      // หน้าตั้งค่ายาวกว่าจอ test (มีเมนูอีเมล/รับข่าวสาร) เลื่อนลงไปหาปุ่ม
      await tester.scrollUntilVisible(find.text('ออกจากระบบ'), 200, scrollable: find.byType(Scrollable).first);
      expect(find.text('ออกจากระบบ'), findsOneWidget);
    });
    await path.step('LO', 'กดออกจากระบบ: เรียก POST /core/auth/logout ล้าง token และข้อมูลผู้ใช้ ค่าอื่นของแอปยังอยู่', () async {
      await backend.run(() async {
        await tester.tap(find.text('ออกจากระบบ'));
        await settle(tester);
      });
      expect(_called(backend, '/core/auth/logout'), isTrue);
      expect(_tokens.token, isNull);
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getString('id'), isNull);
      expect(prefs.getInt('notify_asked_count'), 1, reason: 'เดิม prefs.clear() ลบค่าทุกอย่างของแอป');
      expect(find.byType(PinLoginPage), findsOneWidget);
      expect(prefs.getString(CmAuthService.lastPhoneKey), _phone, reason: 'จำเบอร์ล่าสุดไว้ ไม่ลบตอนออกจากระบบ');
    });
  });
  flowTest(2, 'P19', 'ตั้งค่า: เปลี่ยน PIN → PIN เดิมผิดแจ้งครั้งที่เหลือ → ใส่ถูก → กลับหน้าตั้งค่า ยัง login อยู่', (tester, path) async {
    seedToken();
    SharedPreferences.setMockInitialValues({
      CmAuthService.lastPhoneKey: _phone,
      'phone_number': _phone,
      'token_otp': 'cm-api',
      'id': '4321',
      'name': 'สมาชิกทดสอบ',
      'userConsent': true,
      'notify_asked_count': 1,
    });
    final backend = _backend({
      _pinSet: _err(422, 'PIN_INVALID', 'PIN เดิมไม่ถูกต้อง เหลืออีก 4 ครั้ง', details: {'attempts_left': 4}),
    });
    Future<void> fill(String current, String pin, String confirm) async {
      await backend.run(() async {
        final boxes = _field(PinTextField);
        await tester.enterText(boxes.at(0), current);
        await tester.enterText(boxes.at(1), pin);
        await tester.enterText(boxes.at(2), confirm);
        await tester.tap(find.widgetWithText(ElevatedButton, 'บันทึก PIN'));
        await settle(tester);
      });
    }

    await path.step('Z', 'login อยู่ เปิดหน้าตั้งค่า มีเมนูเปลี่ยน PIN', () async {
      await backend.run(() async {
        await tester.pumpWidget(MaterialApp(navigatorKey: navigatorKey, home: SettingPage()));
      });
      await settle(tester);
      expect(find.text('เปลี่ยน PIN'), findsOneWidget);
    });
    await path.step('CP', 'แตะเปลี่ยน PIN: ต้องใส่ PIN เดิม · PIN เดิมผิดแสดงข้อความเซิร์ฟเวอร์ · ใส่ถูกส่ง current_pin แล้วกลับหน้าตั้งค่า', () async {
      await backend.run(() async {
        await tester.tap(find.text('เปลี่ยน PIN'));
        await settle(tester);
      });
      expect(find.byType(SetPinPage), findsOneWidget);
      expect(_field(PinTextField), findsNWidgets(3), reason: 'PIN เดิม + PIN ใหม่ + ยืนยัน');
      await fill('', '135790', '135790');
      expect(find.text('กรุณากรอก PIN เดิม 6 หลัก'), findsOneWidget);
      expect(_called(backend, _pinSet), isFalse, reason: 'ไม่ใส่ PIN เดิม ตรวจในเครื่องก่อน ไม่ส่งคำขอ');

      await fill('111111', '135790', '135790');
      expect(find.text('PIN เดิมไม่ถูกต้อง เหลืออีก 4 ครั้ง'), findsOneWidget);
      expect(find.byType(SetPinPage), findsOneWidget);

      backend.routes[_pinSet] = _ok({'mode': 'change', 'revoked_tokens': 0});
      await fill(_fakePin, '135790', '135790');
      final body = backend.bodies[backend.calls.lastIndexWhere((c) => c.contains(_pinSet))];
      expect(body, contains('"current_pin":"$_fakePin"'));
      expect(body, contains('"pin":"135790"'));
      await _expectSnack(tester, 'เปลี่ยน PIN เรียบร้อย');
      expect(find.byType(SetPinPage), findsNothing);
      expect(find.byType(SettingPage), findsOneWidget);
      expect(_tokens.token, isNotNull, reason: 'เปลี่ยน PIN ไม่ออกจากระบบเครื่องนี้');
      final prefs = await SharedPreferences.getInstance();
      for (final key in prefs.getKeys()) {
        expect(prefs.get(key).toString(), isNot(contains('135790')), reason: 'ห้ามเก็บ PIN ($key)');
      }
    });
  });
  flowTest(2, 'P10', 'เบอร์ + PIN ถูก → เก็บ token → หน้าแรก (ไม่ส่ง SMS)', (tester, path) async {
    SharedPreferences.setMockInitialValues({CmAuthService.lastPhoneKey: _phone});
    final backend = _backend({
      _pinLogin: _ok({'token': 'T-pin', 'is_new': false, 'has_pin': true, 'account': _account()}),
    });

    await path.step('A', 'เปิดแอป', () async {
      await _openLogin(tester, backend);
    });
    await path.step('T', 'ไม่มี token อยู่หน้าเบอร์ + PIN ไม่ถาม /biddee/me', () async {
      expect(find.byType(PinLoginPage), findsOneWidget);
      expect(_called(backend, _me), isFalse);
    });
    await path.step('C', 'กรอกเบอร์ล่าสุดไว้ให้ มีลิงก์ลืม PIN และสมัคร / เข้าด้วย OTP', () async {
      expect(tester.widget<TextField>(_field(PhoneTextField)).controller!.text, _phone);
      expect(find.text('ลืม PIN'), findsOneWidget);
      expect(find.text('สมัคร / เข้าด้วย OTP'), findsOneWidget);
      await _loginPin(tester, backend, _phone, _fakePin);
    });
    await path.step('PL', 'ส่ง POST /core/auth/pin/login ไม่ขอ OTP', () async {
      expect(_called(backend, _pinLogin), isTrue);
      expect(_called(backend, _otpRequest), isFalse);
    });
    await path.step('S', 'เก็บ token และข้อมูลผู้ใช้ ไม่เก็บ PIN ในเครื่อง', () async {
      expect(_tokens.token, 'T-pin');
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getString('id'), '4321');
      for (final key in prefs.getKeys()) {
        expect(prefs.get(key).toString(), isNot(contains(_fakePin)), reason: 'ห้ามเก็บ PIN ($key)');
      }
    });
    await path.step('Z', 'เข้าหน้าแรก', () async {
      expect(find.byType(HomeScreen), findsOneWidget);
    });
  });

  flowTest(2, 'P11', 'PIN ผิด → แจ้งจำนวนครั้งที่เหลือ ชี้ไปลืม PIN / สมัครด้วย OTP', (tester, path) async {
    SharedPreferences.setMockInitialValues({});
    final backend = _backend({
      _pinLogin: _err(422, 'PIN_INVALID', 'เบอร์โทรหรือ PIN ไม่ถูกต้อง (เหลืออีก 4 ครั้ง)',
          details: {'attempts_left': 4}),
    });

    await path.step('A', 'เปิดแอป', () async {
      await _openLogin(tester, backend);
    });
    await path.step('C', 'กรอกเบอร์ + PIN', () async {
      await _loginPin(tester, backend, _phone, _fakePin);
    });
    await path.step('PL', 'ส่ง pin/login', () async {
      expect(_called(backend, _pinLogin), isTrue);
    });
    await path.step('PF', 'แสดงข้อความพร้อมจำนวนครั้งที่เหลือ ล้างช่อง PIN ชี้ไปปุ่มลืม PIN ไม่เก็บ token', () async {
      expect(find.textContaining('เหลืออีก 4 ครั้ง'), findsOneWidget);
      expect(find.textContaining('จำ PIN ไม่ได้'), findsOneWidget);
      expect(tester.widget<TextField>(_field(PinTextField)).controller!.text, isEmpty);
      expect(_tokens.token, isNull);
      expect(find.byType(HomeScreen), findsNothing);
    });
  });

  flowTest(2, 'P12', 'PIN ผิดครบ → ถูกล็อก → นับถอยหลัง ปิดปุ่มเข้าสู่ระบบ มีปุ่มลืม PIN', (tester, path) async {
    SharedPreferences.setMockInitialValues({});
    final backend = _backend({
      _pinLogin: _err(429, 'PIN_LOCKED', 'กรอก PIN ผิดหลายครั้ง กรุณารอ 15 นาที',
          details: {'retry_after': 900}),
    });

    await path.step('A', 'เปิดแอป', () async {
      await _openLogin(tester, backend);
    });
    await path.step('C', 'กรอกเบอร์ + PIN', () async {
      await _loginPin(tester, backend, _phone, _fakePin);
    });
    await path.step('PL', 'ส่ง pin/login', () async {
      expect(_called(backend, _pinLogin), isTrue);
    });
    await path.step('PK', 'แสดงข้อความ นับถอยหลังตาม details.retry_after ปิดปุ่มเข้าสู่ระบบ ปุ่มลืม PIN กดได้', () async {
      expect(find.textContaining('กรุณารอ 15 นาที'), findsOneWidget);
      expect(find.textContaining('ลองใหม่ได้ใน 14:5'), findsOneWidget);
      final button = tester.widget<ElevatedButton>(find.widgetWithText(ElevatedButton, 'เข้าสู่ระบบ'));
      expect(button.onPressed, isNull);
      expect(tester.widget<TextButton>(find.widgetWithText(TextButton, 'ลืม PIN')).onPressed, isNotNull);
      final calls = backend.calls.length;
      await tester.tap(find.widgetWithText(ElevatedButton, 'เข้าสู่ระบบ'), warnIfMissed: false);
      await tester.pump();
      expect(backend.calls.length, calls, reason: 'ระหว่างล็อกห้ามส่งคำขอ');
    });
    await tester.pumpWidget(const SizedBox()); // ปิดตัวนับถอยหลัง
  });

  flowTest(2, 'P12b', 'เบอร์ + PIN ถูกแต่บัญชีถูกระงับ → แจ้งข้อความ ไม่เข้าหน้าแรก', (tester, path) async {
    SharedPreferences.setMockInitialValues({});
    final backend =
        _backend({_pinLogin: _err(403, 'ACCOUNT_SUSPENDED', 'บัญชีถูกระงับ กรุณาติดต่อผู้ดูแลระบบ')});

    await path.step('A', 'เปิดแอป', () async {
      await _openLogin(tester, backend);
    });
    await path.step('C', 'กรอกเบอร์ + PIN', () async {
      await _loginPin(tester, backend, _phone, _fakePin);
    });
    await path.step('PL', 'ส่ง pin/login', () async {
      expect(_called(backend, _pinLogin), isTrue);
    });
    await path.step('XD', 'แจ้งข้อความจากเซิร์ฟเวอร์ ไม่เข้าหน้าแรก ไม่เก็บ token', () async {
      expect(find.textContaining('บัญชีถูกระงับ'), findsOneWidget);
      expect(find.byType(HomeScreen), findsNothing);
      expect(_tokens.token, isNull);
    });
  });

  flowTest(2, 'P13', 'สมัครด้วย OTP → บัญชียังไม่มี PIN → ตั้ง PIN (PIN ง่ายถูกปฏิเสธ) → หน้าแรก', (tester, path) async {
    SharedPreferences.setMockInitialValues({});
    final backend = _backend({
      _otpRequest: _ok({'ref': 'AB12', 'expires_in': 300, 'resend_in': 60, 'length': 5}),
      _otpVerify: _ok({'token': 'T-new', 'is_new': true, 'has_pin': false, 'account': _account()}),
      _pinSet: _err(422, 'VALIDATION_ERROR', 'ข้อมูลไม่ถูกต้อง', details: {
        'pin': ['PIN ง่ายเกินไป ห้ามใช้เลขเรียงหรือเลขซ้ำ'],
      }),
    });

    await path.step('A', 'เปิดแอป', () async {
      await _openLogin(tester, backend);
    });
    await path.step('OC', 'กด "สมัคร / เข้าด้วย OTP" กรอกเบอร์', () async {
      await _submitPhone(tester, backend, _phone);
      expect(_called(backend, _otpRequest), isTrue);
    });
    await path.step('O', 'ขอ OTP ป๊อปอัปขึ้น', () async {
      expect(find.text('ยืนยันรหัส'), findsOneWidget);
    });
    await path.step('V', 'กรอกรหัสแล้วยืนยัน', () async {
      await _enterOtp(tester, backend, '12345');
      expect(_called(backend, _otpVerify), isTrue);
    });
    await path.step('S', 'เก็บ token แล้วอ่าน has_pin=false', () async {
      expect(_tokens.token, 'T-new');
    });
    await path.step('NP', 'ไปหน้าตั้ง PIN กรอก 2 ครั้ง ส่ง POST /core/auth/pin/set', () async {
      expect(find.byType(SetPinPage), findsOneWidget);
      expect(find.byType(HomeScreen), findsNothing);
      await _setPin(tester, backend, _fakePin, '111222');
      expect(find.text('PIN ทั้งสองช่องไม่ตรงกัน'), findsOneWidget, reason: 'สองช่องไม่ตรง ตรวจในเครื่องก่อน ไม่ส่งคำขอ');
      expect(_called(backend, _pinSet), isFalse);
      await _setPin(tester, backend, '123456', '123456');
      expect(_called(backend, _pinSet), isTrue);
    });
    await path.step('NE', 'PIN ง่ายเกิน: แสดง details.pin[0] ยังอยู่หน้าตั้ง PIN', () async {
      expect(find.text('PIN ง่ายเกินไป ห้ามใช้เลขเรียงหรือเลขซ้ำ'), findsOneWidget);
      expect(find.byType(SetPinPage), findsOneWidget);
      backend.routes[_pinSet] = _ok({'mode': 'first', 'revoked_tokens': 0});
      await _setPin(tester, backend, _fakePin, _fakePin);
    });
    await path.step('Z', 'ตั้งสำเร็จ เข้าหน้าแรก ไม่เก็บ PIN ในเครื่อง', () async {
      await _expectSnack(tester, 'ตั้ง PIN เรียบร้อย');
      expect(find.byType(HomeScreen), findsOneWidget);
      final prefs = await SharedPreferences.getInstance();
      for (final key in prefs.getKeys()) {
        expect(prefs.get(key).toString(), isNot(contains(_fakePin)), reason: 'ห้ามเก็บ PIN ($key)');
      }
    });
  });

  flowTest(2, 'P14', 'ถูกล็อก → ลืม PIN → ยืนยัน OTP → ตั้ง PIN ใหม่ → ออกจากระบบเครื่องอื่น → หน้าแรก', (tester, path) async {
    SharedPreferences.setMockInitialValues({CmAuthService.lastPhoneKey: _phone});
    final resetUntil = DateTime.now().add(const Duration(minutes: 30)).toUtc().toIso8601String();
    final backend = _backend({
      _pinLogin: _err(429, 'PIN_LOCKED', 'กรอก PIN ผิดหลายครั้ง กรุณารอ 15 นาที', details: {'retry_after': 900}),
      _otpRequest: _ok({'ref': 'CD34', 'expires_in': 300, 'resend_in': 60, 'length': 5}),
      _otpVerify: _ok({
        'token': 'T-reset',
        'is_new': false,
        'has_pin': true,
        'pin_reset_expires_at': resetUntil,
        'account': _account(),
      }),
      _pinSet: _ok({'mode': 'reset', 'revoked_tokens': 2}),
    });

    await path.step('A', 'เปิดแอป', () async {
      await _openLogin(tester, backend);
    });
    await path.step('C', 'กรอก PIN แล้วถูกล็อก', () async {
      await _loginPin(tester, backend, _phone, _fakePin);
      expect(find.textContaining('ลองใหม่ได้ใน'), findsOneWidget);
    });
    await path.step('OC', 'กด "ลืม PIN" → หน้ากรอกเบอร์โหมดลืม PIN เบอร์กรอกไว้ให้ แล้วขอรหัส', () async {
      await backend.run(() async {
        await tester.tap(find.widgetWithText(TextButton, 'ลืม PIN'));
        await settle(tester);
      });
      expect(find.textContaining('ตั้ง PIN ใหม่'), findsWidgets);
      expect(tester.widget<TextField>(find.byType(TextField).first).controller!.text, _phone);
      await backend.run(() async {
        await tester.tap(find.text('ขอรหัส OTP'));
        await settle(tester);
      });
    });
    await path.step('O', 'ขอ OTP', () async {
      expect(_called(backend, _otpRequest), isTrue);
      expect(find.text('ยืนยันรหัส'), findsOneWidget);
    });
    await path.step('V', 'กรอกรหัสแล้วยืนยัน', () async {
      await _enterOtp(tester, backend, '12345');
    });
    await path.step('S', 'เก็บ token และได้ pin_reset_expires_at', () async {
      expect(_tokens.token, 'T-reset');
    });
    await path.step('NP', 'หน้าตั้ง PIN ใหม่ (ไม่ต้องใส่ PIN เดิม) กรอก 2 ครั้ง', () async {
      expect(find.byType(SetPinPage), findsOneWidget);
      expect(find.text('ตั้ง PIN ใหม่'), findsOneWidget);
      expect(_field(PinTextField), findsNWidgets(2), reason: 'โหมดลืม PIN ไม่มีช่อง PIN เดิม');
      await _setPin(tester, backend, _fakePin, _fakePin);
      expect(_called(backend, _pinSet), isTrue);
    });
    await path.step('NR', 'แจ้ง "ออกจากระบบเครื่องอื่น 2 เครื่อง" (revoked_tokens)', () async {
      expect(find.textContaining('ออกจากระบบเครื่องอื่น 2 เครื่อง'), findsOneWidget);
      await backend.run(() async {
        await tester.tap(find.text('ตกลง'));
        await settle(tester);
      });
    });
    await path.step('Z', 'เข้าหน้าแรก', () async {
      expect(find.byType(HomeScreen), findsOneWidget);
      expect(find.byType(PinLoginPage), findsNothing, reason: 'ล้างหน้า login ที่ค้างอยู่ข้างล่างแล้ว');
    });
  });

  flowTest(2, 'P15', 'login ค้างอยู่แต่ยังไม่มี PIN → ชวนตั้ง PIN (ไม่ต้องขอ OTP) → ตั้งแล้วเข้าหน้าแรก', (tester, path) async {
    seedToken();
    final backend = _backend({
      _me: _ok({..._account(), 'has_pin': false}),
      _pinSet: _ok({'mode': 'first', 'revoked_tokens': 0}),
    });

    await path.step('A', 'เปิดแอป', () async {
      await _openLogin(tester, backend);
    });
    await path.step('T', 'เจอ token', () async {});
    await path.step('ME', 'ถาม GET /biddee/me', () async {
      expect(_called(backend, _me), isTrue);
    });
    await path.step('HP', 'account.has_pin == false → ป๊อปอัปชวนตั้ง PIN', () async {
      expect(find.text('ตั้ง PIN ไว้เข้าสู่ระบบ'), findsOneWidget);
      expect(find.byType(HomeScreen), findsNothing);
    });
    await path.step('SP', 'กด "ตั้ง PIN" → หน้าตั้ง PIN ตั้งด้วย pin/set โดยไม่ขอ OTP', () async {
      await backend.run(() async {
        await tester.tap(find.text('ตั้ง PIN'));
        await settle(tester);
      });
      expect(find.byType(SetPinPage), findsOneWidget);
      await _setPin(tester, backend, _fakePin, _fakePin);
      expect(_called(backend, _pinSet), isTrue);
      expect(_called(backend, _otpRequest), isFalse);
    });
    await path.step('H1', 'เข้าหน้าแรก', () async {
      expect(find.byType(HomeScreen), findsOneWidget);
    });
  });

  /// ผู้ใช้ที่ login ค้างไว้และเปิดล็อกด้วย Face ID / ลายนิ้วมือ
  Future<void> seedBioLocked({bool result = true, bool available = true}) async {
    seedToken();
    _bio
      ..available = available
      ..result = result;
    await _bio.setEnabled(true);
  }

  flowTest(2, 'P18', 'เปิดล็อก Face ID ไว้ → สแกนผ่าน → ถามเซิร์ฟเวอร์ → เข้าหน้าแรก', (tester, path) async {
    await seedBioLocked();
    final backend = _backend({_me: _ok(_account())});

    await path.step('A', 'เปิดแอป', () async {
      await _openLogin(tester, backend);
    });
    await path.step('T', 'เจอ token', () async {
      expect(_tokens.token, 'T-saved');
    });
    await path.step('BIO', 'เปิดล็อกไว้ → สแกน Face ID ก่อนใช้ token', () async {
      expect(_bio.prompts, 1);
    });
    await path.step('ME', 'สแกนผ่านแล้วจึงถาม GET /biddee/me', () async {
      expect(_called(backend, _me), isTrue);
    });
    await path.step('H1', 'เข้าหน้าแรก', () async {
      expect(find.byType(HomeScreen), findsOneWidget);
    });
  });

  flowTest(2, 'P18b', 'เปิดล็อก Face ID ไว้ → สแกนไม่ผ่าน/ยกเลิก → หน้าเบอร์ + PIN (กรอกเบอร์เดิมไว้) → สแกนใหม่ผ่าน → หน้าแรก',
      (tester, path) async {
    await seedBioLocked(result: false);
    (await SharedPreferences.getInstance()).setString(CmAuthService.lastPhoneKey, _phone);
    final backend = _backend({_me: _ok(_account())});

    await path.step('A', 'เปิดแอป', () async {
      await _openLogin(tester, backend);
    });
    await path.step('T', 'เจอ token', () async {});
    await path.step('BIO', 'สแกนไม่ผ่าน → ไม่ใช้ token ไม่ถาม /biddee/me', () async {
      expect(_bio.prompts, 1);
      expect(_called(backend, _me), isFalse);
      expect(find.byType(HomeScreen), findsNothing);
    });
    await path.step('C', 'อยู่หน้าเบอร์ + PIN กรอกเบอร์เดิมไว้ มีปุ่มสแกนอีกครั้ง · token ยังอยู่', () async {
      expect(find.byType(PinLoginPage), findsOneWidget);
      expect(tester.widget<TextField>(_field(PhoneTextField)).controller!.text, _phone);
      expect(find.text('สแกน Face ID อีกครั้ง'), findsOneWidget);
      expect(_tokens.token, 'T-saved');
      _bio.result = true;
      await backend.run(() async {
        await tester.tap(find.text('สแกน Face ID อีกครั้ง'));
        await settle(tester);
      });
      expect(_bio.prompts, 2);
    });
    await path.step('ME', 'สแกนผ่านแล้วถาม GET /biddee/me', () async {
      expect(_called(backend, _me), isTrue);
    });
    await path.step('H1', 'เข้าหน้าแรก', () async {
      expect(find.byType(HomeScreen), findsOneWidget);
    });
  });

  testWidgets('ขั้น 2 · BIO เปิดล็อกไว้แต่เครื่องสแกนไม่ได้แล้ว → ปิดการล็อก ให้เข้าด้วยเบอร์ + PIN (ไม่ข้ามด่าน)', (tester) async {
    await seedBioLocked(available: false);
    final backend = _backend({_me: _ok(_account())});
    await _openLogin(tester, backend);
    expect(find.byType(PinLoginPage), findsOneWidget);
    expect(find.byType(HomeScreen), findsNothing);
    expect(_called(backend, _me), isFalse);
    expect(find.textContaining('ใช้ Face ID ในเครื่องนี้ไม่ได้แล้ว'), findsOneWidget);
    expect(await _bio.isEnabled(), isFalse);
  });

  testWidgets('ขั้น 2 · BIO ค่าเริ่มต้นปิด: ตั้ง PIN เสร็จชวนเปิด → กดเปิดใช้ สแกนผ่าน → เปิดล็อก', (tester) async {
    seedToken();
    _bio.available = true;
    final backend = _backend({
      _me: _ok({..._account(), 'has_pin': false}),
      _pinSet: _ok({'mode': 'first', 'revoked_tokens': 0}),
    });
    expect(await _bio.isEnabled(), isFalse, reason: 'ค่าเริ่มต้นปิด');
    await _openLogin(tester, backend);
    expect(_bio.prompts, 0, reason: 'ยังไม่เปิดล็อก ไม่ต้องสแกนตอนเปิดแอป');
    await backend.run(() async {
      await tester.tap(find.text('ตั้ง PIN'));
      await settle(tester);
    });
    await _setPin(tester, backend, _fakePin, _fakePin);
    expect(find.text('ใช้ Face ID เข้าแอป'), findsOneWidget);
    await backend.run(() async {
      await tester.tap(find.text('เปิดใช้'));
      await settle(tester);
    });
    expect(_bio.prompts, 1, reason: 'ต้องสแกนผ่านก่อนเปิด');
    expect(await _bio.isEnabled(), isTrue);
    expect(find.byType(HomeScreen), findsOneWidget);
  });

  testWidgets('ขั้น 2 · BIO ตั้ง PIN เสร็จแล้วกด "ไม่ใช้" → ยังปิดอยู่ เข้าหน้าแรก', (tester) async {
    seedToken();
    _bio.available = true;
    final backend = _backend({
      _me: _ok({..._account(), 'has_pin': false}),
      _pinSet: _ok({'mode': 'first', 'revoked_tokens': 0}),
    });
    await _openLogin(tester, backend);
    await backend.run(() async {
      await tester.tap(find.text('ตั้ง PIN'));
      await settle(tester);
    });
    await _setPin(tester, backend, _fakePin, _fakePin);
    await backend.run(() async {
      await tester.tap(find.text('ไม่ใช้'));
      await settle(tester);
    });
    expect(_bio.prompts, 0);
    expect(await _bio.isEnabled(), isFalse);
    expect(find.byType(HomeScreen), findsOneWidget);
  });

  testWidgets('ขั้น 2 · BIO สวิตช์ในหน้าตั้งค่า: เปิดต้องสแกนผ่าน (ไม่ผ่านยังปิด) · ปิดได้ทันที · ออกจากระบบแล้วปิดเอง', (tester) async {
    seedToken();
    SharedPreferences.setMockInitialValues({'phone_number': _phone, 'token_otp': 'cm-api', 'id': '4321', 'userConsent': true});
    _bio
      ..available = true
      ..result = false;
    final backend = _backend({});
    await backend.run(() async {
      await tester.pumpWidget(MaterialApp(navigatorKey: navigatorKey, home: SettingPage()));
    });
    await settle(tester);
    await tester.scrollUntilVisible(find.text('เข้าแอปด้วย Face ID'), 200, scrollable: find.byType(Scrollable).first);
    // เลื่อนให้ทั้งการ์ดอยู่ในจอ (ใต้การ์ดมีเมนูอื่นต่ออีก เลื่อนเป็นระยะตายตัวจะเลยไป)
    await tester.ensureVisible(find.widgetWithText(ListTile, 'เข้าแอปด้วย Face ID'));
    await settle(tester);
    final toggle = find.descendant(
        of: find.widgetWithText(ListTile, 'เข้าแอปด้วย Face ID'), matching: find.byType(Switch));
    expect(toggle, findsOneWidget);
    expect(tester.widget<Switch>(toggle).value, isFalse, reason: 'ค่าเริ่มต้นปิด');

    await backend.run(() async {
      await tester.tap(toggle);
      await settle(tester);
    });
    expect(_bio.prompts, 1);
    expect(await _bio.isEnabled(), isFalse, reason: 'สแกนไม่ผ่าน ไม่เปิด');
    await _expectSnack(tester, 'ยังไม่ได้เปิดใช้');

    _bio.result = true;
    await backend.run(() async {
      await tester.tap(toggle);
      await settle(tester);
    });
    expect(await _bio.isEnabled(), isTrue);
    expect(tester.widget<Switch>(toggle).value, isTrue);

    await backend.run(() async {
      await tester.tap(toggle);
      await settle(tester);
    });
    expect(_bio.prompts, 2, reason: 'ปิดไม่ต้องสแกน');
    expect(await _bio.isEnabled(), isFalse);

    await _bio.setEnabled(true);
    await backend.run(() => const CmAuthService().logout());
    expect(await _bio.isEnabled(), isFalse, reason: 'ออกจากระบบแล้วล็อกผูกกับ token เดิม ปิดเอง');
  });

  testWidgets('ขั้น 2 · BIO เครื่องสแกนไม่ได้ ไม่แสดงสวิตช์ในหน้าตั้งค่า', (tester) async {
    seedToken();
    SharedPreferences.setMockInitialValues({'phone_number': _phone, 'token_otp': 'cm-api', 'id': '4321', 'userConsent': true});
    final backend = _backend({});
    await backend.run(() async {
      await tester.pumpWidget(MaterialApp(navigatorKey: navigatorKey, home: SettingPage()));
    });
    await settle(tester);
    expect(find.textContaining('เข้าแอปด้วย'), findsNothing);
  });

  testWidgets('ขั้น 2 · SP กด "ไว้ทีหลัง" → เข้าหน้าแรก และรอบเปิดแอปเดียวกันไม่ถามซ้ำ', (tester) async {
    seedToken();
    final backend = _backend({_me: _ok({..._account(), 'has_pin': false})});
    await _openLogin(tester, backend);
    expect(find.text('ตั้ง PIN ไว้เข้าสู่ระบบ'), findsOneWidget);
    await backend.run(() async {
      await tester.tap(find.text('ไว้ทีหลัง'));
      await settle(tester);
    });
    expect(find.byType(HomeScreen), findsOneWidget);

    // กลับมาหน้า login ในรอบเปิดแอปเดิม (เช่น เปิดซ้ำจากที่อื่น) ไม่ถามอีก
    await backend.run(() async {
      await tester.pumpWidget(const SizedBox());
      await tester.pumpWidget(MaterialApp(navigatorKey: navigatorKey, home: loginEntryPage()));
    });
    await settle(tester);
    expect(find.text('ตั้ง PIN ไว้เข้าสู่ระบบ'), findsNothing);
    expect(find.byType(HomeScreen), findsOneWidget);
  });

  testWidgets('ขั้น 2 · CP เปลี่ยน PIN จากหน้าตั้งค่า: ใส่ PIN เดิม (ผิดแจ้งข้อความ) → สำเร็จกลับหน้าตั้งค่า', (tester) async {
    seedToken();
    SharedPreferences.setMockInitialValues({'phone_number': _phone, 'token_otp': 'cm-api', 'id': '4321', 'userConsent': true});
    final backend = _backend({
      _pinSet: _err(422, 'PIN_INVALID', 'PIN เดิมไม่ถูกต้อง (เหลืออีก 4 ครั้ง)', details: {'attempts_left': 4}),
    });
    await backend.run(() async {
      await tester.pumpWidget(MaterialApp(navigatorKey: navigatorKey, home: SettingPage()));
    });
    await settle(tester);
    await backend.run(() async {
      await tester.tap(find.text('เปลี่ยน PIN'));
      await settle(tester);
    });
    expect(find.byType(SetPinPage), findsOneWidget);
    expect(find.text('ไว้ทีหลัง'), findsNothing);
    final boxes = _field(PinTextField);
    expect(boxes, findsNWidgets(3), reason: 'PIN เดิม + PIN ใหม่ + ยืนยัน');

    Future<void> submit() => backend.run(() async {
          await tester.enterText(boxes.at(0), '246801');
          await tester.enterText(boxes.at(1), _fakePin);
          await tester.enterText(boxes.at(2), _fakePin);
          await tester.tap(find.widgetWithText(ElevatedButton, 'บันทึก PIN'));
          await settle(tester);
        });

    await submit();
    expect(find.textContaining('เหลืออีก 4 ครั้ง'), findsOneWidget);
    expect(find.byType(SetPinPage), findsOneWidget);

    backend.routes[_pinSet] = _ok({'mode': 'change', 'revoked_tokens': 0});
    await submit();
    await _expectSnack(tester, 'เปลี่ยน PIN เรียบร้อย');
    expect(find.byType(SetPinPage), findsNothing);
    expect(find.byType(SettingPage), findsOneWidget);
    expect(_tokens.token, 'T-saved', reason: 'เปลี่ยน PIN ไม่ออกจากระบบ');
  });

  int requests(FakeBackend b) => b.calls.where((c) => c.contains(_otpRequest)).length;

  flowTest(2, 'P16', 'ขอซ้ำได้ ref เดิม (sent=false) → ใช้ป๊อปอัปเดิม แก้เบอร์ได้ → ขอใหม่เร็วไปได้คูลดาวน์ → นับตาม retry_after',
      (tester, path) async {
    SharedPreferences.setMockInitialValues({});
    final backend = _backend({
      _otpRequest: _ok({'ref': 'AB12', 'expires_in': 180, 'resend_in': 40, 'length': 5, 'sent': false}),
    });

    await path.step('A', 'เปิดหน้า login', () async {
      await _openLogin(tester, backend);
    });
    await path.step('OC', 'ไปทาง OTP กรอกเบอร์แล้วกดขอรหัส', () async {
      await _submitPhone(tester, backend, _phone);
    });
    await path.step('O', 'sent=false: แจ้งว่ารหัสเดิมยังใช้ได้ ปุ่มขอใหม่นับตาม resend_in (40 วิ ไม่ใช่ 60)', () async {
      expect(requests(backend), 1);
      await _expectSnack(tester, 'รหัสเดิมยังใช้ได้');
      expect(find.text('ยืนยันรหัส'), findsOneWidget);
      expect(find.textContaining('รหัสใช้ได้อีก'), findsOneWidget, reason: 'บอกเวลาที่รหัสยังใช้ได้');
      expect(find.textContaining('ส่งรหัสไปที่ 081-xxx-5678'), findsOneWidget);
      expect(find.textContaining(RegExp(r'รอ (39|40) s')), findsOneWidget);
    });
    await path.step('V', 'กด "ปิด / แก้เบอร์โทร" แล้วกดขอรหัสเบอร์เดิมอีกครั้ง: เปิดป๊อปอัปเดิม ไม่ขอ SMS ใหม่', () async {
      await backend.run(() async {
        await tester.tap(find.text('ปิด / แก้เบอร์โทร'));
        await settle(tester);
      });
      expect(find.text('ยืนยันรหัส'), findsNothing);
      await backend.run(() async {
        await tester.tap(find.text('ขอรหัส OTP'));
        await settle(tester);
      });
      expect(find.text('ยืนยันรหัส'), findsOneWidget);
      expect(requests(backend), 1, reason: 'รหัสเดิมยังไม่หมดอายุ ไม่ต้องขอใหม่');
    });
    await path.step('OW', 'ครบเวลาแล้วกดขอรหัสใหม่ ได้ OTP_RESEND_COOLDOWN: แสดงข้อความ นับถอยหลังตาม details.retry_after', () async {
      backend.routes[_otpRequest] = _err(429, 'OTP_RESEND_COOLDOWN', 'เพิ่งส่งรหัสไป กรุณารอสักครู่',
          details: {'retry_after': 120});
      await tester.pump(const Duration(seconds: 41));
      await backend.run(() async {
        await tester.tap(find.text('ขอรหัสใหม่'));
        await settle(tester);
      });
      expect(requests(backend), 2);
      await _expectSnack(tester, 'ลองใหม่ได้ใน 120 วินาที');
      expect(find.text('ยืนยันรหัส'), findsOneWidget, reason: 'รหัสเดิมยังใช้ได้ ป๊อปอัปเปิดให้กรอกต่อ');
      expect(find.textContaining(RegExp(r'รอ 1[01]\d s')), findsOneWidget);
      await tester.pump(const Duration(seconds: 121)); // ให้ตัวนับจบก่อนปิด test
    });
  });

  flowTest(2, 'P17', 'ระบบหยุดส่ง SMS (SMS_PAUSED) → แสดงข้อความจากเซิร์ฟเวอร์ ไม่เปิดป๊อปอัป', (tester, path) async {
    SharedPreferences.setMockInitialValues({});
    final backend = _backend({
      _otpRequest: _err(503, 'SMS_PAUSED', 'ระบบปิดการส่งรหัส OTP ชั่วคราว กรุณาลองใหม่ภายหลัง'),
    });

    await path.step('A', 'เปิดหน้า login', () async {
      await _openLogin(tester, backend);
    });
    await path.step('OC', 'ไปทาง OTP กรอกเบอร์แล้วกดขอรหัส', () async {
      await _submitPhone(tester, backend, _phone);
    });
    await path.step('O', 'ขอ OTP', () async {
      expect(requests(backend), 1);
    });
    await path.step('OW', 'แสดงข้อความจากเซิร์ฟเวอร์ ไม่เปิดช่องกรอกรหัส', () async {
      await _expectSnack(tester, 'ระบบปิดการส่งรหัส OTP ชั่วคราว');
      expect(find.text('ยืนยันรหัส'), findsNothing);
    });
  });

  for (final c in [
    ['OTP_DAILY_LIMIT', 429, 'เบอร์นี้ขอรหัสครบ 5 ครั้งของวันนี้แล้ว'],
    ['SMS_SEND_FAILED', 503, 'ส่ง SMS ไม่สำเร็จ กรุณาลองใหม่ภายหลัง'],
  ]) {
    testWidgets('ขั้น 2 · OW ${c[0]} → แสดงข้อความจากเซิร์ฟเวอร์ ไม่เปิดป๊อปอัป', (tester) async {
      SharedPreferences.setMockInitialValues({});
      final backend = _backend({_otpRequest: _err(c[1] as int, c[0] as String, c[2] as String)});
      await _openLogin(tester, backend);
      await _submitPhone(tester, backend, _phone);
      await _expectSnack(tester, c[2] as String);
      expect(find.text('ยืนยันรหัส'), findsNothing);
    });
  }

  testWidgets('ขั้น 2 · V กรอก OTP อัตโนมัติ: ช่องแรกมี AutofillHints.oneTimeCode และรหัสทั้งชุดกระจายลงทุกช่อง', (tester) async {
    SharedPreferences.setMockInitialValues({});
    final backend = _backend(otpThen(FakeReply(200, _ok({'token': 'T-auto', 'is_new': false, 'has_pin': true, 'account': _account()}))));
    await _openLogin(tester, backend);
    await _submitPhone(tester, backend, _phone);
    final boxes = find.descendant(of: find.byType(Dialog), matching: find.byType(TextField));
    expect(tester.widget<TextField>(boxes.at(0)).autofillHints, contains(AutofillHints.oneTimeCode));
    await backend.run(() async {
      await tester.enterText(boxes.at(0), '12345');
      await tester.pump();
    });
    for (var i = 0; i < 5; i++) {
      expect(tester.widget<TextField>(boxes.at(i)).controller!.text, '12345'[i]);
    }
    await backend.run(() async {
      await tester.tap(find.text('ยืนยันรหัส'));
      await settle(tester);
    });
    expect(_tokens.token, 'T-auto');
    expect(find.byType(HomeScreen), findsOneWidget);
  });

  testWidgets('ขั้น 2 · OC รับเฉพาะเบอร์มือถือ 06/08/09 (เบอร์บ้านไม่ขอ OTP)', (tester) async {
    SharedPreferences.setMockInitialValues({});
    final backend = _backend({_otpRequest: _ok({'ref': 'AB12', 'resend_in': 60, 'length': 5})});
    await _openLogin(tester, backend);
    await _submitPhone(tester, backend, '0212345678');
    await _expectSnack(tester, 'กรุณากรอกเบอร์มือถือ 10 หลัก');
    expect(requests(backend), 0);
  });

  testWidgets('ขั้น 2 · ทางเดิม: build ที่ไม่ได้ใส่ CM_API_BASE ยังใช้หน้า OTP เดิม (RequestOtpLoginPage)', (tester) async {
    CmApi.baseUrl = '';
    SharedPreferences.setMockInitialValues({});
    expect(loginEntryPage(), isA<RequestOtpLoginPage>());
    await tester.pumpWidget(MaterialApp(navigatorKey: navigatorKey, home: loginEntryPage()));
    await settle(tester);
    expect(find.byType(RequestOtpLoginPage), findsOneWidget);
    expect(find.byType(PinLoginPage), findsNothing);
    expect(find.text('ล็อกอินด้วยเบอร์โทร'), findsOneWidget);

    CmApi.baseUrl = 'http://cm.test/api/v1';
    expect(loginEntryPage(), isA<PinLoginPage>());
  });

  flowTest(2, 'AV', 'ตั้งค่า: เพิ่มรูปโปรไฟล์จากคลังรูป → อัปโหลด → ลบรูป', (tester, path) async {
    seedToken();
    SharedPreferences.setMockInitialValues(
        {'phone_number': _phone, 'token_otp': 'cm-api', 'id': '4321', 'userConsent': true, 'name': 'สมชาย'});
    final dir = Directory.systemTemp.createTempSync('flow2_avatar');
    addTearDown(() => dir.deleteSync(recursive: true));
    final photo = File('${dir.path}/me.jpg')..writeAsBytesSync([0xFF, 0xD8, 0xFF, 0xD9]);
    final picked = <ImageSource>[];
    ProfileAvatarCard.pickImage = (source) async {
      picked.add(source);
      return photo.path;
    };
    addTearDown(() => ProfileAvatarCard.pickImage = (_) async => null);
    final requests = <({String method, String path, String? auth, String body})>[];
    ApiClient.instance = ApiClient(client: MockClient((req) async {
      // หน้าตั้งค่าอ่านค่าแจ้งเตือนจากเซิร์ฟเวอร์ตอนเปิด (ไม่เกี่ยวกับรูป) ไม่นับ
      if (!req.url.path.contains('notification-settings')) {
        requests.add((method: req.method, path: req.url.path, auth: req.headers['Authorization'], body: latin1.decode(req.bodyBytes)));
      }
      final avatar = req.method == 'POST' ? 'http://cm.test/api/v1/biddee/avatars/4321_${'a' * 32}.jpg' : null;
      return http.Response.bytes(
          utf8.encode(jsonEncode({'ok': true, 'data': {..._account(customerId: 4321), 'avatar_url': avatar}})), 200,
          headers: {'content-type': 'application/json; charset=utf-8'});
    }));

    await path.step('AV', 'แตะรูป → เลือกจากคลังรูป → POST /biddee/me/avatar (multipart ช่อง image + token) → ลบรูป DELETE', () async {
      await tester.pumpWidget(MaterialApp(navigatorKey: navigatorKey, home: SettingPage()));
      await settle(tester);
      expect(find.byKey(const Key('profile_avatar_card')), findsOneWidget);
      expect(find.text('เพิ่มรูปโปรไฟล์'), findsOneWidget);
      await tester.tap(find.byKey(const Key('profile_avatar')));
      await settle(tester);
      expect(find.text('ลบรูปโปรไฟล์'), findsNothing, reason: 'ยังไม่มีรูป ไม่มีปุ่มลบ');
      await tester.tap(find.text('เลือกจากคลังรูป'));
      // อ่านไฟล์รูปเป็นงาน I/O จริง ต้องปล่อยเวลาจริง
      for (var i = 0; i < 40 && requests.isEmpty; i++) {
        await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
        await tester.pump();
      }
      await settle(tester);
      expect(picked, [ImageSource.gallery]);
      final up = requests.single;
      expect((up.method, up.path, up.auth), ('POST', '/api/v1/biddee/me/avatar', 'Bearer T-saved'));
      expect(up.body, contains('name="image"; filename="me.jpg"'));
      expect(find.text('เปลี่ยนรูปโปรไฟล์'), findsOneWidget);
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getString('profile_picture'), contains('/biddee/avatars/4321_'));

      await tester.tap(find.byKey(const Key('profile_avatar')));
      await settle(tester);
      await tester.tap(find.text('ลบรูปโปรไฟล์'));
      await settle(tester);
      await tester.tap(find.text('ลบรูป'));
      await settle(tester);
      expect(requests.last.method, 'DELETE');
      expect(requests.last.path, '/api/v1/biddee/me/avatar');
      expect(find.text('เพิ่มรูปโปรไฟล์'), findsOneWidget);
      expect(prefs.getString('profile_picture'), '');
    });
  });

  // ---------- login ด้วยอีเมล (5 ธ.ค. 2026 · กล่อง EL EF ER EV EM EQ EC) ----------
  const email = 'somchai@example.com'; // อีเมลสมมติ
  const emailLogin = '/core/auth/pin/login';

  Map<String, dynamic> emailAccount({bool verified = true}) =>
      {..._account(), 'email': email, 'email_verified': verified};

  Future<void> switchToEmail(WidgetTester tester, FakeBackend backend) async {
    await backend.run(() async {
      await tester.tap(find.byKey(const ValueKey('login-method-email')));
      await settle(tester);
    });
  }

  flowTest(2, 'E1', 'เลือกแท็บอีเมล → อีเมลที่ยืนยันแล้ว + PIN → เก็บ token → หน้าแรก', (tester, path) async {
    SharedPreferences.setMockInitialValues({});
    final backend = _backend({emailLogin: _ok({'token': 'T-mail', 'is_new': false, 'account': emailAccount()})});

    await path.step('A', 'เปิดหน้า login มีให้เลือก เบอร์มือถือ / อีเมล', () async {
      await _openLogin(tester, backend);
      expect(find.text('เบอร์มือถือ'), findsWidgets);
      expect(find.text('อีเมล'), findsWidgets);
    });
    await path.step('EL', 'แตะอีเมล → ช่องอีเมลแทนช่องเบอร์ · อีเมลผิดรูปแบบไม่ส่ง · ถูกแล้วส่ง identifier', () async {
      await switchToEmail(tester, backend);
      expect(find.byType(EmailTextField), findsOneWidget);
      expect(find.byType(PhoneTextField), findsNothing);
      await backend.run(() async {
        await tester.enterText(_field(EmailTextField), 'somchai@');
        await tester.enterText(_field(PinTextField), _fakePin);
        await tester.tap(find.widgetWithText(ElevatedButton, 'เข้าสู่ระบบ'));
        await settle(tester);
      });
      expect(find.textContaining('กรุณากรอกอีเมลให้ถูกต้อง'), findsOneWidget);
      expect(_called(backend, emailLogin), isFalse);
      await backend.run(() async {
        await tester.enterText(_field(EmailTextField), 'SomChai@Example.com');
        await tester.enterText(_field(PinTextField), _fakePin);
        await tester.tap(find.widgetWithText(ElevatedButton, 'เข้าสู่ระบบ'));
        await settle(tester);
      });
      final body = jsonDecode(backend.bodies[backend.calls.indexWhere((c) => c.contains(emailLogin))]) as Map;
      expect(body['identifier'], email);
      expect(body.containsKey('phone'), isFalse);
    });
    await path.step('S', 'เก็บ token และอีเมลล่าสุด (ครั้งหน้าเปิดแท็บอีเมลให้)', () async {
      expect(_tokens.token, 'T-mail');
      expect(await const CmAuthService().lastUsedEmail(), isTrue);
    });
    await path.step('Z', 'เข้าหน้าแรก', () async {
      expect(find.byType(HomeScreen), findsOneWidget);
    });
  });

  flowTest(2, 'E2', 'อีเมลไม่มีในระบบ/ยังไม่ยืนยัน → ข้อความเดียวกับ PIN ผิด + คำแนะนำให้ยืนยันอีเมลในตั้งค่า', (tester, path) async {
    SharedPreferences.setMockInitialValues({CmAuthService.lastEmailKey: email, CmAuthService.lastMethodKey: 'email'});
    final backend = _backend({
      emailLogin: _err(422, 'PIN_INVALID', 'อีเมลหรือ PIN ไม่ถูกต้อง (เหลืออีก 4 ครั้ง)', details: {'attempts_left': 4}),
    });
    await path.step('A', 'เปิดหน้า login ครั้งล่าสุดใช้อีเมล → เปิดแท็บอีเมลพร้อมอีเมลเดิม', () async {
      await _openLogin(tester, backend);
      expect(find.byType(EmailTextField), findsOneWidget);
      expect(tester.widget<TextField>(_field(EmailTextField)).controller!.text, email);
    });
    await path.step('EL', 'กรอก PIN แล้วกดเข้าสู่ระบบ', () async {
      await backend.run(() async {
        await tester.enterText(_field(PinTextField), _fakePin);
        await tester.tap(find.widgetWithText(ElevatedButton, 'เข้าสู่ระบบ'));
        await settle(tester);
      });
    });
    await path.step('PF', 'แสดงข้อความเซิร์ฟเวอร์ (ไม่บอกว่าอีเมลมีในระบบไหม) + ชี้ไปลืม PIN / ยืนยันอีเมล', () async {
      expect(find.text('อีเมลหรือ PIN ไม่ถูกต้อง (เหลืออีก 4 ครั้ง)'), findsOneWidget);
      expect(find.textContaining('อีเมลต้องยืนยันในหน้าตั้งค่าก่อน'), findsOneWidget);
      expect(_tokens.token, isNull);
      expect(find.byType(HomeScreen), findsNothing);
    });
  });

  flowTest(2, 'E3', 'แท็บอีเมล → ลืม PIN → ขอรหัสทางอีเมล → รหัสผิด → รหัสถูก → ตั้ง PIN ใหม่ → หน้าแรก', (tester, path) async {
    SharedPreferences.setMockInitialValues({});
    final resetUntil = DateTime.now().add(const Duration(minutes: 30)).toUtc().toIso8601String();
    var verifyCount = 0;
    final backend = FakeBackend();
    backend.routes.addAll({
      '/core/auth/email/pin-reset/request':
          _ok({'ref': 'K7QD', 'expires_in': 600, 'resend_in': 60, 'length': 6, 'sent': true}),
      _pinSet: _ok({'mode': 'reset', 'revoked_tokens': 1}),
    });
    ApiClient.instance = ApiClient(client: MockClient((req) async {
      final url = req.url.toString();
      backend.calls.add('${req.method} $url');
      backend.bodies.add(req.body);
      if (url.contains('/core/auth/email/pin-reset/verify')) {
        verifyCount++;
        final reply = verifyCount == 1
            ? _err(422, 'EMAIL_CODE_INVALID', 'รหัสไม่ถูกต้อง', details: {'attempts_left': 4})
            : FakeReply(200, _ok({
                'token': 'T-reset',
                'is_new': false,
                'has_pin': true,
                'pin_reset_expires_at': resetUntil,
                'account': emailAccount(),
              }));
        return reply.toResponse();
      }
      for (final e in backend.routes.entries) {
        if (url.contains(e.key)) {
          return http.Response(jsonEncode(e.value), 200, headers: {'content-type': 'application/json; charset=utf-8'});
        }
      }
      return http.Response('[]', 200, headers: {'content-type': 'application/json'});
    }));
    Future<void> run(Future<void> Function() body) =>
        http.runWithClient(body, () => MockClient((_) async => http.Response('[]', 200)));

    await path.step('A', 'เปิดหน้า login เลือกแท็บอีเมล กรอกอีเมล', () async {
      await run(() async {
        await tester.pumpWidget(MaterialApp(navigatorKey: navigatorKey, home: loginEntryPage()));
        await settle(tester);
        await tester.tap(find.byKey(const ValueKey('login-method-email')));
        await settle(tester);
        await tester.enterText(_field(EmailTextField), email);
      });
    });
    await path.step('EF', 'กด "ลืม PIN" → หน้าลืม PIN ทางอีเมล (กรอกอีเมลไว้ให้) ไม่ใช่หน้า OTP', () async {
      await run(() async {
        await tester.tap(find.widgetWithText(TextButton, 'ลืม PIN'));
        await settle(tester);
      });
      expect(find.byType(EmailPinResetPage), findsOneWidget);
      expect(find.byType(RequestOtpLoginPage), findsNothing);
      expect(tester.widget<TextField>(_field(EmailTextField)).controller!.text, email);
    });
    await path.step('ER', 'ขอรหัส: ไม่แนบ token · ข้อความไม่บอกว่าอีเมลมีในระบบ · มีรหัสอ้างอิง', () async {
      await run(() async {
        await tester.tap(find.widgetWithText(ElevatedButton, 'ส่งรหัสทางอีเมล'));
        await settle(tester);
      });
      expect(backend.calls.any((c) => c.contains('/core/auth/email/pin-reset/request')), isTrue);
      expect(find.textContaining('ถ้าอีเมล $email ยืนยันกับบัญชีไว้'), findsOneWidget);
      expect(find.textContaining('K7QD'), findsOneWidget);
      expect(find.byType(EmailCodeTextField), findsOneWidget);
    });
    await path.step('EV', 'รหัสผิดแจ้งครั้งที่เหลือ · รหัสถูก → เก็บ token ช่วงตั้ง PIN ใหม่', () async {
      await run(() async {
        await tester.enterText(_field(EmailCodeTextField), '111111');
        await tester.tap(find.widgetWithText(ElevatedButton, 'ยืนยันรหัส'));
        await settle(tester);
      });
      expect(find.text('รหัสไม่ถูกต้อง (เหลืออีก 4 ครั้ง)'), findsOneWidget);
      expect(_tokens.token, isNull);
      await run(() async {
        await tester.enterText(_field(EmailCodeTextField), '583920');
        await tester.tap(find.widgetWithText(ElevatedButton, 'ยืนยันรหัส'));
        await settle(tester);
      });
      expect(_tokens.token, 'T-reset');
    });
    await path.step('NP', 'หน้าตั้ง PIN ใหม่ (ไม่มีช่อง PIN เดิม) → บันทึก', () async {
      expect(find.byType(SetPinPage), findsOneWidget);
      expect(_field(PinTextField), findsNWidgets(2));
      await run(() async {
        final boxes = _field(PinTextField);
        await tester.enterText(boxes.at(0), _fakePin);
        await tester.enterText(boxes.at(1), _fakePin);
        await tester.tap(find.widgetWithText(ElevatedButton, 'บันทึก PIN'));
        await settle(tester);
      });
      final body = jsonDecode(backend.bodies[backend.calls.indexWhere((c) => c.contains(_pinSet))]) as Map;
      expect(body.containsKey('current_pin'), isFalse);
    });
    await path.step('Z', 'แจ้งออกจากระบบเครื่องอื่น → หน้าแรก', () async {
      await run(() async {
        await tester.tap(find.text('ตกลง'));
        await settle(tester);
      });
      expect(find.byType(HomeScreen), findsOneWidget);
    });
  });

  flowTest(2, 'E4', 'ตั้งค่า: อีเมลของฉัน → ส่งรหัส → อีเมลถูกใช้แล้ว (EMAIL_TAKEN) → รหัสถูก → ยืนยันแล้ว', (tester, path) async {
    _tokens.token = 'T-saved';
    SharedPreferences.setMockInitialValues({
      'phone_number': _phone,
      'token_otp': 'cm-api',
      'id': '4321',
      'name': 'สมาชิกทดสอบ',
      'email': '',
      'userConsent': true,
      'notify_asked_count': 1,
    });
    var verifyCount = 0;
    ApiClient.instance = ApiClient(client: MockClient((req) async {
      final url = req.url.toString();
      FakeReply reply;
      if (url.contains('/core/auth/email/request')) {
        expect(req.headers['Authorization'], 'Bearer T-saved');
        reply = FakeReply(200, _ok({'ref': 'AA11', 'expires_in': 600, 'resend_in': 60, 'length': 6, 'sent': true}));
      } else if (url.contains('/core/auth/email/verify')) {
        verifyCount++;
        reply = verifyCount == 1
            ? _err(409, 'EMAIL_TAKEN', 'อีเมลนี้ถูกใช้กับบัญชีอื่นแล้ว')
            : FakeReply(200, _ok(emailAccount()));
      } else {
        reply = FakeReply(200, _ok(emailAccount(verified: false)));
      }
      return reply.toResponse();
    }));

    await path.step('EM', 'หน้าตั้งค่ามีเมนู "อีเมลของฉัน" (ยังไม่มีอีเมล) → แตะเปิดหน้าอีเมล', () async {
      await tester.pumpWidget(MaterialApp(navigatorKey: navigatorKey, home: SettingPage()));
      await settle(tester);
      await tester.scrollUntilVisible(find.textContaining('ยังไม่มีอีเมล'), 200, scrollable: find.byType(Scrollable).first);
      expect(find.textContaining('ยังไม่มีอีเมล'), findsOneWidget);
      await tester.tap(find.text('อีเมลของฉัน'));
      await settle(tester);
      expect(find.byType(EmailSettingsPage), findsOneWidget);
    });
    await path.step('EQ', 'กรอกอีเมล → ส่งรหัสยืนยัน (แนบ token) → ช่องรหัส 6 หลัก', () async {
      await tester.enterText(_field(EmailTextField), email);
      await tester.tap(find.widgetWithText(ElevatedButton, 'ส่งรหัสยืนยัน'));
      await settle(tester);
      expect(find.textContaining('ส่งรหัสไปที่ $email แล้ว'), findsOneWidget);
      expect(find.byType(EmailCodeTextField), findsOneWidget);
    });
    await path.step('EC', 'อีเมลถูกบัญชีอื่นใช้ → ข้อความไทย · ลองใหม่ผ่าน → ยืนยันแล้ว กลับตั้งค่าเห็นสถานะ', () async {
      await tester.enterText(_field(EmailCodeTextField), '583920');
      await tester.tap(find.widgetWithText(ElevatedButton, 'ยืนยันอีเมล'));
      await settle(tester);
      expect(find.text('อีเมลนี้ถูกใช้กับบัญชีอื่นแล้ว'), findsOneWidget);
      await tester.enterText(_field(EmailCodeTextField), '583920');
      await tester.tap(find.widgetWithText(ElevatedButton, 'ยืนยันอีเมล'));
      await settle(tester);
      expect(find.textContaining('ยืนยันแล้ว'), findsWidgets);
      expect((await CmAuthService.savedEmail()).verified, isTrue);
      await tester.pageBack();
      await settle(tester);
      expect(find.text('$email · ยืนยันแล้ว'), findsOneWidget);
    });
  });

  flowTest(2, 'E5', 'อีเมลของฉัน: ลบอีเมล → ยืนยันก่อน → อีเมลเป็นทางเข้าเดียว (EMAIL_ONLY_LOGIN) แจ้งข้อความ → ลบสำเร็จ อีเมลหายจากเครื่อง', (tester, path) async {
    _tokens.token = 'T-saved';
    SharedPreferences.setMockInitialValues({
      'phone_number': _phone,
      'token_otp': 'cm-api',
      'id': '4321',
      'email': email,
      CmAuthService.emailVerifiedKey: true,
      CmAuthService.lastEmailKey: email,
    });
    var deleteCount = 0;
    final requests = <http.Request>[];
    ApiClient.instance = ApiClient(client: MockClient((req) async {
      requests.add(req);
      FakeReply reply;
      if (req.method == 'DELETE' && req.url.path.endsWith('/biddee/me/email')) {
        expect(req.headers['Authorization'], 'Bearer T-saved');
        deleteCount++;
        reply = deleteCount == 1
            ? _err(409, 'EMAIL_ONLY_LOGIN', 'ลบอีเมลไม่ได้ เพราะเป็นทางเข้าสู่ระบบทางเดียว')
            : FakeReply(200, _ok({..._account(), 'email': null, 'email_verified': false}));
      } else {
        reply = FakeReply(200, _ok(emailAccount()));
      }
      return reply.toResponse();
    }));

    await path.step('ED', 'หน้าอีเมลของฉันมีปุ่มลบ → กดแล้วถามยืนยันก่อน (ยกเลิกไม่ส่งคำขอ)', () async {
      await tester.pumpWidget(MaterialApp(navigatorKey: navigatorKey, home: const EmailSettingsPage()));
      await settle(tester);
      expect(find.text(email), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('email_remove')));
      await settle(tester);
      expect(find.byKey(const ValueKey('email_remove_confirm')), findsOneWidget);
      await tester.tap(find.text('ยกเลิก'));
      await settle(tester);
      expect(deleteCount, 0);
    });
    await path.step('EO', 'อีเมลเป็นทางเข้าเดียว → แสดงข้อความจากเซิร์ฟเวอร์ อีเมลยังอยู่', () async {
      await tester.tap(find.byKey(const ValueKey('email_remove')));
      await settle(tester);
      await tester.tap(find.byKey(const ValueKey('email_remove_confirm')));
      await settle(tester);
      expect(deleteCount, 1);
      expect(find.textContaining('ทางเข้าสู่ระบบทางเดียว'), findsOneWidget);
      expect((await CmAuthService.savedEmail()).email, email);
    });
    await path.step('EX', 'ลบสำเร็จ → DELETE /biddee/me/email · อีเมลและอีเมลที่จำไว้หน้า login หายจากเครื่อง', () async {
      await tester.tap(find.byKey(const ValueKey('email_remove')));
      await settle(tester);
      await tester.tap(find.byKey(const ValueKey('email_remove_confirm')));
      await settle(tester);
      expect(deleteCount, 2);
      expect(requests.last.url.path, '/api/v1/biddee/me/email');
      expect(find.text('ลบอีเมลแล้ว'), findsOneWidget);
      expect(find.byKey(const ValueKey('email_remove')), findsNothing);
      final saved = await CmAuthService.savedEmail();
      expect(saved.email, isEmpty);
      expect(saved.verified, isFalse);
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getString(CmAuthService.lastEmailKey), isNull);
    });
  });

  flowTest(2, 'MK', 'ตั้งค่า: รับข่าวสาร/โปรโมชันแบบ opt-out ค่าเริ่มต้นเปิด → ปิด (ส่งเซิร์ฟเวอร์) → เปิดไม่สำเร็จคืนค่าเดิม', (tester, path) async {
    _tokens.token = 'T-saved';
    SharedPreferences.setMockInitialValues({
      'phone_number': _phone,
      'token_otp': 'cm-api',
      'id': '4321',
      'userConsent': true,
      'notify_asked_count': 1,
    });
    final puts = <bool>[];
    var fail = false;
    ApiClient.instance = ApiClient(client: FakeBackendClient((method, url, body) {
      if (url.contains('/biddee/me/marketing')) {
        final optIn = (jsonDecode(body) as Map)['opt_in'] == true;
        puts.add(optIn);
        if (fail) return const FakeReply.offline();
        return FakeReply(200, _ok({'marketing_opt_in': optIn, 'marketing_opt_in_at': '2026-12-08T10:00:00+07:00', 'version': '1.1'}));
      }
      if (url.contains('/biddee/me/notification-settings')) {
        return FakeReply(200, _ok({'daily_new': true, 'daily_new_updated_at': null, 'marketing_opt_in': true}));
      }
      return FakeReply(200, _ok(_account()));
    }));
    Finder toggle() => find.descendant(of: find.byKey(const ValueKey('setting_marketing')), matching: find.byType(Switch));

    await path.step('Z', 'login อยู่ เปิดหน้าตั้งค่า มีสวิตช์รับข่าวสาร ค่าเริ่มต้นเปิด (opt-out) พร้อมข้อความว่าปิดได้ทุกเมื่อ', () async {
      await tester.pumpWidget(MaterialApp(navigatorKey: navigatorKey, home: SettingPage()));
      await settle(tester);
      await tester.scrollUntilVisible(toggle(), 200, scrollable: find.byType(Scrollable).first);
      expect(tester.widget<Switch>(toggle()).value, isTrue);
      expect(find.textContaining('ปิดได้ทุกเมื่อ'), findsOneWidget);
    });
    await path.step('MK', 'แตะปิด → PUT /biddee/me/marketing opt_in=false · เปิดไม่สำเร็จ (เน็ตหลุด) → สวิตช์กลับเป็นปิด แจ้งข้อความ', () async {
      await tester.tap(toggle());
      await settle(tester);
      expect(puts, [false]);
      expect(tester.widget<Switch>(toggle()).value, isFalse);
      expect(find.textContaining('ยังได้แจ้งเตือนผลประมูล'), findsOneWidget);
      expect((await SharedPreferences.getInstance()).getBool(CmAuthService.marketingOptInKey), isFalse);
      fail = true;
      await tester.tap(toggle());
      await settle(tester);
      expect(puts, [false, true]);
      expect(tester.widget<Switch>(toggle()).value, isFalse);
      await _expectSnack(tester, 'เชื่อมต่ออินเทอร์เน็ตไม่ได้');
    });
  });

  flowTest(2, 'DN', 'ตั้งค่า: สวิตช์สรุปประมูลใหม่รายวันแยกจากรับข่าวสาร → อ่านค่าจากเซิร์ฟเวอร์ → ปิด (PUT notification-settings) → เปิดไม่สำเร็จคืนค่าเดิม', (tester, path) async {
    _tokens.token = 'T-saved';
    SharedPreferences.setMockInitialValues({
      'phone_number': _phone,
      'token_otp': 'cm-api',
      'id': '4321',
      'userConsent': true,
      'notify_asked_count': 1,
      CmAuthService.marketingOptInKey: false,
    });
    final puts = <Object?>[];
    var fail = false;
    var daily = true;
    ApiClient.instance = ApiClient(client: FakeBackendClient((method, url, body) {
      if (url.contains('/biddee/me/notification-settings')) {
        if (method == 'PUT') {
          puts.add((jsonDecode(body) as Map)['daily_new']);
          if (fail) return const FakeReply.offline();
          daily = (jsonDecode(body) as Map)['daily_new'] == true;
        }
        return FakeReply(200, _ok({'daily_new': daily, 'daily_new_updated_at': null, 'marketing_opt_in': false}));
      }
      return FakeReply(200, _ok(_account()));
    }));
    Finder toggle() => find.descendant(of: find.byKey(const ValueKey('setting_daily_new')), matching: find.byType(Switch));
    Finder marketing() => find.descendant(of: find.byKey(const ValueKey('setting_marketing')), matching: find.byType(Switch));

    await path.step('Z', 'ปิดรับข่าวสารอยู่ แต่สรุปรายวันยังเปิด (แยกกัน · อ่านจาก GET notification-settings)', () async {
      await tester.pumpWidget(MaterialApp(navigatorKey: navigatorKey, home: SettingPage()));
      await settle(tester);
      await tester.scrollUntilVisible(marketing(), 200, scrollable: find.byType(Scrollable).first);
      expect(tester.widget<Switch>(marketing()).value, isFalse);
      // เลื่อนให้สวิตช์สรุปรายวันขึ้นไปบนสุดของรายการ (ไม่ชิดขอบล่าง) แตะได้แน่นอน
      // (เดิมลาก 300 px ตายตัว · มีเมนูเครื่องที่เข้าสู่ระบบต่อท้ายแล้วลากเลยไป)
      await tester.ensureVisible(toggle());
      await settle(tester);
      expect(tester.widget<Switch>(toggle()).value, isTrue);
      expect(find.text('สรุปประมูลใหม่รายวัน'), findsOneWidget);
    });
    await path.step('DN', 'แตะปิด → PUT daily_new=false จำค่าในเครื่อง · เปิดไม่สำเร็จ → กลับเป็นปิด แจ้งข้อความ', () async {
      await tester.tap(toggle());
      await settle(tester);
      expect(puts, [false]);
      expect(tester.widget<Switch>(toggle()).value, isFalse);
      expect((await SharedPreferences.getInstance()).getBool(CmAuthService.dailyNewKey), isFalse);
      fail = true;
      await tester.tap(toggle());
      await settle(tester);
      expect(puts, [false, true]);
      expect(tester.widget<Switch>(toggle()).value, isFalse);
      await _expectSnack(tester, 'เชื่อมต่ออินเทอร์เน็ตไม่ได้');
    });
  });
}
