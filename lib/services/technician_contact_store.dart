import 'package:e_auction/services/technician_cm.dart';
import 'package:e_auction/core/api_client.dart';
import 'package:e_auction/core/cm_api.dart';
import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:e_auction/models/technician_contact.dart';
import 'package:e_auction/views/config/config_prod.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// แชทช่างและรีวิวอยู่ที่ ERP-Cloudmate
class TechnicianContactStore {
  static const _reviewKey = 'technician_reviews_v1';
  static const Duration _timeout = Duration(seconds: 30);

  static Future<List<TechnicianReview>> loadReviews() async {
    if (CmApi.enabled) {
      final all = <TechnicianReview>[];
      for (final t in await TechnicianCm.loadApproved()) {
        final owner = t['ownerId'] as String;
        if (owner.isEmpty) continue;
        all.addAll((await TechnicianCm.reviews(owner)).map(TechnicianReview.fromJson));
      }
      return all;
    }
    await _migrateLocalReviews();
    final data = await _post({'action': 'reviews'});
    if (data is! List) return [];
    return data
        .whereType<Map>()
        .map((item) => TechnicianReview.fromJson(Map<String, dynamic>.from(item)))
        .toList();
  }

  /// [asTechnician] = ช่างเปิดห้องกับลูกค้าจากกล่องข้อความของตัวเอง
  /// (ทาง cm-api ช่างเปิดห้องกับตัวเองไม่ได้ เซิร์ฟเวอร์ตอบ OWN_PROFILE จึงหาจากห้องที่ฉันเป็นช่างแทน)
  static Future<TechnicianThread?> threadFor({
    required String customerId,
    required String technicianOwnerId,
    bool asTechnician = false,
  }) async {
    // ทาง cm-api: ห้องระหว่างฉัน (จาก token) กับช่าง
    if (CmApi.enabled) {
      if (asTechnician) {
        final rooms = (await threadsForTechnician(technicianOwnerId)).where((t) => t.customerId == customerId);
        return rooms.isEmpty ? null : rooms.first;
      }
      return TechnicianThread.fromJson(await TechnicianCm.openThread(technicianOwnerId));
    }
    final data = await _post({
      'action': 'thread',
      'customer_id': customerId,
      'technician_customer_id': technicianOwnerId,
    });
    if (data is! Map) return null;
    return TechnicianThread.fromJson(Map<String, dynamic>.from(data));
  }

  static Future<List<TechnicianThread>> threadsForTechnician(
    String technicianOwnerId,
  ) async {
    if (CmApi.enabled) {
      return (await TechnicianCm.threads())
          .where((t) => t['technicianOwnerId'] == technicianOwnerId)
          .map(TechnicianThread.fromJson)
          .toList();
    }
    final data = await _post({
      'action': 'threads',
      'technician_customer_id': technicianOwnerId,
    });
    if (data is! List) return [];
    return data
        .whereType<Map>()
        .map((item) => TechnicianThread.fromJson(Map<String, dynamic>.from(item)))
        .toList();
  }

  static Future<List<TechnicianReview>> reviewsFor(
    String technicianOwnerId,
  ) async {
    if (CmApi.enabled) return (await TechnicianCm.reviews(technicianOwnerId)).map(TechnicianReview.fromJson).toList();
    await _migrateLocalReviews();
    final data = await _post({
      'action': 'reviews',
      'technician_customer_id': technicianOwnerId,
    });
    if (data is! List) return [];
    return data
        .whereType<Map>()
        .map((item) => TechnicianReview.fromJson(Map<String, dynamic>.from(item)))
        .toList();
  }

  /// ทาง cm-api: ข้อความใหม่ในห้องหลัง [afterId] (F1 · แทนการเปิดห้องและโหลดทั้งห้องทุก 4 วิ)
  static Future<List<TechnicianMessage>> newMessages({required String threadId, required int afterId}) async =>
      (await TechnicianCm.messagesAfter(threadId, afterId)).map(TechnicianMessage.fromJson).toList();

  /// ทาง cm-api: ส่งข้อความในห้องที่เปิดอยู่แล้ว → ข้อความที่บันทึก (ผู้ส่งมาจาก token)
  static Future<TechnicianMessage> sendInThread({required String threadId, required String text}) async {
    final trimmed = text.trim();
    if (trimmed.isEmpty) throw Exception('พิมพ์ข้อความก่อนส่ง');
    return TechnicianMessage.fromJson(await TechnicianCm.sendToThread(threadId, trimmed));
  }

  /// id ข้อความล่าสุดที่เป็นตัวเลข (ใช้เป็น after_id) · ไม่มี = 0
  static int lastMessageId(List<TechnicianMessage> messages) =>
      messages.fold<int>(0, (last, m) {
        final id = int.tryParse(m.id) ?? 0;
        return id > last ? id : last;
      });

  static Future<TechnicianThread> send({
    required String customerId,
    required String customerName,
    required String technicianOwnerId,
    required String technicianName,
    required String senderId,
    required String text,
  }) async {
    final trimmed = text.trim();
    if (trimmed.isEmpty) {
      throw Exception('พิมพ์ข้อความก่อนส่ง');
    }
    if (CmApi.enabled) {
      // ช่างตอบลูกค้า: ห้องที่ฉันเป็นช่าง · ลูกค้าส่งหาช่าง: เปิดห้องกับช่าง (ผู้ส่งมาจาก token)
      if (senderId == technicianOwnerId && senderId != customerId) {
        final rooms = (await TechnicianCm.threads()).where((t) => t['customerId'] == customerId && t['technicianOwnerId'] == technicianOwnerId);
        if (rooms.isEmpty) throw Exception('ไม่พบห้องสนทนา');
        final room = rooms.first;
        await CmApi.call('POST', '/biddee/technician-threads/${room['id']}/messages', body: {'text': trimmed});
        final fresh = (await TechnicianCm.threads()).firstWhere((t) => t['id'] == room['id'], orElse: () => room);
        return TechnicianThread.fromJson(fresh);
      }
      return TechnicianThread.fromJson(await TechnicianCm.send(technicianOwnerId, trimmed));
    }

    final data = await _post({
      'action': 'send',
      'customer_id': customerId,
      'customer_name': customerName,
      'technician_customer_id': technicianOwnerId,
      'technician_name': technicianName,
      'sender_id': senderId,
      'text': trimmed,
    });
    if (data is! Map) {
      throw Exception('ส่งข้อความไม่สำเร็จ');
    }
    return TechnicianThread.fromJson(Map<String, dynamic>.from(data));
  }

  static Future<TechnicianReview> saveReview({
    required String customerId,
    required String customerName,
    required String technicianOwnerId,
    required int stars,
    required String comment,
  }) async {
    if (stars < 1 || stars > 5) {
      throw Exception('ให้คะแนน 1 ถึง 5 ดาว');
    }
    if (CmApi.enabled) {
      // ผู้รีวิวมาจาก token · กฎต้องคุยก่อนรีวิว เซิร์ฟเวอร์ตรวจ
      await TechnicianCm.saveReview(technicianOwnerId, stars, comment.trim());
      return TechnicianReview.fromJson({
        'technicianOwnerId': technicianOwnerId,
        'customerId': customerId,
        'customerName': customerName,
        'stars': stars,
        'comment': comment.trim(),
        'createdAt': DateTime.now().toIso8601String(),
      });
    }
    await _migrateLocalReviews();
    final data = await _post({
      'action': 'save_review',
      'customer_id': customerId,
      'customer_name': customerName,
      'technician_customer_id': technicianOwnerId,
      'stars': stars,
      'comment': comment.trim(),
    });
    if (data is! Map) {
      throw Exception('บันทึกรีวิวไม่สำเร็จ');
    }
    return TechnicianReview.fromJson(Map<String, dynamic>.from(data));
  }

  static Future<void> _migrateLocalReviews() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_reviewKey);
    if (raw == null || raw.isEmpty) return;
    final decoded = jsonDecode(raw);
    if (decoded is! List || decoded.isEmpty) {
      await prefs.remove(_reviewKey);
      return;
    }
    for (final item in decoded.whereType<Map>()) {
      final review = TechnicianReview.fromJson(Map<String, dynamic>.from(item));
      if (review.customerId.isEmpty || review.technicianOwnerId.isEmpty) continue;
      await _post({
        'action': 'save_review',
        'customer_id': review.customerId,
        'customer_name': review.customerName,
        'technician_customer_id': review.technicianOwnerId,
        'stars': review.stars,
        'comment': review.comment,
      });
    }
    await prefs.remove(_reviewKey);
  }

  static Future<dynamic> _post(Map<String, dynamic> body) async {
    try {
      final response = await ApiClient.instance.raw
          .post(
            Uri.parse(Config.technicianApiUrl),
            headers: {'Content-Type': 'application/json; charset=UTF-8'},
            body: jsonEncode(body),
          )
          .timeout(_timeout);
      final decoded = jsonDecode(response.body);
      if (decoded is! Map) {
        throw Exception('ข้อมูลจาก ERP ไม่ถูกต้อง');
      }
      if (response.statusCode >= 400 || decoded['status'] == 'error') {
        throw Exception(decoded['message']?.toString() ?? 'ERP ตอบกลับไม่สำเร็จ');
      }
      return decoded['data'];
    } on SocketException {
      throw Exception('เชื่อมต่อ ERP-Cloudmate ไม่ได้');
    } on TimeoutException {
      throw Exception('ERP-Cloudmate ตอบช้า ลองใหม่อีกครั้ง');
    }
  }
}
