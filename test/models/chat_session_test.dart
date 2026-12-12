import 'package:e_auction/models/chat_models.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('ChatSession: last_message_at เป็น null ไม่พัง ใช้ updated_at แทน', () {
    final s = ChatSession.fromJson({
      'id': 1,
      'customer_id': 2,
      'admin_id': null,
      'status': 'open',
      'created_at': '2026-11-29T01:00:00Z',
      'updated_at': '2026-11-29T02:00:00Z',
      'last_message_at': null,
    });
    expect(s.lastMessageAt, DateTime.parse('2026-11-29T02:00:00Z'));
  });
}
