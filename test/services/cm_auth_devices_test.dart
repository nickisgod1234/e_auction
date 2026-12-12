// ขั้น 2 · เครื่องที่เข้าสู่ระบบ (DV): ดูรายการ token ยกเลิกทีละเครื่อง และออกจากระบบทุกเครื่อง (cm-api)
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

void main() {
  final calls = <String>[];
  late MemoryTokenStore tokens;

  void serve(Map<String, (int, Map<String, Object?>)> routes) {
    ApiClient.instance = ApiClient(
        client: MockClient((req) async {
      calls.add('${req.method} ${req.url.path}');
      final hit = routes.entries.where((e) {
        final [method, path] = e.key.split(' ');
        return req.method == method && req.url.path.endsWith(path);
      }).firstOrNull;
      if (hit == null) {
        return http.Response.bytes(utf8.encode(jsonEncode({'ok': true, 'data': {}})), 200,
            headers: {'content-type': 'application/json; charset=utf-8'});
      }
      return http.Response.bytes(utf8.encode(jsonEncode(hit.value.$2)), hit.value.$1,
          headers: {'content-type': 'application/json; charset=utf-8'});
    }));
  }

  setUp(() async {
    calls.clear();
    CmApi.baseUrl = 'http://cm.test/api/v1';
    tokens = MemoryTokenStore('T1');
    TokenStore.instance = tokens;
    SharedPreferences.setMockInitialValues({'id': '4321', 'phone_number': '0812345678', 'cm_ask_notify': 'x'});
  });

  tearDown(() {
    CmApi.baseUrl = const String.fromEnvironment('CM_API_BASE');
    ApiClient.instance = ApiClient();
  });

  test('ชื่อเครื่องที่ส่งตอน login บนเครื่องพัฒนาเป็นค่าเดิม', () {
    expect(CmAuthService.deviceName, 'BidDee app');
  });

  test('devices: แปลงรายการ token เป็นเครื่อง พร้อมบอกเครื่องนี้', () async {
    serve({
      'GET /core/auth/tokens': (200, {
        'ok': true,
        'data': [
          {'id': 9, 'device_name': 'BidDee บน iPhone/iPad', 'current': true, 'created_at': '2026-12-09T01:00:00+00:00',
            'last_used_at': '2026-12-09T02:00:00+00:00', 'expires_at': null},
          {'id': 3, 'device_name': 'BidDee app', 'current': false, 'created_at': '2026-11-01T01:00:00+00:00',
            'last_used_at': null, 'expires_at': '2027-01-01T00:00:00+00:00'},
        ]
      }),
    });
    final list = await const CmAuthService().devices();
    expect(list, hasLength(2));
    expect(list[0].id, 9);
    expect(list[0].current, isTrue);
    expect(list[0].label, 'BidDee บน iPhone/iPad');
    expect(list[0].lastUsedAt, DateTime.parse('2026-12-09T02:00:00Z').toLocal());
    expect(list[1].current, isFalse);
    expect(list[1].label, 'มือถือ (ไม่ทราบรุ่น)');
    expect(list[1].lastUsedAt, isNull);
    expect(list[1].expiresAt, isNotNull);
  });

  test('lastActiveLabel: อ่านง่าย และใช้เวลาเข้าสู่ระบบเมื่อยังไม่เคยใช้', () {
    final now = DateTime(2026, 12, 9, 12);
    DeviceSession at(DateTime? used, {DateTime? created}) =>
        DeviceSession(id: 1, deviceName: 'x', current: false, lastUsedAt: used, createdAt: created);
    expect(at(now.subtract(const Duration(seconds: 20))).lastActiveLabel(now), 'เมื่อสักครู่');
    expect(at(now.subtract(const Duration(minutes: 15))).lastActiveLabel(now), '15 นาทีที่แล้ว');
    expect(at(now.subtract(const Duration(hours: 3))).lastActiveLabel(now), '3 ชม.ที่แล้ว');
    expect(at(now.subtract(const Duration(days: 2))).lastActiveLabel(now), '2 วันที่แล้ว');
    expect(at(DateTime(2026, 11, 1)).lastActiveLabel(now), '1 พ.ย. 2569');
    expect(at(null, created: now.subtract(const Duration(minutes: 5))).lastActiveLabel(now), '5 นาทีที่แล้ว');
    expect(at(null).lastActiveLabel(now), 'ไม่ทราบเวลา');
  });

  test('revokeDevice: DELETE token ตาม id · ไม่พบได้ AppError 404', () async {
    serve({
      'DELETE /core/auth/tokens/3': (200, {'ok': true, 'data': {'revoked': true}}),
      'DELETE /core/auth/tokens/4': (404, {'ok': false, 'error': {'code': 'NOT_FOUND', 'message': 'ไม่พบข้อมูล'}}),
    });
    await const CmAuthService().revokeDevice(3);
    expect(calls, contains('DELETE /api/v1/core/auth/tokens/3'));
    final error = await const CmAuthService().revokeDevice(4).then<AppError?>((_) => null, onError: (e) => e as AppError);
    expect(error?.statusCode, 404);
    expect(await tokens.read(), 'T1', reason: 'ยกเลิกเครื่องอื่นไม่ล้าง token ของเครื่องนี้');
  });

  test('logoutAllDevices: เรียก logout-all แล้วล้าง token และข้อมูลผู้ใช้ ไม่เรียก logout ซ้ำ', () async {
    serve({'POST /core/auth/logout-all': (200, {'ok': true, 'data': {'revoked': 3}})});
    final revoked = await const CmAuthService().logoutAllDevices();
    expect(revoked, 3);
    expect(calls, contains('POST /api/v1/core/auth/logout-all'));
    expect(calls, isNot(contains('POST /api/v1/core/auth/logout')));
    expect(await tokens.read(), isNull);
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getString('id'), isNull);
  });

  test('logoutAllDevices: เซิร์ฟเวอร์ไม่สำเร็จ throw และยังอยู่ในระบบ', () async {
    serve({'POST /core/auth/logout-all': (500, {'ok': false, 'error': {'code': 'SERVER_ERROR', 'message': 'x'}})});
    await expectLater(const CmAuthService().logoutAllDevices(), throwsA(isA<AppError>()));
    expect(await tokens.read(), 'T1');
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getString('id'), '4321');
  });
}
