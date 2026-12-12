// รับข่าวสาร/โปรโมชัน (PDPA marketing · gaps ข้อ 16 · opt-out 8 ธ.ค. 2026): ค่าเริ่มต้นรับ · เปิด/ปิดผ่าน PUT /biddee/me/marketing
import 'dart:convert';

import 'package:e_auction/core/api_client.dart';
import 'package:e_auction/core/app_error.dart';
import 'package:e_auction/core/cm_api.dart';
import 'package:e_auction/core/token_store.dart';
import 'package:e_auction/services/auth_service/cm_auth_service.dart';
import 'package:e_auction/services/consent_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../flows/fakes.dart';

void main() {
  final bodies = <String>[];
  var fail = false;

  setUp(() {
    bodies.clear();
    fail = false;
    SharedPreferences.setMockInitialValues({});
    CmApi.baseUrl = 'http://cm.test/api/v1';
    TokenStore.instance = MemoryTokenStore('T');
    ApiClient.instance = ApiClient(client: FakeBackendClient((method, url, body) {
      if (url.contains('/biddee/me/marketing') && method == 'PUT') {
        bodies.add(body);
        if (fail) return const FakeReply(503, {'ok': false, 'error': {'code': 'SERVICE_UNAVAILABLE', 'message': 'ระบบปิดปรับปรุงชั่วคราว'}});
        final optIn = (jsonDecode(body) as Map)['opt_in'] == true;
        return FakeReply(200, {'ok': true, 'data': {'marketing_opt_in': optIn, 'marketing_opt_in_at': optIn ? '2026-12-05T10:00:00+07:00' : null, 'version': '1.0'}});
      }
      return const FakeReply(404, {'ok': false, 'error': {'code': 'NOT_FOUND', 'message': 'x'}});
    }));
  });

  tearDown(() {
    CmApi.baseUrl = const String.fromEnvironment('CM_API_BASE');
    ApiClient.instance = ApiClient();
  });

  test('ไม่เคยได้ค่าจากเซิร์ฟเวอร์ = รับ (opt-out ค่าเริ่มต้นเปิด)', () async {
    expect(await const ConsentService().marketingOptIn(), isTrue);
  });

  test('เปิดรับข่าวสาร → ส่ง opt_in และจำค่าที่เซิร์ฟเวอร์ตอบ · ปิดได้', () async {
    expect(await const ConsentService().setMarketing(true), isTrue);
    expect(jsonDecode(bodies.single), {'opt_in': true});
    expect(await const ConsentService().marketingOptIn(), isTrue);
    expect(await const ConsentService().setMarketing(false), isFalse);
    expect((await SharedPreferences.getInstance()).getBool(CmAuthService.marketingOptInKey), isFalse);
  });

  test('เซิร์ฟเวอร์ไม่รับ → โยน AppError ข้อความไทย ค่าในเครื่องไม่เปลี่ยน', () async {
    fail = true;
    await expectLater(const ConsentService().setMarketing(false),
        throwsA(isA<AppError>().having((e) => e.message, 'message', 'ระบบปิดปรับปรุงชั่วคราว')));
    expect(await const ConsentService().marketingOptIn(), isTrue);
  });
}
