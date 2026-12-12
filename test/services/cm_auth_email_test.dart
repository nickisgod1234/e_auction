// ขั้น 2 · login ด้วยอีเมลที่ยืนยันแล้ว + PIN · ยืนยันอีเมลด้วยรหัส 6 หลัก · ลืม PIN ทางอีเมล (cm-api)
// อีเมล รหัส และ PIN ในไฟล์นี้เป็นค่าสมมติของ backend ปลอม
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

Map<String, dynamic> _account({bool verified = true}) => {
      'id': 1,
      'customer_id': 4321,
      'phone': '0812345678',
      'email': 'somchai@example.com',
      'email_verified': verified,
      'display_name': 'สมชาย',
      'role': 'customer',
      'is_admin': false,
      'status': 'active',
      'has_pin': true,
    };

void main() {
  final bodies = <String, Map<String, dynamic>>{};
  final auths = <String, String?>{};
  late MemoryTokenStore tokens;

  void serve(Map<String, (int, Map<String, Object?>)> routes) {
    ApiClient.instance = ApiClient(
        client: MockClient((req) async {
      bodies[req.url.path] = req.body.isEmpty ? {} : Map<String, dynamic>.from(jsonDecode(req.body) as Map);
      auths[req.url.path] = req.headers['Authorization'];
      final hit = routes.entries.firstWhere((e) => req.url.path.endsWith(e.key));
      return http.Response.bytes(utf8.encode(jsonEncode(hit.value.$2)), hit.value.$1,
          headers: {'content-type': 'application/json; charset=utf-8'});
    }));
  }

  setUp(() {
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

  test('ตรวจรูปแบบอีเมลก่อนส่ง', () {
    expect(CmAuthService.isValidEmail(' somchai@example.com '), isTrue);
    expect(CmAuthService.isValidEmail('somchai@'), isFalse);
    expect(CmAuthService.isValidEmail('somchai example.com'), isFalse);
    expect(CmAuthService.isValidEmail(''), isFalse);
  });

  test('login ด้วยอีเมล: ส่ง identifier ตัวพิมพ์เล็ก เก็บ token จำอีเมลและวิธีล่าสุด', () async {
    serve({'/core/auth/pin/login': (200, {'ok': true, 'data': {'token': 'T1', 'is_new': false, 'account': _account()}})});
    final result = await const CmAuthService().loginWithEmail(' SomChai@Example.com ', '908172');
    expect(result.hasPin, isTrue);
    expect(bodies['/api/v1/core/auth/pin/login'], {
      'app': 'biddee',
      'identifier': 'somchai@example.com',
      'pin': '908172',
      'device_name': 'BidDee app',
    });
    expect(bodies['/api/v1/core/auth/pin/login']!.containsKey('phone'), isFalse);
    expect(tokens.token, 'T1');
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getString('id'), '4321');
    expect(prefs.getString('phone_number'), '0812345678');
    expect(await const CmAuthService().lastEmail(), 'somchai@example.com');
    expect(await const CmAuthService().lastUsedEmail(), isTrue);
    expect((await CmAuthService.savedEmail()).verified, isTrue);
  });

  test('login ด้วยเบอร์หลังเคยใช้อีเมล → วิธีล่าสุดกลับเป็นเบอร์', () async {
    SharedPreferences.setMockInitialValues({CmAuthService.lastMethodKey: 'email', CmAuthService.lastEmailKey: 'a@b.co'});
    serve({'/core/auth/pin/login': (200, {'ok': true, 'data': {'token': 'T1', 'account': _account()}})});
    await const CmAuthService().loginWithPin('0812345678', '908172');
    expect(await const CmAuthService().lastUsedEmail(), isFalse);
  });

  test('อีเมลไม่มีหรือยังไม่ยืนยัน → PIN_INVALID เหมือน PIN ผิด ไม่เก็บ token', () async {
    serve({
      '/core/auth/pin/login': (422, {
        'ok': false,
        'error': {'code': 'PIN_INVALID', 'message': 'อีเมลหรือ PIN ไม่ถูกต้อง (เหลืออีก 4 ครั้ง)', 'details': {'attempts_left': 4}}
      })
    });
    final error = await const CmAuthService().loginWithEmail('x@example.com', '111222').then<AppError?>((_) => null,
        onError: (e) => e as AppError);
    expect(error!.code, 'PIN_INVALID');
    expect(error.attemptsLeft, 4);
    expect(tokens.token, isNull);
  });

  test('ขอรหัสยืนยันอีเมล: ต้องแนบ token · ได้ ref ความยาว 6 อายุ 600 วิ', () async {
    tokens.token = 'T-login';
    serve({
      '/core/auth/email/request': (200, {
        'ok': true,
        'data': {'ref': 'K7QD', 'expires_in': 600, 'resend_in': 60, 'length': 6, 'sent': true}
      })
    });
    final r = await const CmAuthService().requestEmailCode('SomChai@Example.com');
    expect(r.ref, 'K7QD');
    expect(r.length, 6);
    expect(r.expiresIn, 600);
    expect(bodies['/api/v1/core/auth/email/request'], {'email': 'somchai@example.com'});
    expect(auths['/api/v1/core/auth/email/request'], 'Bearer T-login');
  });

  test('ยืนยันอีเมลผ่าน → บันทึกอีเมลและสถานะยืนยันในเครื่อง', () async {
    tokens.token = 'T-login';
    serve({'/core/auth/email/verify': (200, {'ok': true, 'data': _account()})});
    await const CmAuthService().verifyEmail('somchai@example.com', '583920', ref: 'K7QD');
    expect(bodies['/api/v1/core/auth/email/verify'], {'email': 'somchai@example.com', 'code': '583920', 'ref': 'K7QD'});
    final saved = await CmAuthService.savedEmail();
    expect(saved.email, 'somchai@example.com');
    expect(saved.verified, isTrue);
  });

  test('ยืนยันอีเมลที่บัญชีอื่นใช้แล้ว → EMAIL_TAKEN ข้อความไทย', () async {
    tokens.token = 'T-login';
    serve({
      '/core/auth/email/verify': (409, {
        'ok': false,
        'error': {'code': 'EMAIL_TAKEN', 'message': 'อีเมลนี้ถูกใช้กับบัญชีอื่นแล้ว'}
      })
    });
    expect(
        () => const CmAuthService().verifyEmail('somchai@example.com', '583920'),
        throwsA(isA<AppError>()
            .having((e) => e.code, 'code', 'EMAIL_TAKEN')
            .having((e) => e.message, 'message', contains('บัญชีอื่น'))));
  });

  test('ลืม PIN ทางอีเมล: ขอรหัสไม่ต้อง login → ยืนยัน → เก็บ token ช่วงตั้ง PIN ใหม่', () async {
    final until = DateTime.now().add(const Duration(minutes: 30)).toUtc().toIso8601String();
    serve({
      '/core/auth/email/pin-reset/request': (200, {
        'ok': true,
        'data': {'ref': 'R9', 'expires_in': 600, 'resend_in': 60, 'length': 6, 'sent': true}
      }),
      '/core/auth/email/pin-reset/verify': (200, {
        'ok': true,
        'data': {'token': '13|abc', 'is_new': false, 'has_pin': true, 'pin_reset_expires_at': until, 'account': _account()}
      }),
    });
    const auth = CmAuthService();
    final r = await auth.requestPinResetByEmail('somchai@example.com');
    expect(auths['/api/v1/core/auth/email/pin-reset/request'], isNull);
    expect(bodies['/api/v1/core/auth/email/pin-reset/request'], {'app': 'biddee', 'email': 'somchai@example.com'});
    final result = await auth.verifyPinResetByEmail('somchai@example.com', '583920', ref: r.ref);
    expect(bodies['/api/v1/core/auth/email/pin-reset/verify']!['ref'], 'R9');
    expect(tokens.token, '13|abc');
    expect(result.canResetPinAt(DateTime.now()), isTrue);
  });
}
