import 'package:flutter/foundation.dart';
import 'package:intl/intl.dart';

import '../core/app_log.dart';
import '../core/cm_api.dart';
import '../core/server_clock.dart';

/// แจ้งเตือน 1 รายการในกล่องแจ้งเตือนของสมาชิก (`GET /biddee/notifications`)
///
/// `type` / `data` ชุดเดียวกับ push ([PushRouter] พาไปหน้าเดียวกับตอนแตะ push)
class InboxNotification {
  const InboxNotification({
    required this.id,
    required this.type,
    required this.title,
    required this.body,
    required this.data,
    required this.read,
    this.createdAt,
  });

  factory InboxNotification.fromJson(Map<String, dynamic> json) {
    final raw = json['data'] is Map ? json['data'] as Map : const {};
    return InboxNotification(
      id: (json['id'] as num?)?.toInt() ?? 0,
      type: json['type']?.toString() ?? '',
      title: json['title']?.toString() ?? '',
      body: json['body']?.toString() ?? '',
      // push ส่ง data เป็นข้อความทุกช่อง ทำให้เหมือนกันจะได้ใช้ตัวพาไปหน้าเดียวกัน
      data: {for (final e in raw.entries) '${e.key}': '${e.value}', 'type': json['type']?.toString() ?? ''},
      read: json['read'] == true,
      createdAt: DateTime.tryParse(json['created_at']?.toString() ?? '')?.toLocal(),
    );
  }

  final int id;
  final String type;
  final String title;
  final String body;
  final Map<String, String> data;
  final bool read;
  final DateTime? createdAt;

  InboxNotification markedRead() => InboxNotification(
      id: id, type: type, title: title, body: body, data: data, read: true, createdAt: createdAt);

  /// เวลาแบบอ่านง่าย: "เมื่อสักครู่" · "15 นาทีที่แล้ว" · "3 ชม.ที่แล้ว" · "เมื่อวาน 14:05" · "2 ธ.ค. 14:05"
  /// เทียบกับเวลาเซิร์ฟเวอร์ ([ServerClock]) ไม่ใช่นาฬิกาเครื่อง
  String timeLabel([DateTime? now]) {
    final at = createdAt;
    if (at == null) return '';
    final current = now ?? ServerClock.now();
    final diff = current.difference(at);
    if (diff.inMinutes < 1) return 'เมื่อสักครู่';
    if (diff.inMinutes < 60) return '${diff.inMinutes} นาทีที่แล้ว';
    final today = DateTime(current.year, current.month, current.day);
    if (!at.isBefore(today)) return '${diff.inHours} ชม.ที่แล้ว';
    final time = DateFormat('HH:mm').format(at);
    if (!at.isBefore(today.subtract(const Duration(days: 1)))) return 'เมื่อวาน $time';
    return '${at.day} ${_months[at.month - 1]} $time';
  }

  static const _months = ['ม.ค.', 'ก.พ.', 'มี.ค.', 'เม.ย.', 'พ.ค.', 'มิ.ย.', 'ก.ค.', 'ส.ค.', 'ก.ย.', 'ต.ค.', 'พ.ย.', 'ธ.ค.'];
}

/// กล่องแจ้งเตือนของสมาชิก ผ่าน cm-api (ทางเดิม ERP ไม่มีระบบนี้ ซ่อนเมนู)
///
/// ผู้ใช้มาจาก token · เซิร์ฟเวอร์เขียนแถวทุกครั้งที่ส่ง push ถึงสมาชิก (รวมแคมเปญ)
class NotificationInboxService {
  const NotificationInboxService();

  /// จำนวนที่ยังไม่อ่าน (ตัวเลขบนกระดิ่ง) · หน้าจอฟังค่านี้ได้ทุกที่
  static final ValueNotifier<int> unread = ValueNotifier<int>(0);

  /// จำนวนต่อหน้า
  static const perPage = 30;

  /// หน้าที่ [page] (ใหม่สุดก่อน) · [unreadOnly] = เฉพาะที่ยังไม่อ่าน · ได้น้อยกว่า [perPage] = หน้าสุดท้าย
  Future<List<InboxNotification>> list({int page = 1, bool unreadOnly = false}) async {
    final data = await CmApi.call(
        'GET', '/biddee/notifications?per_page=$perPage&page=$page${unreadOnly ? '&unread=1' : ''}');
    if (data is! List) return const [];
    return data.whereType<Map>().map((e) => InboxNotification.fromJson(Map<String, dynamic>.from(e))).toList();
  }

  /// ถามจำนวนที่ยังไม่อ่านแล้วอัปเดต [unread] · เน็ตไม่ได้คงค่าเดิม (ไม่รบกวนหน้าแรก)
  Future<int> refreshUnread() async {
    if (!CmApi.enabled) return 0;
    try {
      final data = await CmApi.call('GET', '/biddee/notifications/unread');
      unread.value = data is Map ? (data['unread'] as num?)?.toInt() ?? 0 : 0;
    } catch (error) {
      AppLog.w('อ่านจำนวนแจ้งเตือนที่ยังไม่อ่านไม่ได้: $error');
    }
    return unread.value;
  }

  /// ทำเครื่องหมายอ่านแล้ว 1 รายการ · เซิร์ฟเวอร์ตอบจำนวนที่เหลือมาด้วย
  Future<void> markRead(int id) async {
    final data = await CmApi.call('POST', '/biddee/notifications/$id/read');
    if (data is Map && data['unread'] is num) unread.value = (data['unread'] as num).toInt();
  }

  /// อ่านทั้งหมด → คืนจำนวนที่เปลี่ยน
  Future<int> markAllRead() async {
    final data = await CmApi.call('POST', '/biddee/notifications/read-all');
    unread.value = data is Map ? (data['unread'] as num?)?.toInt() ?? 0 : 0;
    return data is Map ? (data['updated'] as num?)?.toInt() ?? 0 : 0;
  }
}
