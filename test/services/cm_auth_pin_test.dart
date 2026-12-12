import 'dart:convert';

import 'package:e_auction/core/api_client.dart';
import 'package:e_auction/core/app_error.dart';
import 'package:e_auction/core/cm_api.dart';
import 'package:e_auction/core/token_store.dart';
import 'package:e_auction/services/auth_service/cm_auth_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

// ขั้น 2 · login ด้วยเบอร์ + PIN 6 หลัก (OTP ใช้แค่สมัครและลืม PIN)
// PIN ในไฟล์นี้เป็นค่าสมมติของ backend ปลอม ไม่ใช่ PIN ของบัญชีจริง

Map<String, dynamic> account({bool? hasPin = true}) => {
      'id': 1,
      'customer_id': 4321,
      'phone': '0812345678',
      'display_name': 'สมชาย ใจดี',
      'role': 'customer',
      'is_admin': false,
      'status': 'active',
      if (hasPin != null) 'has_pin': hasPin,
    };

void main() {
  final calls = <String>[];
  final bodies = <String, Map<String, dynamic>>{};
  final auths = <String, String?>{};
  late MemoryTokenStore tokens;

  /// backend ปลอม: path → (status, body) · เก็บ body และ header Authorization ของแต่ละคำขอ
  void serve(Map<String, (int, Map<String, Object?>, Map<String, String>?)> routes) {
    ApiClient.instance = ApiClient(
        client: MockClient((req) async {
      final key = '${req.method} ${req.url.path}';
      calls.add(key);
      bodies[req.url.path] = req.body.isEmpty ? {} : Map<String, dynamic>.from(jsonDecode(req.body) as Map);
      auths[req.url.path] = req.headers['Authorization'] ?? req.headers['authorization'];
      final hit = routes.entries.firstWhere((e) => req.url.path.endsWith(e.key));
      final (status, body, headers) = hit.value;
      return http.Response.bytes(utf8.encode(jsonEncode(body)), status,
          headers: {'content-type': 'application/json; charset=utf-8', ...?headers});
    }));
  }

  setUp(() {
    calls.clear();
    bodies.clear();
    auths.clear();
    CmApi.baseUrl = 'http://cm.test/api/v1';
    tokens = MemoryTokenStore();
    TokenStore.instance = tokens;
    SharedPreferences.setMockInitialValues({});
  });

  tearDown(() {
    CmApi.baseUrl = const String.fromEnvironment('CM_API_BASE');
    ApiClient.instance = ApiClient();
  });

  group('ตรวจเบอร์ก่อนส่ง', () {
    test('รับเฉพาะมือถือ 06/08/09 สิบหลัก และเบอร์ทดสอบของผู้รีวิว', () {
      for (final ok in ['0812345678', '0912345678', '0612345678', '0001112345']) {
        expect(CmAuthService.isValidPhone(ok), isTrue, reason: ok);
      }
      for (final bad in ['021234567', '0212345678', '081234567', '08123456789', '8123456789', '08-1234567', '']) {
        expect(CmAuthService.isValidPhone(bad), isFalse, reason: bad);
      }
    });
  });

  group('login ด้วย PIN', () {
    test('ผ่าน: ส่ง app/phone/pin/device_name ไม่แนบ token เก็บ token ข้อมูลผู้ใช้ และจำเบอร์ (ไม่เก็บ PIN)', () async {
      serve({
        '/core/auth/pin/login': (200, {'ok': true, 'data': {'token': 'T-PIN', 'is_new': false, 'has_pin': true, 'account': account()}}, null),
      });
      final result = await const CmAuthService().loginWithPin('0812345678', '908172');
      expect(calls, ['POST /api/v1/core/auth/pin/login']);
      final sent = bodies['/api/v1/core/auth/pin/login']!;
      expect(sent['app'], CmApi.app);
      expect(sent['phone'], '0812345678');
      expect(sent['pin'], '908172');
      expect(sent['device_name'], isNotEmpty);
      expect(auths['/api/v1/core/auth/pin/login'], isNull, reason: 'คำขอ login ไม่แนบ token');
      expect(result.isNew, isFalse);
      expect(result.hasPin, isTrue);
      expect(result.pinResetUntil, isNull);
      expect(tokens.token, 'T-PIN');
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getString('id'), '4321');
      expect(prefs.getString(CmAuthService.lastPhoneKey), '0812345678');
      for (final key in prefs.getKeys()) {
        expect(prefs.get(key).toString(), isNot(contains('908172')), reason: 'ห้ามเก็บ PIN ในเครื่อง ($key)');
      }
    });

    test('PIN ผิด: ได้ PIN_INVALID พร้อมจำนวนครั้งที่เหลือ ไม่เก็บอะไร', () async {
      serve({
        '/core/auth/pin/login': (422, {
          'ok': false,
          'error': {'code': 'PIN_INVALID', 'message': 'เบอร์โทรหรือ PIN ไม่ถูกต้อง (เหลืออีก 3 ครั้ง)', 'details': {'attempts_left': 3}},
        }, null),
      });
      await expectLater(
          const CmAuthService().loginWithPin('0812345678', '908172'),
          throwsA(isA<AppError>()
              .having((e) => e.code, 'code', 'PIN_INVALID')
              .having((e) => e.attemptsLeft, 'attemptsLeft', 3)
              .having((e) => e.message, 'message', contains('เหลืออีก 3 ครั้ง'))));
      expect(tokens.token, isNull);
      expect((await SharedPreferences.getInstance()).getString(CmAuthService.lastPhoneKey), isNull);
    });

    test('ถูกล็อก: PIN_LOCKED ได้เวลารอจาก details.retry_after', () async {
      serve({
        '/core/auth/pin/login': (429, {
          'ok': false,
          'error': {'code': 'PIN_LOCKED', 'message': 'บัญชีถูกล็อก', 'details': {'retry_after': 900}},
        }, {'retry-after': '900'}),
      });
      await expectLater(
          const CmAuthService().loginWithPin('0812345678', '908172'),
          throwsA(isA<AppError>()
              .having((e) => e.code, 'code', 'PIN_LOCKED')
              .having((e) => e.waitFor, 'waitFor', const Duration(seconds: 900))));
      expect(tokens.token, isNull);
    });

    test('บัญชีถูกระงับ (PIN ถูก): ACCOUNT_SUSPENDED ไม่เก็บ token', () async {
      serve({
        '/core/auth/pin/login': (403, {'ok': false, 'error': {'code': 'ACCOUNT_SUSPENDED', 'message': 'บัญชีถูกระงับ'}}, null),
      });
      await expectLater(const CmAuthService().loginWithPin('0812345678', '908172'),
          throwsA(isA<AppError>().having((e) => e.code, 'code', 'ACCOUNT_SUSPENDED')));
      expect(tokens.token, isNull);
    });
  });

  group('ยืนยัน OTP ได้ LoginResult', () {
    test('สมัครใหม่: is_new และ has_pin=false → พาไปตั้ง PIN', () async {
      serve({
        '/core/auth/otp/verify': (200, {'ok': true, 'data': {'token': 'T-1', 'is_new': true, 'has_pin': false, 'account': account(hasPin: false)}}, null),
      });
      final result = await const CmAuthService().verifyOtp('0812345678', '12345');
      expect(result.isNew, isTrue);
      expect(result.hasPin, isFalse);
      expect((await SharedPreferences.getInstance()).getString(CmAuthService.lastPhoneKey), '0812345678');
    });

    test('ลืม PIN: ได้ pin_reset_expires_at → ตั้ง PIN ใหม่ได้ถึงเวลานั้น', () async {
      final until = DateTime.utc(2026, 11, 29, 10, 30);
      serve({
        '/core/auth/otp/verify': (200, {
          'ok': true,
          'data': {'token': 'T-2', 'is_new': false, 'has_pin': true, 'pin_reset_expires_at': until.toIso8601String(), 'account': account()},
        }, null),
      });
      final result = await const CmAuthService().verifyOtp('0812345678', '12345');
      expect(result.hasPin, isTrue);
      expect(result.pinResetUntil, until);
      expect(result.canResetPinAt(until.subtract(const Duration(minutes: 1))), isTrue);
      expect(result.canResetPinAt(until.add(const Duration(seconds: 1))), isFalse);
    });

    test('เซิร์ฟเวอร์รุ่นเก่าไม่ส่ง has_pin → ถือว่ามีแล้ว (ไม่ชวนตั้งซ้ำ)', () async {
      serve({
        '/core/auth/otp/verify': (200, {'ok': true, 'data': {'token': 'T-3', 'is_new': false, 'account': account(hasPin: null)}}, null),
      });
      expect((await const CmAuthService().verifyOtp('0812345678', '12345')).hasPin, isTrue);
    });
  });

  group('ตั้ง / เปลี่ยน PIN', () {
    test('ตั้งใหม่หลังลืม PIN: แนบ token ไม่ส่ง current_pin ได้จำนวนเครื่องที่ถูกออก', () async {
      tokens.token = 'T-RESET';
      serve({
        '/core/auth/pin/set': (200, {'ok': true, 'data': {'has_pin': true, 'mode': 'reset', 'revoked_tokens': 2}}, null),
      });
      final result = await const CmAuthService().setPin('908172', '908172');
      final sent = bodies['/api/v1/core/auth/pin/set']!;
      expect(sent['pin'], '908172');
      expect(sent['pin_confirmation'], '908172');
      expect(sent.containsKey('current_pin'), isFalse);
      expect(auths['/api/v1/core/auth/pin/set'], 'Bearer T-RESET');
      expect(result.mode, 'reset');
      expect(result.revokedTokens, 2);
    });

    test('เปลี่ยน PIN: ส่ง current_pin · ครั้งแรกไม่มี revoked_tokens ได้ 0', () async {
      tokens.token = 'T';
      serve({'/core/auth/pin/set': (200, {'ok': true, 'data': {'has_pin': true, 'mode': 'change'}}, null)});
      final result = await const CmAuthService().setPin('908172', '908172', currentPin: '564738');
      expect(bodies['/api/v1/core/auth/pin/set']!['current_pin'], '564738');
      expect(result.mode, 'change');
      expect(result.revokedTokens, 0);
    });

    test('PIN ง่าย / ต้องใส่ PIN เดิม: อ่านข้อความของช่องจาก details', () async {
      tokens.token = 'T';
      serve({
        '/core/auth/pin/set': (422, {
          'ok': false,
          'error': {
            'code': 'VALIDATION_ERROR',
            'message': 'ข้อมูลไม่ถูกต้อง',
            'details': {
              'pin': ['PIN ง่ายเกินไป'],
              'current_pin': ['กรุณาใส่ PIN เดิม'],
            },
          },
        }, null),
      });
      await expectLater(
          const CmAuthService().setPin('111111', '111111'),
          throwsA(isA<AppError>()
              .having((e) => e.code, 'code', 'VALIDATION_ERROR')
              .having((e) => e.fieldError('pin'), 'pin', 'PIN ง่ายเกินไป')
              .having((e) => e.fieldError('current_pin'), 'current_pin', 'กรุณาใส่ PIN เดิม')
              .having((e) => e.fieldError('phone'), 'phone', isNull)));
    });
  });

  group('ขอ OTP ประหยัด SMS', () {
    test('sent=false: ได้ ref เดิม รหัสเดิมยังใช้ได้อีก expires_in วินาที', () async {
      serve({
        '/core/auth/otp/request': (200, {'ok': true, 'data': {'ref': 'AB12', 'resend_in': 42, 'expires_in': 240, 'length': 5, 'sent': false}}, null),
      });
      final r = await const CmAuthService().requestOtp('0812345678');
      expect(r.sent, isFalse);
      expect(r.ref, 'AB12');
      expect(r.resendIn, 42);
      expect(r.expiresIn, 240);
    });

    test('ไม่มีช่อง sent/expires_in (เซิร์ฟเวอร์รุ่นเก่า) → ถือว่าส่งแล้ว', () async {
      serve({'/core/auth/otp/request': (200, {'ok': true, 'data': {'ref': 'X', 'resend_in': 60, 'length': 5}}, null)});
      final r = await const CmAuthService().requestOtp('0812345678');
      expect(r.sent, isTrue);
      expect(r.expiresIn, greaterThan(0));
    });

    test('คูลดาวน์: OTP_RESEND_COOLDOWN ได้เวลารอจาก details.retry_after · ไม่มี message ใช้ข้อความสำรอง', () async {
      serve({
        '/core/auth/otp/request': (429, {'ok': false, 'error': {'code': 'OTP_RESEND_COOLDOWN', 'details': {'retry_after': 75}}}, null),
      });
      await expectLater(
          const CmAuthService().requestOtp('0812345678'),
          throwsA(isA<AppError>()
              .having((e) => e.waitFor, 'waitFor', const Duration(seconds: 75))
              .having((e) => e.message, 'message', contains('รอสักครู่'))));
    });
  });

  group('เปิดแอป: สถานะ token และ has_pin', () {
    test('refreshMe คืน has_pin ของบัญชี', () async {
      tokens.token = 'T';
      serve({'/biddee/me': (200, {'ok': true, 'data': account(hasPin: false)}, null)});
      expect(await const CmAuthService().refreshMe(), isFalse);
      serve({'/biddee/me': (200, {'ok': true, 'data': account(hasPin: true)}, null)});
      expect(await const CmAuthService().refreshMe(), isTrue);
    });

    test('tokenState แยก มี / ไม่มี / อ่านไม่ได้', () async {
      tokens.token = 'T';
      expect(await const CmAuthService().tokenState(), isTrue);
      tokens.token = null;
      expect(await const CmAuthService().tokenState(), isFalse);
      tokens
        ..token = 'T'
        ..failNextReads = 1;
      expect(await const CmAuthService().tokenState(), isNull, reason: 'อ่านพลาดต้องไม่ถือว่ายังไม่ login');
    });

    test('ออกจากระบบแล้วยังจำเบอร์ล่าสุดไว้ (ไม่เก็บ PIN)', () async {
      tokens.token = 'T';
      serve({'/core/auth/logout': (200, {'ok': true, 'data': null}, null)});
      await const CmAuthService().rememberPhone('0812345678');
      await const CmAuthService().signOut();
      expect(await const CmAuthService().lastPhone(), '0812345678');
      expect(tokens.token, isNull);
    });
  });
}
