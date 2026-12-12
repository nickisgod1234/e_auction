// กล่องแจ้งเตือนของสมาชิก (cm-api): รายการ · จำนวนยังไม่อ่าน · อ่านแล้ว · อ่านทั้งหมด · เวลาแบบอ่านง่าย
import 'dart:convert';

import 'package:e_auction/core/api_client.dart';
import 'package:e_auction/core/cm_api.dart';
import 'package:e_auction/core/token_store.dart';
import 'package:e_auction/services/notification_inbox_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

Map<String, Object?> row(int id, {bool read = false, String type = 'won', Map<String, Object?>? data}) => {
      'id': id,
      'type': type,
      'title': 'ยินดีด้วย คุณชนะการประมูล',
      'body': 'รายการ $id',
      'data': data ?? {'auction_id': 1000003},
      'read': read,
      'read_at': null,
      'created_at': '2026-12-05T10:00:00+07:00',
    };

void main() {
  final calls = <String>[];
  late Map<String, Object?> routes;

  setUp(() {
    calls.clear();
    routes = {};
    CmApi.baseUrl = 'http://cm.test/api/v1';
    TokenStore.instance = MemoryTokenStore('T');
    NotificationInboxService.unread.value = 0;
    ApiClient.instance = ApiClient(client: MockClient((req) async {
      final key = '${req.method} ${req.url.path.replaceFirst('/api/v1', '')}${req.url.query.isEmpty ? '' : '?${req.url.query}'}';
      calls.add(key);
      expect(req.headers['Authorization'], 'Bearer T');
      final hit = routes.entries.where((e) => key.startsWith(e.key)).firstOrNull;
      if (hit == null) {
        return http.Response.bytes(utf8.encode(jsonEncode({'ok': false, 'error': {'code': 'NETWORK', 'message': 'ขัดข้อง'}})), 500);
      }
      return http.Response.bytes(utf8.encode(jsonEncode({'ok': true, 'data': hit.value})), 200,
          headers: {'content-type': 'application/json; charset=utf-8'});
    }));
  });

  tearDown(() {
    CmApi.baseUrl = const String.fromEnvironment('CM_API_BASE');
    ApiClient.instance = ApiClient();
  });

  test('รายการ: แปลง data เป็นข้อความทุกช่อง + ใส่ type ให้ตัวพาไปหน้าใช้ได้เหมือน push', () async {
    routes['GET /biddee/notifications?'] = [row(12), row(11, read: true)];
    final rows = await const NotificationInboxService().list(page: 2, unreadOnly: true);
    expect(calls.single, 'GET /biddee/notifications?per_page=30&page=2&unread=1');
    expect(rows.first.data, {'auction_id': '1000003', 'type': 'won'});
    expect(rows.first.read, isFalse);
    expect(rows.last.read, isTrue);
  });

  test('จำนวนยังไม่อ่าน: อัปเดตตัวเลขกระดิ่ง · เซิร์ฟเวอร์ขัดข้องคงค่าเดิม', () async {
    routes['GET /biddee/notifications/unread'] = {'unread': 3};
    expect(await const NotificationInboxService().refreshUnread(), 3);
    expect(NotificationInboxService.unread.value, 3);
    routes.clear();
    expect(await const NotificationInboxService().refreshUnread(), 3);
  });

  test('อ่านแล้ว / อ่านทั้งหมด: ตัวเลขกระดิ่งตามที่เซิร์ฟเวอร์ตอบ', () async {
    NotificationInboxService.unread.value = 3;
    routes['POST /biddee/notifications/12/read'] = {...row(12, read: true), 'unread': 2};
    await const NotificationInboxService().markRead(12);
    expect(NotificationInboxService.unread.value, 2);
    routes['POST /biddee/notifications/read-all'] = {'updated': 2, 'unread': 0};
    expect(await const NotificationInboxService().markAllRead(), 2);
    expect(NotificationInboxService.unread.value, 0);
  });

  test('เวลาแบบอ่านง่าย เทียบเวลาเซิร์ฟเวอร์', () {
    final now = DateTime(2026, 12, 5, 12, 0);
    InboxNotification at(DateTime d) => InboxNotification(id: 1, type: 'won', title: '', body: '', data: const {}, read: false, createdAt: d);
    expect(at(now.subtract(const Duration(seconds: 20))).timeLabel(now), 'เมื่อสักครู่');
    expect(at(now.subtract(const Duration(minutes: 15))).timeLabel(now), '15 นาทีที่แล้ว');
    expect(at(DateTime(2026, 12, 5, 9, 0)).timeLabel(now), '3 ชม.ที่แล้ว');
    expect(at(DateTime(2026, 12, 4, 14, 5)).timeLabel(now), 'เมื่อวาน 14:05');
    expect(at(DateTime(2026, 12, 2, 14, 5)).timeLabel(now), '2 ธ.ค. 14:05');
  });
}
