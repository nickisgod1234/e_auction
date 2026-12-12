import 'dart:convert';

import 'package:e_auction/core/api_client.dart';
import 'package:e_auction/core/app_error.dart';
import 'package:e_auction/core/cm_api.dart';
import 'package:e_auction/core/token_store.dart';
import 'package:e_auction/services/auth_service/cm_auth_service.dart';
import 'package:e_auction/utils/user_data_manager.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

Map<String, dynamic> account({Object? customerId = 4321, bool admin = false}) => {
      'id': 1,
      'customer_id': customerId,
      'phone': '0812345678',
      'display_name': 'สมชาย ใจดี',
      'email': 'a@b.c',
      'customer_type': 'individual',
      'role': admin ? 'admin' : 'customer',
      'is_admin': admin,
      'status': 'active',
      'profile_complete': true,
      'address': {'address_line': '1 ถนนสุขุมวิท'},
    };

void main() {
  final calls = <String>[];
  late MemoryTokenStore tokens;

  void serve(Map<String, Object> routes) {
    ApiClient.instance = ApiClient(
        client: MockClient((req) async {
      calls.add('${req.method} ${req.url.path}');
      final hit = routes.entries.firstWhere((e) => req.url.path.endsWith(e.key),
          orElse: () => const MapEntry('', {'ok': false, 'error': {'code': 'NOT_FOUND', 'message': 'ไม่พบ'}}));
      final body = hit.value as Map;
      final status = body['__status'] as int? ?? (body['ok'] == true ? 200 : 422);
      return http.Response(jsonEncode(body..remove('__status')), status,
          headers: {'content-type': 'application/json; charset=utf-8'});
    }));
  }

  setUp(() {
    calls.clear();
    CmApi.baseUrl = 'http://cm.test/api/v1';
    tokens = MemoryTokenStore();
    TokenStore.instance = tokens;
    SharedPreferences.setMockInitialValues({});
  });

  tearDown(() {
    CmApi.baseUrl = const String.fromEnvironment('CM_API_BASE');
    ApiClient.instance = ApiClient();
  });

  test('ยืนยัน OTP ผ่าน: เก็บ token ใน TokenStore และข้อมูลผู้ใช้ด้วยคีย์เดิม', () async {
    serve({
      '/core/auth/otp/verify': {
        'ok': true,
        'data': {'token': 'T-1', 'is_new': true, 'account': account(admin: true)},
      },
    });
    final result = await const CmAuthService().verifyOtp('0812345678', '12345', ref: 'R1');
    expect(result.isNew, isTrue);
    expect(tokens.token, 'T-1');
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getString('id'), '4321');
    expect(prefs.getString('phone_number'), '0812345678');
    expect(prefs.getBool('is_admin'), isTrue);
    expect(prefs.getString('name'), 'สมชาย ใจดี');
    expect(prefs.getString('token_otp'), CmAuthService.tokenMarker, reason: 'ห้ามเก็บ token จริงใน SharedPreferences');
    expect(prefs.getString('password'), isNull);
  });

  test('บัญชีไม่มี customer_id: ไม่บันทึกอะไร และแจ้งผู้ใช้', () async {
    serve({
      '/core/auth/otp/verify': {
        'ok': true,
        'data': {'token': 'T-2', 'is_new': true, 'account': account(customerId: null)},
      },
    });
    await expectLater(const CmAuthService().verifyOtp('0812345678', '12345'),
        throwsA(isA<AppError>().having((e) => e.kind, 'kind', AppErrorKind.rejected)));
    expect(tokens.token, isNull);
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getString('id'), isNull);
  });

  test('รหัสผิด: ส่ง error ของเซิร์ฟเวอร์ต่อ ไม่บันทึกอะไร', () async {
    serve({
      '/core/auth/otp/verify': {
        'ok': false,
        'error': {'code': 'OTP_INVALID', 'message': 'รหัสไม่ถูกต้อง เหลืออีก 2 ครั้ง', 'details': {'attempts_left': 2}},
      },
    });
    await expectLater(const CmAuthService().verifyOtp('0812345678', '00000'),
        throwsA(isA<AppError>().having((e) => e.code, 'code', 'OTP_INVALID')));
    expect(tokens.token, isNull);
  });

  test('refreshMe อัปเดตข้อมูลในเครื่อง · 401 ส่งต่อเป็น notLoggedIn', () async {
    tokens.token = 'T-3';
    serve({'/biddee/me': {'ok': true, 'data': account(customerId: 99)}});
    await const CmAuthService().refreshMe();
    expect((await SharedPreferences.getInstance()).getString('id'), '99');

    serve({'/biddee/me': {'__status': 401, 'ok': false, 'error': {'code': 'UNAUTHENTICATED', 'message': 'เข้าสู่ระบบใหม่'}}});
    await expectLater(const CmAuthService().refreshMe(),
        throwsA(isA<AppError>().having((e) => e.kind, 'kind', AppErrorKind.notLoggedIn)));
  });

  test('logout เพิกถอนบนเซิร์ฟเวอร์และล้าง token · เน็ตไม่ได้ก็ยังล้าง', () async {
    tokens.token = 'T-4';
    serve({'/core/auth/logout': {'ok': true, 'data': null}});
    await const CmAuthService().logout();
    expect(calls, contains('POST /api/v1/core/auth/logout'));
    expect(tokens.token, isNull);

    tokens.token = 'T-5';
    ApiClient.instance = ApiClient(client: MockClient((_) async => throw http.ClientException('offline')));
    await const CmAuthService().logout();
    expect(tokens.token, isNull);
  });

  test('ขอ OTP ได้เลขอ้างอิงและเวลารอ', () async {
    serve({'/core/auth/otp/request': {'ok': true, 'data': {'ref': 'AB12', 'resend_in': 60, 'length': 5}}});
    final r = await const CmAuthService().requestOtp('0812345678');
    expect(r.ref, 'AB12');
    expect(r.resendIn, 60);
    expect(r.length, 5);
  });

  test('ทางเดิม: ไม่เก็บรหัสผ่านลงเครื่อง และลบที่รุ่นเก่าเคยเก็บไว้ (⚠3)', () async {
    SharedPreferences.setMockInitialValues({'password': 'old-secret'});
    await UserDataManager.saveUserData({
      'id': '1',
      'phone_number': '0812345678',
      'token_otp': 'x',
      'password': 'from-check-phone',
    });
    expect((await SharedPreferences.getInstance()).getString('password'), isNull);
  });

  test('signOut ล้างข้อมูลผู้ใช้และ token แต่เก็บค่าอื่นของแอปไว้', () async {
    SharedPreferences.setMockInitialValues({'id': '1', 'phone_number': '0812345678', 'notify_asked_count': 2});
    tokens.token = 'T-6';
    serve({'/core/auth/logout': {'ok': true, 'data': null}});
    await const CmAuthService().signOut();
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getString('id'), isNull);
    expect(prefs.getInt('notify_asked_count'), 2);
    expect(tokens.token, isNull);
  });

  test('ฟอร์มผู้ชนะ: บันทึกชื่อ/ที่อยู่ผ่าน PUT /biddee/me ด้วยคีย์ของ save_user เดิม', () async {
    tokens.token = 'T';
    Map<String, dynamic>? sent;
    ApiClient.instance = ApiClient(client: MockClient((req) async {
      calls.add('${req.method} ${req.url.path}');
      sent = jsonDecode(req.body) as Map<String, dynamic>;
      final acc = {
        ...account(),
        'first_name': 'สมชาย',
        'last_name': 'ใจดี มาก',
        'address': {'address_line': '1/2 ถ.สุขุมวิท', 'province_id': 10, 'district_id': 1001, 'sub_district_id': 100101, 'postal_code': '10110'},
      };
      return http.Response.bytes(utf8.encode(jsonEncode({'ok': true, 'data': acc})), 200,
          headers: {'content-type': 'application/json; charset=utf-8'});
    }));
    final result = await const CmAuthService().saveLegacyProfile({
      'customer_id': '9999', // ไม่ส่งไป เซิร์ฟเวอร์ใช้ token
      'fullname': 'สมชาย ใจดี มาก',
      'addr': '1/2 ถ.สุขุมวิท',
      'province_id': '10',
      'district_id': '1001',
      'sub_district_id': '100101',
      'postal_code': '10110',
      'email': '',
    });
    expect(calls.last, 'PUT /api/v1/biddee/me');
    expect(sent!['first_name'], 'สมชาย');
    expect(sent!['last_name'], 'ใจดี มาก');
    expect(sent!['address_line'], '1/2 ถ.สุขุมวิท');
    expect(sent!['province_id'], 10);
    expect(sent!.containsKey('customer_id'), isFalse);
    expect(sent!.containsKey('email'), isFalse, reason: 'ช่องว่างไม่ส่ง');
    expect(sent!['soi'], isNull, reason: 'ไม่มีซอย ส่ง null (ล้างค่า) แบบหมู่/ถนน');
    expect(result['success'], isTrue);
    expect(result['data']['fullname'], 'สมชาย ใจดี มาก');
    expect(result['data']['province_id'], '10');
  });
}
