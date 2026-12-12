import 'dart:convert';

import 'package:e_auction/core/api_client.dart';
import 'package:e_auction/core/app_error.dart';
import 'package:e_auction/core/cm_api.dart';
import 'package:e_auction/core/token_store.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

void main() {
  late http.Request last;

  void reply(int status, Object body, {Map<String, String> headers = const {}}) {
    ApiClient.instance = ApiClient(
        client: MockClient((req) async {
      last = req;
      return http.Response(jsonEncode(body), status,
          headers: {'content-type': 'application/json; charset=utf-8', ...headers});
    }));
  }

  setUp(() {
    CmApi.baseUrl = 'http://cm.test/api/v1';
    TokenStore.instance = MemoryTokenStore('tok-1');
  });

  tearDown(() {
    CmApi.baseUrl = const String.fromEnvironment('CM_API_BASE');
    ApiClient.instance = ApiClient();
  });

  test('ok:true คืน data', () async {
    reply(200, {'ok': true, 'data': {'ref': 'R1'}});
    final data = await CmApi.publicCall('POST', '/core/auth/otp/request', body: {'phone': '1'});
    expect(data, {'ref': 'R1'});
    expect(last.url.toString(), 'http://cm.test/api/v1/core/auth/otp/request');
    expect(last.headers['Authorization'], isNull);
    expect(jsonDecode(last.body), {'phone': '1'});
  });

  test('call แนบ token ของผู้ใช้', () async {
    reply(200, {'ok': true, 'data': null});
    await CmApi.call('GET', '/biddee/me');
    expect(last.headers['Authorization'], 'Bearer tok-1');
  });

  test('error ของ cm-api เป็น AppError มี code ข้อความไทย และรายละเอียด', () async {
    reply(422, {
      'ok': false,
      'error': {'code': 'OTP_INVALID', 'message': 'รหัสไม่ถูกต้อง', 'details': {'attempts_left': 2}},
    });
    final err = await CmApi.publicCall('POST', '/core/auth/otp/verify').then<AppError?>((_) => null,
        onError: (Object e) => e as AppError);
    expect(err!.code, 'OTP_INVALID');
    expect(err.kind, AppErrorKind.rejected);
    expect(err.message, 'รหัสไม่ถูกต้อง');
    expect(err.details?['attempts_left'], 2);
  });

  test('401 เป็น notLoggedIn', () async {
    reply(401, {'ok': false, 'error': {'code': 'UNAUTHENTICATED', 'message': 'กรุณาเข้าสู่ระบบใหม่'}});
    expect(
        () => CmApi.call('GET', '/biddee/me'),
        throwsA(isA<AppError>()
            .having((e) => e.kind, 'kind', AppErrorKind.notLoggedIn)
            .having((e) => e.code, 'code', 'UNAUTHENTICATED')));
  });

  test('429 อ่าน Retry-After', () async {
    reply(429, {'ok': false, 'error': {'code': 'TOO_MANY_REQUESTS', 'message': 'ขอถี่เกินไป'}},
        headers: {'retry-after': '42'});
    expect(
        () => CmApi.publicCall('POST', '/core/auth/otp/request'),
        throwsA(isA<AppError>().having((e) => e.retryAfter, 'retryAfter', const Duration(seconds: 42))));
  });

  test('คำตอบที่ไม่ใช่รูปแบบ cm-api เป็น server error', () async {
    ApiClient.instance = ApiClient(client: MockClient((_) async => http.Response('<html>502</html>', 502)));
    expect(() => CmApi.call('GET', '/biddee/me'),
        throwsA(isA<AppError>().having((e) => e.kind, 'kind', AppErrorKind.server)));
  });

  test('ไม่ได้ตั้ง CM_API_BASE = ใช้ทางเดิม', () {
    CmApi.baseUrl = '';
    expect(CmApi.enabled, isFalse);
  });
}
