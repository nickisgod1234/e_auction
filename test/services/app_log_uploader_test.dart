import 'dart:convert';

import 'package:e_auction/core/api_client.dart';
import 'package:e_auction/core/cm_api.dart';
import 'package:e_auction/core/token_store.dart';
import 'package:e_auction/services/app_log_uploader.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final bodies = <Map<String, dynamic>>[];
  final headers = <Map<String, String>>[];
  var status = 202;

  setUp(() {
    bodies.clear();
    headers.clear();
    status = 202;
    SharedPreferences.setMockInitialValues({});
    PackageInfo.setMockInitialValues(
        appName: 'e_auction', packageName: 'p', version: '1.1.1', buildNumber: '24', buildSignature: '');
    CmApi.baseUrl = 'http://cm.test/api/v1';
    TokenStore.instance = MemoryTokenStore();
    ApiClient.instance = ApiClient(
        client: MockClient((req) async {
      bodies.add(jsonDecode(req.body) as Map<String, dynamic>);
      headers.add(req.headers);
      final ok = status < 300;
      return http.Response(
          jsonEncode(ok
              ? {'ok': true, 'data': {'accepted': 1}}
              : {'ok': false, 'error': {'code': 'TOO_MANY_REQUESTS', 'message': 'ถี่ไป'}}),
          status,
          headers: {'content-type': 'application/json'});
    }));
    AppLogUploader.instance = AppLogUploader();
  });

  tearDown(() {
    CmApi.baseUrl = const String.fromEnvironment('CM_API_BASE');
    ApiClient.instance = ApiClient();
  });

  test('เก็บเข้าคิว ปิดบังเบอร์โทร แล้วส่งเป็นชุดพร้อมข้อมูลเครื่อง', () async {
    final up = AppLogUploader.instance;
    await up.add('error', 'โหลดข้อมูลของ 0812345678 ไม่ได้', stack: StackTrace.fromString('#0 main'));
    expect(await up.pendingCount(), 1);
    expect(await up.flush(), 1);
    expect(await up.pendingCount(), 0);
    final body = bodies.single;
    expect(body['app'], 'biddee');
    expect(body['app_version'], '1.1.1');
    expect(body['device_id'], isNotEmpty);
    final log = (body['logs'] as List).single as Map;
    expect(log['level'], 'error');
    expect(log['message'], contains('******5678'));
    expect(log['message'], isNot(contains('0812345678')));
    expect(headers.single['Authorization'], isNull, reason: 'ยังไม่ login ไม่แนบ token');
  });

  test('ส่งไม่ได้ (429) เก็บไว้รอบหน้า', () async {
    status = 429;
    final up = AppLogUploader.instance;
    await up.add('error', 'x');
    expect(await up.flush(), 0);
    expect(await up.pendingCount(), 1);
    status = 202;
    expect(await up.flush(), 1);
  });

  test('ส่งเป็นชุดละไม่เกิน 50 และคิวไม่เกิน 500', () async {
    final up = AppLogUploader.instance;
    for (var i = 0; i < 520; i++) {
      await up.add('warning', 'w$i');
    }
    expect(await up.pendingCount(), 500);
    expect(await up.flush(), 500);
    expect(bodies.length, 10);
    expect(bodies.every((b) => (b['logs'] as List).length <= 50), isTrue);
  });

  test('login แล้วแนบ token · ไม่ได้ใช้ cm-api ไม่เก็บอะไร', () async {
    TokenStore.instance = MemoryTokenStore('T-1');
    final up = AppLogUploader.instance;
    await up.add('error', 'y');
    await up.flush();
    expect(headers.single['Authorization'], 'Bearer T-1');

    CmApi.baseUrl = '';
    await up.add('error', 'z');
    expect(await up.pendingCount(), 0);
  });
}
