// ChatService.getMessagesAfter: ทาง cm-api ดึงเฉพาะข้อความใหม่ด้วย after_id · ทางเดิมไม่ยิงอะไร (F1)
import 'dart:convert';

import 'package:e_auction/core/api_client.dart';
import 'package:e_auction/core/cm_api.dart';
import 'package:e_auction/core/token_store.dart';
import 'package:e_auction/models/chat_models.dart';
import 'package:e_auction/services/chat_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

Map<String, Object?> _msg(int id) => {
      'id': id, 'session_id': 5, 'sender_type': 'admin', 'sender_id': 1, 'message': 'ข้อความ $id',
      'message_type': 'text', 'is_read': false, 'is_mine': false, 'created_at': '2026-12-08T10:00:00+07:00',
    };

void main() {
  final calls = <Uri>[];

  setUp(() {
    calls.clear();
    TokenStore.instance = MemoryTokenStore('T');
    ApiClient.instance = ApiClient(client: MockClient((req) async {
      calls.add(req.url);
      return http.Response.bytes(
          utf8.encode(jsonEncode({
            'ok': true,
            'data': {'session': {}, 'messages': [_msg(8), _msg(9)]}
          })),
          200,
          headers: {'content-type': 'application/json; charset=utf-8'});
    }));
  });

  tearDown(() {
    CmApi.baseUrl = const String.fromEnvironment('CM_API_BASE');
    ApiClient.instance = ApiClient();
  });

  test('ทาง cm-api: GET .../messages?after_id=<id ล่าสุด> แล้วแปลงเป็น ChatMessage', () async {
    CmApi.baseUrl = 'http://cm.test/api/v1';
    final r = await ChatService.getMessagesAfter(sessionId: 5, afterId: 7);
    expect(r.success, isTrue);
    expect(r.data!.map((m) => m.id), [8, 9]);
    expect(calls.single.path, '/api/v1/biddee/support/sessions/5/messages');
    expect(calls.single.queryParameters, {'after_id': '7', 'limit': '100'});
  });

  test('ทางเดิม: ไม่มี endpoint after_id คืน success = false และไม่ยิงอะไร', () async {
    CmApi.baseUrl = '';
    final r = await ChatService.getMessagesAfter(sessionId: 5, afterId: 7);
    expect(r.success, isFalse);
    expect(calls, isEmpty);
  });

  test('lastMessageId = id มากที่สุด · ไม่มีข้อความ = 0', () {
    ChatMessage m(int id) => ChatMessage.fromJson(Map<String, dynamic>.from(_msg(id)));
    expect(ChatService.lastMessageId([]), 0);
    expect(ChatService.lastMessageId([m(3), m(11), m(7)]), 11);
  });
}
