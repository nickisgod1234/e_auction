// หน้าโปรไฟล์ไม่ยิง API เอง: ProfileService หา URL รูปโปรไฟล์ทั้งทางเดิมและทาง cm-api
import 'dart:convert';

import 'package:e_auction/core/api_client.dart';
import 'package:e_auction/core/cm_api.dart';
import 'package:e_auction/services/profile_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  final requests = <http.Request>[];

  setUp(() {
    requests.clear();
    ApiClient.instance = ApiClient(client: MockClient((req) async {
      requests.add(req);
      return http.Response(
          jsonEncode({'success': true, 'data': {'status': 'exists', 'profile_picture': '/uploads/me.jpg', 'password': 'x'}}),
          200);
    }));
  });

  tearDown(() {
    CmApi.baseUrl = const String.fromEnvironment('CM_API_BASE');
    ApiClient.instance = ApiClient();
  });

  test('ทางเดิม: ถาม check_phone ด้วยเบอร์ในเครื่อง แล้วต่อ path เป็น URL เต็ม', () async {
    CmApi.baseUrl = '';
    SharedPreferences.setMockInitialValues({'phone_number': '0812345678'});
    final url = await ProfileService.profilePictureUrl();
    expect(requests.single.url.path, endsWith('/check_phone.php'));
    expect(jsonDecode(requests.single.body), {'phone_number': '0812345678'});
    expect(url, endsWith('/HR-API-morket/uploads/me.jpg'));
  });

  test('ทางเดิม: ไม่มีเบอร์ในเครื่อง ไม่เรียกเซิร์ฟเวอร์', () async {
    CmApi.baseUrl = '';
    SharedPreferences.setMockInitialValues({});
    expect(await ProfileService.profilePictureUrl(), isNull);
    expect(requests, isEmpty);
  });

  test('ทางเดิม: เซิร์ฟเวอร์ล่ม คืน null ไม่พัง', () async {
    CmApi.baseUrl = '';
    SharedPreferences.setMockInitialValues({'phone_number': '0812345678'});
    ApiClient.instance = ApiClient(client: MockClient((_) async => http.Response('oops', 500)));
    expect(await ProfileService.profilePictureUrl(), isNull);
  });

  test('ทาง cm-api: ใช้รูปที่บันทึกตอน login ไม่เรียกเซิร์ฟเวอร์ HR เดิม', () async {
    CmApi.baseUrl = 'http://cm.test/api/v1';
    SharedPreferences.setMockInitialValues({'phone_number': '0812345678', 'profile_picture': 'http://cm.test/a.jpg'});
    expect(await ProfileService.profilePictureUrl(), 'http://cm.test/a.jpg');
    expect(requests, isEmpty);
  });

  test('resolvePictureUrl: URL เต็มใช้ตามนั้น · path ตัด / หน้า · ว่างคืน null', () {
    expect(ProfileService.resolvePictureUrl('https://x/y.jpg', 'https://b/'), 'https://x/y.jpg');
    expect(ProfileService.resolvePictureUrl('/u/a.jpg', 'https://b/'), 'https://b/u/a.jpg');
    expect(ProfileService.resolvePictureUrl('u/a.jpg', 'https://b/'), 'https://b/u/a.jpg');
    expect(ProfileService.resolvePictureUrl('', 'https://b/'), isNull);
  });
}
