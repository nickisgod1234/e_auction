// PDPA บนเซิร์ฟเวอร์ (ข้อ S8): ถาม · ยอมรับ · ส่งไม่ได้แล้วส่งใหม่ · ไม่ยอมรับแล้วออกจากระบบ
import 'dart:convert';

import 'package:e_auction/core/api_client.dart';
import 'package:e_auction/core/cm_api.dart';
import 'package:e_auction/core/token_store.dart';
import 'package:e_auction/services/consent_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../flows/fakes.dart';

Map<String, Object?> _doc(String name, {bool needs = true, String version = '1.0', String? summary}) => {
      'document': name,
      'current_version': version,
      if (summary != null) 'summary': summary,
      'accepted': !needs,
      'needs_action': needs,
    };

Map<String, Object?> _ok(Object? data) => {'ok': true, 'data': data};

/// backend ปลอมที่จำ POST ที่ส่งมา และสลับให้เน็ตหลุดได้
class _ConsentBackend {
  _ConsentBackend(this.docs);
  List<Map<String, Object?>> docs;
  bool offline = false;
  final posts = <Map<String, dynamic>>[];
}

void main() {
  late MemoryTokenStore tokens;
  late _ConsentBackend server;

  setUp(() {
    CmApi.baseUrl = 'http://cm.test/api/v1';
    tokens = MemoryTokenStore()..token = 'T';
    TokenStore.instance = tokens;
    server = _ConsentBackend([_doc('privacy_policy'), _doc('terms'), _doc('marketing')]);
    ApiClient.instance = ApiClient(
      client: FakeBackendClient((method, url, body) {
        if (server.offline) return const FakeReply.offline();
        if (url.contains('/core/consents') && method == 'POST') {
          server.posts.add(Map<String, dynamic>.from(jsonDecode(body) as Map));
          return FakeReply(201, _ok(server.docs));
        }
        if (url.contains('/core/consents')) return FakeReply(200, _ok(server.docs));
        if (url.contains('/core/auth/logout')) return FakeReply(200, _ok(null));
        return FakeReply(404, {'ok': false, 'error': {'code': 'NOT_FOUND', 'message': 'x'}});
      }),
    );
  });

  tearDown(() {
    CmApi.baseUrl = const String.fromEnvironment('CM_API_BASE');
    ApiClient.instance = ApiClient();
  });

  test('ทางเดิม (ไม่มี cm-api) ใช้ค่าในเครื่อง', () async {
    CmApi.baseUrl = '';
    SharedPreferences.setMockInitialValues({'userConsent': true});
    expect(await const ConsentService().needsConsent(), isFalse);
    SharedPreferences.setMockInitialValues({});
    expect(await const ConsentService().needsConsent(), isTrue);
  });

  test('เซิร์ฟเวอร์บอกว่ายังไม่ยอมรับ → ต้องถาม · marketing ไม่บังคับ', () async {
    SharedPreferences.setMockInitialValues({'userConsent': true}); // ค่าในเครื่องเก่าไม่มีผล
    expect(await const ConsentService().needsConsent(), isTrue);
    server.docs = [_doc('privacy_policy', needs: false), _doc('terms', needs: false), _doc('marketing')];
    expect(await const ConsentService().needsConsent(), isFalse);
  });

  test('ข้อตกลงขึ้นรุ่น 1.1 (ยอมรับ 1.0 ไว้) → ต้องถามใหม่ และเก็บข้อความสรุปของเอกสารที่ต้องถามไว้แสดงในป๊อปอัป', () async {
    SharedPreferences.setMockInitialValues({'userConsent': true});
    server.docs = [
      _doc('privacy_policy', needs: false, summary: 'สรุปนโยบาย'),
      _doc('terms', version: '1.1', summary: 'สมาชิกรับข่าวสารเป็นค่าเริ่มต้น ปิดได้ที่ ตั้งค่า'),
      _doc('marketing', summary: 'ไม่บังคับ'),
    ];
    expect(await const ConsentService().needsConsent(), isTrue);
    expect(ConsentService.pendingSummaries, ['สมาชิกรับข่าวสารเป็นค่าเริ่มต้น ปิดได้ที่ ตั้งค่า']);
    await const ConsentService().accept();
    expect(server.posts.single, {'document': 'terms', 'version': '1.1', 'accepted': true});
  });

  test('ยอมรับ → ส่งรุ่นข้อความของเอกสารที่ต้องยอมรับขึ้นเซิร์ฟเวอร์', () async {
    SharedPreferences.setMockInitialValues({});
    server.docs = [_doc('privacy_policy', version: '2.0'), _doc('terms', needs: false), _doc('marketing')];
    await const ConsentService().accept();
    expect(server.posts, [
      {'document': 'privacy_policy', 'version': '2.0', 'accepted': true},
    ]);
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getBool('userConsent'), isTrue);
    expect(prefs.getString('consent_pending'), isNull);
  });

  test('ยอมรับตอนเน็ตหลุด → ไม่ถามซ้ำ และส่งขึ้นเซิร์ฟเวอร์เมื่อต่อได้', () async {
    SharedPreferences.setMockInitialValues({});
    server.offline = true;
    await const ConsentService().accept();
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getString('consent_pending'), isNotNull);
    expect(await const ConsentService().needsConsent(), isFalse, reason: 'ยอมรับไปแล้ว ห้ามถามซ้ำ');

    server.offline = false;
    expect(await const ConsentService().needsConsent(), isTrue,
        reason: 'ส่งแล้ว เซิร์ฟเวอร์ปลอมยังตอบว่าต้องถาม (ตรวจแค่ว่าส่งจริง)');
    expect(server.posts.map((p) => p['document']), ['privacy_policy', 'terms']);
    expect(server.posts.every((p) => p['version'] == '1.0' && p['accepted'] == true), isTrue);
    expect(prefs.getString('consent_pending'), isNull);
  });

  test('ถามเซิร์ฟเวอร์ไม่ได้ → ใช้คำตอบล่าสุดในเครื่อง ไม่กันผู้ใช้', () async {
    SharedPreferences.setMockInitialValues({'userConsent': true});
    server.offline = true;
    expect(await const ConsentService().needsConsent(), isFalse);
  });

  test('ไม่ยอมรับ → บันทึกบนเซิร์ฟเวอร์ แล้วออกจากระบบจริง', () async {
    SharedPreferences.setMockInitialValues({'token_otp': 'cm-api', 'id': '4321', 'phone_number': '0812345678'});
    await const ConsentService().decline();
    expect(server.posts.map((p) => '${p['document']}:${p['accepted']}'), ['privacy_policy:false', 'terms:false']);
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getString('token_otp'), isNull);
    expect(prefs.getString('id'), isNull);
    expect(tokens.token, isNull);
  });
}
