// แตะแจ้งเตือน announce_winners ต้องประกาศผู้ชนะทุกประมูล ไม่ใช่ประมูล id=8 ตายตัว
import 'package:e_auction/core/api_client.dart';
import 'package:e_auction/noti_ios/noti_ios.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

void main() {
  test('announceWinnersAtScheduledTime เรียก announce_all_winners ไม่ระบุ id', () async {
    final calls = <String>[];
    final saved = ApiClient.instance;
    ApiClient.instance = ApiClient(client: MockClient((req) async {
      calls.add('${req.method} ${req.url}');
      return http.Response('{"status":"success"}', 200);
    }));
    addTearDown(() => ApiClient.instance = saved);

    await announceWinnersAtScheduledTime(FlutterLocalNotificationsPlugin());

    expect(calls, hasLength(1));
    expect(calls.single, allOf(startsWith('POST'), contains('action=announce_all_winners')));
    expect(calls.single, isNot(contains('id=8')));
  });
}
