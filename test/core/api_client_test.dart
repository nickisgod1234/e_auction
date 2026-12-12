import 'dart:async';
import 'dart:convert';

import 'package:e_auction/core/api_client.dart';
import 'package:e_auction/core/app_error.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const url = 'http://example.test/api/controller.php';

  tearDown(() => ApiClient.extraHeaders = null);

  test('GET รวม query เดิมกับ query ใหม่ แล้วแปลง JSON', () async {
    late Uri seen;
    final api = ApiClient(client: MockClient((request) async {
      seen = request.url;
      return http.Response(jsonEncode({'status': 'success'}), 200);
    }));
    final data = await api.getJson('$url?action=list', query: {'id': '7'});
    expect(seen.queryParameters, {'action': 'list', 'id': '7'});
    expect(data, {'status': 'success'});
  });

  test('POST ฟอร์มส่ง field ไปครบ และแนบ header เพิ่มได้', () async {
    late http.Request seen;
    ApiClient.extraHeaders = () => {'Authorization': 'Bearer t'};
    final api = ApiClient(client: MockClient((request) async {
      seen = request;
      return http.Response('[]', 200);
    }));
    final data = await api.postForm(url, {'action': 'place_bid', 'amount': '100'});
    expect(seen.method, 'POST');
    expect(seen.bodyFields, {'action': 'place_bid', 'amount': '100'});
    expect(seen.headers['Authorization'], 'Bearer t');
    expect(data, isEmpty);
  });

  test('POST JSON ตั้ง Content-Type และ encode body', () async {
    late http.Request seen;
    final api = ApiClient(client: MockClient((request) async {
      seen = request;
      return http.Response('{}', 200);
    }));
    await api.postJson(url, {'a': 1});
    expect(seen.headers['Content-Type'], startsWith('application/json'));
    expect(jsonDecode(seen.body), {'a': 1});
  });

  test('HTTP 500 กลายเป็น AppError ประเภท server พร้อมรหัส', () async {
    final api = ApiClient(
        client: MockClient((_) async => http.Response('oops', 500)));
    await expectLater(
        api.getJson(url),
        throwsA(isA<AppError>()
            .having((e) => e.kind, 'kind', AppErrorKind.server)
            .having((e) => e.statusCode, 'statusCode', 500)));
  });

  test('รอนานเกินกลายเป็น AppError ประเภท timeout', () async {
    final api = ApiClient(
      timeout: const Duration(milliseconds: 50),
      client: MockClient((_) async {
        await Future<void>.delayed(const Duration(seconds: 1));
        return http.Response('{}', 200);
      }),
    );
    await expectLater(api.getJson(url),
        throwsA(isA<AppError>().having((e) => e.kind, 'kind', AppErrorKind.timeout)));
  });

  test('ต่อเซิร์ฟเวอร์ไม่ได้กลายเป็น AppError ประเภท noInternet', () async {
    final api = ApiClient(client: MockClient((_) async {
      throw http.ClientException('Failed host lookup');
    }));
    await expectLater(api.getJson(url),
        throwsA(isA<AppError>().having((e) => e.kind, 'kind', AppErrorKind.noInternet)));
  });

  group('แปลง JSON', () {
    test('ตัด BOM และช่องว่าง', () {
      expect(ApiClient.decode('﻿  {"a":1}\n'), {'a': 1});
    });

    test('body ว่างคืน null', () {
      expect(ApiClient.decode('  '), isNull);
    });

    test('ไม่ใช่ JSON (เช่น PHP warning) กลายเป็น badResponse', () {
      expect(
          () => ApiClient.decode('<br /><b>Warning</b>'),
          throwsA(isA<AppError>()
              .having((e) => e.kind, 'kind', AppErrorKind.badResponse)));
    });
  });

  test('ไม่ใช้ TimeoutException ดิบหลุดออกไป', () async {
    final api = ApiClient(
      timeout: const Duration(milliseconds: 10),
      client: MockClient((_) => Completer<http.Response>().future),
    );
    await expectLater(api.getJson(url), throwsA(isNot(isA<TimeoutException>())));
  });
}
