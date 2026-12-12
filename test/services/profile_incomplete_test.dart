// สัญญา cm-api ที่เปลี่ยน 30 พ.ย. 2026: เสนอราคา/จอง/ลงขายต้องกรอกโปรไฟล์ครบ ไม่ครบได้ 403 PROFILE_INCOMPLETE
// แอปจำสถานะจากบัญชี (profile_complete) ถามชื่อก่อนส่ง และบันทึกชื่อด้วย PUT /biddee/me
import 'dart:convert';

import 'package:e_auction/core/api_client.dart';
import 'package:e_auction/core/cm_api.dart';
import 'package:e_auction/core/token_store.dart';
import 'package:e_auction/services/auth_service/cm_auth_service.dart';
import 'package:e_auction/services/bid_service.dart';
import 'package:e_auction/views/first_page/widgets/complete_profile_dialog.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  final now = DateTime(2026, 11, 22, 12);
  final live = {
    'auction_start_date': now.subtract(const Duration(hours: 1)).toIso8601String(),
    'auction_end_date': now.add(const Duration(hours: 1)).toIso8601String(),
  };
  final requests = <http.Request>[];

  void server(int status, Object body) {
    ApiClient.instance = ApiClient(
        client: MockClient((req) async {
      requests.add(req);
      return http.Response(jsonEncode(body), status, headers: {'content-type': 'application/json; charset=utf-8'});
    }));
  }

  setUp(() {
    requests.clear();
    CmApi.baseUrl = 'http://cm.test/api/v1';
    TokenStore.instance = MemoryTokenStore('tok');
  });

  tearDown(() {
    CmApi.baseUrl = const String.fromEnvironment('CM_API_BASE');
    ApiClient.instance = ApiClient();
  });

  test('ทาง cm-api โปรไฟล์ไม่ครบ → BidBlock.profileIncomplete · ครบ/ไม่รู้ → ผ่าน · ทางเดิมไม่ตรวจ', () async {
    SharedPreferences.setMockInitialValues({'id': '1794', CmAuthService.profileCompleteKey: false});
    expect(await BidService.check(live, now: now), BidBlock.profileIncomplete);
    expect(BidService.message(BidBlock.profileIncomplete), contains('ชื่อ'));

    SharedPreferences.setMockInitialValues({'id': '1794', CmAuthService.profileCompleteKey: true});
    expect(await BidService.check(live, now: now), isNull);
    SharedPreferences.setMockInitialValues({'id': '1794'});
    expect(await BidService.check(live, now: now), isNull);

    CmApi.baseUrl = '';
    SharedPreferences.setMockInitialValues({'id': '1794', CmAuthService.profileCompleteKey: false});
    expect(await BidService.check(live, now: now), isNull);
  });

  test('หมดเวลามาก่อนโปรไฟล์ (ไม่ถามชื่อในประมูลที่ปิดแล้ว)', () async {
    SharedPreferences.setMockInitialValues({'id': '1794', CmAuthService.profileCompleteKey: false});
    expect(await BidService.check({'auction_end_date': now.toIso8601String()}, now: now), BidBlock.ended);
  });

  test('เซิร์ฟเวอร์ตอบ 403 PROFILE_INCOMPLETE ตอนเสนอราคา/จอง → ไม่รับพร้อมรหัส และจำว่าโปรไฟล์ไม่ครบ', () async {
    SharedPreferences.setMockInitialValues({'id': '1794', CmAuthService.profileCompleteKey: true});
    server(403, {'ok': false, 'error': {'code': 'PROFILE_INCOMPLETE', 'message': 'กรุณากรอกข้อมูลสมาชิกให้ครบก่อนร่วมประมูล'}});
    final r = await const BidService()
        .place(quotationId: '7', minimumIncrease: '10', bidAmount: '200', bidderId: '1794', bidderName: 'x');
    expect(r.success, isFalse);
    expect(r.code, 'PROFILE_INCOMPLETE');
    expect(r.message, 'กรุณากรอกข้อมูลสมาชิกให้ครบก่อนร่วมประมูล');
    expect((await SharedPreferences.getInstance()).getBool(CmAuthService.profileCompleteKey), isFalse);

    await expectLater(
        const BidService().reserve(quotationId: '9', quantity: 1, price: 100, bidderId: '1794', bidderName: 'x'),
        throwsA(isA<ReservationRejected>().having((e) => e.code, 'code', 'PROFILE_INCOMPLETE')));
  });

  testWidgets('ฟอร์มกรอกชื่อ: ชื่อว่างไม่ส่ง · บันทึกแล้ว PUT /biddee/me และโปรไฟล์ครบ', (tester) async {
    SharedPreferences.setMockInitialValues({'id': '1794', CmAuthService.profileCompleteKey: false});
    server(200, {
      'ok': true,
      'data': {'customer_id': 1794, 'phone': '0811111111', 'first_name': 'สมชาย', 'last_name': 'ใจดี', 'display_name': 'สมชาย ใจดี', 'profile_complete': true},
    });
    bool? saved;
    await tester.pumpWidget(MaterialApp(
      home: Builder(
        builder: (context) => TextButton(
          onPressed: () async => saved = await showCompleteProfileDialog(context),
          child: const Text('เปิด'),
        ),
      ),
    ));
    await tester.tap(find.text('เปิด'));
    await tester.pumpAndSettle();
    expect(find.text('กรอกชื่อก่อนร่วมประมูล'), findsOneWidget);

    await tester.tap(find.text('บันทึก'));
    await tester.pumpAndSettle();
    expect(find.text('กรุณากรอกชื่อ'), findsOneWidget);
    expect(requests, isEmpty);

    await tester.enterText(find.byKey(const Key('profile-first-name')), 'สมชาย');
    await tester.enterText(find.byKey(const Key('profile-last-name')), 'ใจดี');
    await tester.tap(find.text('บันทึก'));
    await tester.pumpAndSettle();

    expect(saved, isTrue);
    expect(requests.single.method, 'PUT');
    expect(requests.single.url.path, '/api/v1/biddee/me');
    expect(jsonDecode(requests.single.body), {'first_name': 'สมชาย', 'last_name': 'ใจดี'});
    expect((await SharedPreferences.getInstance()).getBool(CmAuthService.profileCompleteKey), isTrue);
  });
}
