// ที่อยู่ทาง cm-api: GET /core/thai-addresses · เก็บในเครื่องพร้อม ETag · 304 ใช้ของในเครื่อง · เน็ตหลุดใช้ของในเครื่อง
import 'dart:convert';
import 'dart:io';

import 'package:e_auction/core/api_client.dart';
import 'package:e_auction/core/app_error.dart';
import 'package:e_auction/core/cm_api.dart';
import 'package:e_auction/services/auth_service/auth_service.dart';
import 'package:e_auction/services/thai_address_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

const _tree = [
  {
    'id': 10,
    'name_th': 'กรุงเทพมหานคร',
    'name_en': 'Bangkok',
    'districts': [
      {
        'id': 1001,
        'name_th': 'พระนคร',
        'name_en': 'Phra Nakhon',
        'sub_districts': [
          {'id': 100101, 'name_th': 'พระบรมมหาราชวัง', 'name_en': 'Phra Borom', 'zip_code': '10200'},
        ],
      },
    ],
  },
];

void main() {
  late Directory dir;
  final requests = <http.Request>[];

  setUp(() {
    requests.clear();
    dir = Directory.systemTemp.createTempSync('thai_addr');
    ThaiAddressService.cacheDir = dir;
    ThaiAddressService.resetMemory();
    CmApi.baseUrl = 'http://cm.test/api/v1';
  });

  tearDown(() {
    dir.deleteSync(recursive: true);
    ThaiAddressService.cacheDir = null;
    ThaiAddressService.resetMemory();
    CmApi.baseUrl = const String.fromEnvironment('CM_API_BASE');
    ApiClient.instance = ApiClient();
  });

  void serve(http.Response Function(http.Request req) reply) {
    ApiClient.instance = ApiClient(client: MockClient((req) async {
      requests.add(req);
      return reply(req);
    }));
  }

  http.Response ok() => http.Response(jsonEncode({'ok': true, 'data': _tree}), 200,
      headers: {'content-type': 'application/json; charset=utf-8', 'etag': '"v1"'});

  test('AuthService.getAddressData ทาง cm-api เรียก /core/thai-addresses ไม่แนบ token ได้ต้นไม้ชื่อช่องเดิม', () async {
    serve((_) => ok());
    final data = await AuthService(baseUrl: 'http://legacy.test').getAddressData();
    expect(requests.single.url.toString(), 'http://cm.test/api/v1/core/thai-addresses');
    expect(requests.single.headers.containsKey('Authorization'), isFalse);
    expect(data.single['name_th'], 'กรุงเทพมหานคร');
    final sub = ((data.single['districts'] as List).single as Map)['sub_districts'] as List;
    expect((sub.single as Map)['zip_code'].toString(), '10200');
  });

  test('ในรอบเปิดแอปเดียวกันโหลดครั้งเดียว', () async {
    serve((_) => ok());
    await ThaiAddressService.load();
    await ThaiAddressService.load();
    expect(requests, hasLength(1));
  });

  test('เปิดแอปครั้งถัดไป: ส่ง If-None-Match ได้ 304 → ใช้ของในเครื่อง', () async {
    serve((_) => ok());
    await ThaiAddressService.load();
    ThaiAddressService.resetMemory(); // เหมือนเปิดแอปใหม่
    serve((req) => http.Response('', 304));
    final data = await ThaiAddressService.load();
    expect(requests.last.headers['If-None-Match'], '"v1"');
    expect(data.single['id'], 10);
  });

  test('เน็ตหลุดแต่มีของในเครื่อง ใช้ของในเครื่อง · ไม่มีของในเครื่องโยน AppError', () async {
    serve((_) => ok());
    await ThaiAddressService.load();
    ThaiAddressService.resetMemory();
    serve((_) => throw http.ClientException('Failed host lookup'));
    expect((await ThaiAddressService.load()).single['id'], 10);

    ThaiAddressService.resetMemory();
    File('${dir.path}/thai_addresses.json').deleteSync();
    await expectLater(ThaiAddressService.load(), throwsA(isA<AppError>()));
  });

  test('เซิร์ฟเวอร์ตอบ error ไม่บันทึกทับของเดิม', () async {
    serve((_) => http.Response(jsonEncode({'ok': false, 'error': {'code': 'X', 'message': 'พัง'}}), 500));
    await expectLater(ThaiAddressService.load(), throwsA(isA<AppError>()));
    expect(File('${dir.path}/thai_addresses.json').existsSync(), isFalse);
  });
}
