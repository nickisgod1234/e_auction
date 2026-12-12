// ApiClient.raw: service เดิมที่ยังอ่าน http.Response เอง ต้องใช้ตัวเชื่อมต่อตัวเดียวกันของแอป
import 'dart:async';

import 'package:e_auction/core/api_client.dart';
import 'package:e_auction/core/server_clock.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

void main() {
  tearDown(() => ServerClock.offset = Duration.zero);

  test('raw ส่งคำขอผ่านตัวเชื่อมต่อของ ApiClient และตั้งเวลาเซิร์ฟเวอร์จาก header Date', () async {
    final seen = <Uri>[];
    final api = ApiClient(client: MockClient((req) async {
      seen.add(req.url);
      return http.Response('{"ok":1}', 200,
          headers: {'date': 'Mon, 01 Jan 2035 00:00:00 GMT'});
    }));
    final res = await api.raw.get(Uri.parse('https://example.test/a.php?action=x'));
    expect(res.statusCode, 200);
    expect(seen.single.path, '/a.php');
    expect(ServerClock.offset.inDays, greaterThan(300));
  });

  test('raw มีเวลารอ ไม่ค้างไม่รู้จบ', () async {
    final api = ApiClient(
        client: MockClient((_) => Completer<http.Response>().future),
        timeout: const Duration(milliseconds: 50));
    expect(api.raw.get(Uri.parse('https://example.test/')), throwsA(isA<TimeoutException>()));
  });

  test('close() ของ raw ไม่ปิดตัวเชื่อมต่อที่ทั้งแอปใช้ร่วมกัน', () async {
    var calls = 0;
    final api = ApiClient(client: MockClient((_) async {
      calls++;
      return http.Response('{}', 200);
    }));
    api.raw.close();
    await api.raw.get(Uri.parse('https://example.test/'));
    await api.getJson('https://example.test/');
    expect(calls, 2);
  });
}
