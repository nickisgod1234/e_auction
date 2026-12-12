import 'dart:convert';

import 'package:e_auction/core/api_client.dart';
import 'package:e_auction/core/app_error.dart';
import 'package:e_auction/core/cm_api.dart';
import 'package:e_auction/core/token_store.dart';
import 'package:e_auction/services/app_theme_service.dart';
import 'package:e_auction/theme/app_theme.dart';
import 'package:e_auction/theme/theme_controller.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  final calls = <http.Request>[];

  void server(Object? data, {int status = 200, bool offline = false}) {
    ApiClient.instance = ApiClient(
        client: MockClient((req) async {
      calls.add(req);
      if (offline) throw http.ClientException('offline');
      final body = status < 300
          ? {'ok': true, 'data': data}
          : {
              'ok': false,
              'error': {'code': status == 403 ? 'FORBIDDEN' : 'NOT_FOUND', 'message': 'เฉพาะผู้ดูแลระบบ'}
            };
      return http.Response(jsonEncode(body), status,
          headers: {'content-type': 'application/json; charset=utf-8'});
    }));
  }

  setUp(() {
    calls.clear();
    SharedPreferences.setMockInitialValues({});
    TokenStore.instance = MemoryTokenStore();
    CmApi.baseUrl = 'http://cm.test/api/v1';
  });

  tearDown(() {
    CmApi.baseUrl = const String.fromEnvironment('CM_API_BASE');
    ApiClient.instance = ApiClient();
  });

  test('ไม่มีค่าอะไรเลย = แบบปัจจุบัน', () async {
    final c = ThemeController();
    await c.load();
    expect(c.effective, AppThemeId.current);
    expect(c.userChoice, isNull);
  });

  test('ค่าเริ่มต้นจากเซิร์ฟเวอร์ใช้เมื่อผู้ใช้ไม่ได้เลือก · เก็บไว้ใช้ตอนออฟไลน์', () async {
    server({'app': 'biddee', 'default_theme': 'noir', 'themes': ['current', 'noir', 'ivory', 'navy']});
    final c = ThemeController();
    await c.load();
    await c.refresh();
    expect(c.effective, AppThemeId.noir);
    expect(calls.single.url.toString(), 'http://cm.test/api/v1/core/app-config?app=biddee');
    expect(calls.single.headers.containsKey('Authorization'), isFalse);

    // เปิดแอปครั้งใหม่ ออฟไลน์ ยังเป็น noir จากค่าในเครื่อง
    server(null, offline: true);
    final next = ThemeController();
    await next.load();
    await next.refresh();
    expect(next.effective, AppThemeId.noir);
  });

  test('ผู้ใช้เลือกเองชนะค่าเริ่มต้น · เลือก "ค่าเริ่มต้นของระบบ" แล้วกลับไปใช้ของแอดมิน', () async {
    server({'default_theme': 'ivory'});
    final c = ThemeController();
    await c.load();
    await c.refresh();
    await c.choose(AppThemeId.navy);
    expect(c.effective, AppThemeId.navy);
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getString(AppThemeService.userKey), 'navy');

    await c.choose(null);
    expect(c.effective, AppThemeId.ivory);
    expect(prefs.getString(AppThemeService.userKey), isNull);
  });

  test('ค่าเพี้ยน / endpoint ยังไม่ขึ้น (404) = แบบปัจจุบัน ไม่ล้ม', () async {
    server({'default_theme': 'pink'});
    final c = ThemeController();
    await c.refresh();
    expect(c.effective, AppThemeId.current);

    server(null, status: 404);
    await c.refresh();
    expect(c.effective, AppThemeId.current);
  });

  test('ทางเดิม (ไม่มี CM_API_BASE) ไม่เรียก cm-api', () async {
    CmApi.baseUrl = '';
    server({'default_theme': 'noir'});
    final c = ThemeController();
    await c.refresh();
    expect(calls, isEmpty);
    expect(c.effective, AppThemeId.current);
  });

  test('แอดมินอ่าน/ตั้งธีมเริ่มต้น แนบ token · ไม่ใช่แอดมินได้ AppError', () async {
    await TokenStore.instance.write('tok');
    server({
      'theme': {'default_theme': 'navy', 'themes': ['current', 'noir', 'ivory', 'navy']}
    });
    expect(await AppThemeService.adminReadDefault(), AppThemeId.navy);
    expect(calls.last.headers['Authorization'], 'Bearer tok');

    server({'default_theme': 'noir', 'updated_at': '2026-12-02T10:00:00+07:00'});
    expect(await AppThemeService.adminSetDefault(AppThemeId.noir), AppThemeId.noir);
    expect(calls.last.method, 'PUT');
    expect(calls.last.url.path, '/api/v1/biddee/admin/settings/theme');
    expect(jsonDecode(calls.last.body), {'default_theme': 'noir'});
    expect(await AppThemeService.readCachedDefault(), AppThemeId.noir);

    server(null, status: 403);
    expect(() => AppThemeService.adminSetDefault(AppThemeId.ivory), throwsA(isA<AppError>()));
  });

  test('ธีมทั้ง 4 แบบสร้างได้ · ฟอนต์ Prompt · noir เป็นธีมมืด ตัวอักษรอ่านได้บนพื้น', () {
    for (final id in AppThemeId.values) {
      final t = AppTheme.build(id);
      final p = t.extension<BidPalette>()!;
      expect(t.textTheme.bodyMedium!.fontFamily, contains('Prompt'));
      expect(t.scaffoldBackgroundColor, p.bg);
      // ตัวอักษรกับพื้นต้องต่างกันพอ (contrast อย่างน้อย 4.5:1)
      double lum(Color c) => c.computeLuminance();
      double ratio(Color a, Color b) {
        final x = lum(a), y = lum(b);
        return (x > y ? x + .05 : y + .05) / (x > y ? y + .05 : x + .05);
      }

      expect(ratio(p.text, p.bg), greaterThan(4.5), reason: '${id.key} text/bg');
      expect(ratio(p.text, p.surface), greaterThan(4.5), reason: '${id.key} text/surface');
      // แถบหัว/ปุ่มเป็นตัวอักษรใหญ่ตัวหนา เกณฑ์ 3:1 (แบบปัจจุบันฟ้า #2196F3 + ขาว ได้ราว 3.1)
      expect(ratio(p.onHeader, p.header), greaterThan(3), reason: '${id.key} header');
      expect(ratio(p.onPrimary, p.primary), greaterThan(3), reason: '${id.key} button');
      expect(ratio(p.muted, p.surface), greaterThan(3), reason: '${id.key} muted');
    }
    expect(AppTheme.build(AppThemeId.noir).brightness, Brightness.dark);
    expect(AppTheme.build(AppThemeId.ivory).brightness, Brightness.light);
  });
}
