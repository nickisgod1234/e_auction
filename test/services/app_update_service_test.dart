import 'dart:convert';

import 'package:e_auction/core/api_client.dart';
import 'package:e_auction/core/cm_api.dart';
import 'package:e_auction/services/app_update_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  final calls = <Uri>[];

  void server(Object? data, {int status = 200, bool offline = false}) {
    ApiClient.instance = ApiClient(
        client: MockClient((req) async {
      calls.add(req.url);
      if (offline) throw http.ClientException('offline');
      return http.Response(jsonEncode({'ok': status < 300, 'data': data}), status,
          headers: {'content-type': 'application/json; charset=utf-8'});
    }));
  }

  setUp(() {
    calls.clear();
    SharedPreferences.setMockInitialValues({});
    CmApi.baseUrl = 'http://cm.test/api/v1';
    AppUpdateService.currentVersion = () async => '1.1.1';
    AppUpdateService.platform = () => 'ios';
  });

  tearDown(() {
    CmApi.baseUrl = const String.fromEnvironment('CM_API_BASE');
    ApiClient.instance = ApiClient();
  });

  test('ทางเดิม (ไม่มี CM_API_BASE) ไม่ถามอะไร ไม่บังคับ', () async {
    CmApi.baseUrl = '';
    server({'min_version': '9.0.0'});
    final s = await AppUpdateService.check();
    expect(s.level, AppUpdateLevel.none);
    expect(calls, isEmpty);
  });

  test('ต่ำกว่าขั้นต่ำ = บังคับ · ส่ง platform', () async {
    server({'min_version': '1.1.2', 'latest_version': '1.2.0', 'store_url': 'https://apps.apple.com/app/id1', 'message': 'ย้ายระบบ'});
    final s = await AppUpdateService.check();
    expect(s.level, AppUpdateLevel.required);
    expect(s.storeUrl, 'https://apps.apple.com/app/id1');
    expect(s.message, 'ย้ายระบบ');
    expect(calls.single.toString(), 'http://cm.test/api/v1/core/app-version?platform=ios');
  });

  test('ต่ำกว่าล่าสุดแต่ไม่ต่ำกว่าขั้นต่ำ = แนะนำ · ปิดแล้วไม่แนะนำซ้ำจนกว่าจะมีเวอร์ชันใหม่', () async {
    server({'min_version': '1.1.1', 'latest_version': '1.2.0'});
    final s = await AppUpdateService.check();
    expect(s.level, AppUpdateLevel.recommended);
    expect(await AppUpdateService.shouldShowRecommended(s), isTrue);
    await AppUpdateService.dismissRecommended(s);
    expect(await AppUpdateService.shouldShowRecommended(s), isFalse);

    server({'min_version': null, 'latest_version': '1.3.0'});
    expect(await AppUpdateService.shouldShowRecommended(await AppUpdateService.check()), isTrue);
  });

  test('ล่าสุดแล้ว / ไม่ได้ตั้ง / ถามไม่ได้ / เซิร์ฟเวอร์ error = ไม่บล็อก', () async {
    server({'min_version': '1.1.1', 'latest_version': '1.1.1'});
    expect((await AppUpdateService.check()).level, AppUpdateLevel.none);
    server({'min_version': null, 'latest_version': null});
    expect((await AppUpdateService.check()).level, AppUpdateLevel.none);
    server(null, offline: true);
    expect((await AppUpdateService.check()).level, AppUpdateLevel.none);
    server(null, status: 500);
    expect((await AppUpdateService.check()).level, AppUpdateLevel.none);
  });

  test('อ่านเวอร์ชันแอปไม่ได้ = ไม่บล็อก', () async {
    AppUpdateService.currentVersion = () async => throw Exception('no plugin');
    server({'min_version': '9.0.0'});
    expect((await AppUpdateService.check()).level, AppUpdateLevel.none);
  });

  test('เทียบเวอร์ชันเป็นตัวเลขทีละส่วน', () {
    expect(AppUpdateService.compare('1.10.0', '1.9.9'), greaterThan(0));
    expect(AppUpdateService.compare('1.1', '1.1.0'), 0);
    expect(AppUpdateService.compare('1.1.1', '1.1.2'), lessThan(0));
    expect(AppUpdateService.compare('1.1.1+24', '1.1.1'), 0);
    expect(AppUpdateService.compare('2.0.0', '10.0.0'), lessThan(0));
  });
}
