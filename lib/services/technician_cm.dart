import 'dart:io';

import '../core/api_client.dart';
import '../core/cm_api.dart';
import '../core/token_store.dart';

/// บริการช่างทาง cm-api (ขั้น 7) ตามสัญญา `cm-api/docs/contracts/06-technicians.md`
///
/// - ตัวตนมาจาก token: ไม่ส่ง customer_id / sender_id / owner_id ของตัวเองแล้ว (แก้ ⚠2 รีวิว/แชทปลอมตัว)
/// - รายชื่อช่างได้เฉพาะที่อนุมัติ และไม่มีเบอร์โทรของคนอื่น (แก้ ⚠1 · B4)
/// - อนุมัติช่างต้องเป็นแอดมินจาก token (แก้ ⚠3 · B2)
///
/// คืนข้อมูลเป็นรูปแบบ JSON เดิมของ flutter_technician_controller.php (camelCase)
/// เพื่อให้ store และหน้าจอเดิมใช้ต่อได้โดยไม่ต้องรื้อ
class TechnicianCm {
  TechnicianCm._();

  /// customer_id ของช่าง → technician_id (cm-api ใช้ technician_id ใน path)
  static final Map<String, String> _techIdByOwner = {};

  // ── รูปใบรับรอง (ต้อง login · 8 ธ.ค. 2026) ──

  /// URL ใบรับรองของ cm-api (`/api/v1/biddee/images/technician-certificates/...`) ต้องแนบ token ถึงจะเปิดได้
  /// ส่วนรูปผลงาน (`/images/technicians/...`) เปิดได้โดยไม่ login เหมือนเดิม
  static bool isCertificateUrl(String url) => url.contains('/biddee/images/technician-certificates/');

  /// header สำหรับโหลดรูปใบรับรอง · ยังไม่ login (ไม่มี token) คืน null ให้หน้าจอแสดง "เข้าสู่ระบบเพื่อดูใบรับรอง"
  static Future<Map<String, String>?> certificateImageHeaders() async {
    final token = await TokenStore.instance.read();
    if (token == null || token.isEmpty) return null;
    return {'Authorization': 'Bearer $token'};
  }

  // ── โปรไฟล์ช่าง ──

  static Future<List<Map<String, dynamic>>> loadApproved() async {
    final all = <Map<String, dynamic>>[];
    for (var page = 1; page <= 20; page++) {
      final data = await CmApi.call('GET', '/biddee/technicians?per_page=100&page=$page');
      final rows = data is List ? data.whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList() : [];
      all.addAll(rows.cast<Map<String, dynamic>>().map(profile));
      if (rows.length < 100) break;
    }
    return all;
  }

  static Future<Map<String, dynamic>?> mine() async {
    final data = await CmApi.call('GET', '/biddee/me/technician');
    return data is Map ? profile(Map<String, dynamic>.from(data)) : null;
  }

  /// แอดมิน: รายการทั้งหมดรวมที่รอตรวจ
  static Future<List<Map<String, dynamic>>> adminAll() async {
    final data = await CmApi.call('GET', '/biddee/admin/technicians');
    return data is List ? data.whereType<Map>().map((e) => profile(Map<String, dynamic>.from(e))).toList() : [];
  }

  /// แอดมิน: อนุมัติ (status 1) / ปฏิเสธ (status 2 ต้องมีเหตุผล)
  static Future<Map<String, dynamic>> review(String technicianId, int status, String? comment) async {
    final data = await CmApi.call('POST', '/biddee/admin/technicians/$technicianId/review', body: {
      'decision': status == 1 ? 'approve' : 'reject',
      if ((comment ?? '').isNotEmpty) 'comment': comment,
    });
    return profile(Map<String, dynamic>.from(data as Map));
  }

  /// สมัคร/แก้โปรไฟล์ (multipart) · รูปเดิมที่เก็บไว้ส่งเป็น id · รูปใหม่ส่งเป็นไฟล์
  static Future<Map<String, dynamic>> submit({
    required String ownerName,
    required String displayName,
    required List<String> skills,
    required String serviceArea,
    required double startingPrice,
    required List<Map<String, String>> jobs,
    required List<int> keepPortfolioIds,
    required List<int> keepCertificateIds,
    required List<File> portfolio,
    required List<File> certificates,
  }) async {
    final fields = <MapEntry<String, String>>[
      MapEntry('display_name', displayName),
      MapEntry('owner_name', ownerName),
      MapEntry('service_area', serviceArea),
      MapEntry('starting_price', startingPrice.toString()),
      for (final s in skills) MapEntry('skills[]', s),
      for (var i = 0; i < jobs.length; i++) ...[
        MapEntry('jobs[$i][title]', jobs[i]['title'] ?? ''),
        MapEntry('jobs[$i][detail]', jobs[i]['detail'] ?? ''),
      ],
      for (final id in keepPortfolioIds) MapEntry('keep_portfolio_ids[]', '$id'),
      for (final id in keepCertificateIds) MapEntry('keep_certificate_ids[]', '$id'),
    ];
    final files = <MapEntry<String, String>>[
      for (final f in portfolio) MapEntry('portfolio[]', f.path),
      for (final f in certificates) MapEntry('certificates[]', f.path),
    ];
    final data = await ApiClient.instance.envelopeMultipart(
      '${CmApi.baseUrl}/biddee/me/technician',
      fields: fields,
      files: files,
      token: await TokenStore.instance.read(),
    );
    return profile(Map<String, dynamic>.from(data as Map));
  }

  /// แปลงโปรไฟล์ cm-api → รูปแบบเดิม
  static Map<String, dynamic> profile(Map<String, dynamic> p) {
    final owner = '${p['customer_id'] ?? ''}';
    if (owner.isNotEmpty && p['id'] != null) _techIdByOwner[owner] = '${p['id']}';
    List<String> urls(Object? list) =>
        list is List ? list.whereType<Map>().map((e) => '${e['url'] ?? ''}').where((u) => u.isNotEmpty).toList() : [];
    return {
      'id': '${p['id'] ?? ''}',
      'ownerId': owner,
      'ownerName': p['owner_name'] ?? '',
      'ownerPhone': p['owner_phone'] ?? '', // เซิร์ฟเวอร์ส่งให้เฉพาะเจ้าของและแอดมิน
      'displayName': p['display_name'] ?? '',
      'skills': p['skills'] is List ? p['skills'] : const [],
      'serviceArea': p['service_area'] ?? '',
      'startingPrice': p['starting_price'] ?? 0,
      'portfolioPaths': urls(p['portfolio']),
      'certificatePaths': urls(p['certificates']),
      'jobs': p['jobs'] is List ? p['jobs'] : const [],
      'status': switch (p['status']) { 'approved' => 1, 'rejected' => 2, _ => 0 },
      'reviewComment': p['review_comment'],
      'updatedAt': p['updated_at'] ?? '',
    };
  }

  /// หา technician_id จาก customer_id ของช่าง (โหลดรายการใหม่ถ้ายังไม่รู้จัก)
  static Future<String> techId(String ownerId) async {
    var id = _techIdByOwner[ownerId];
    if (id == null) {
      await loadApproved();
      id = _techIdByOwner[ownerId];
    }
    if (id == null) throw StateError('ไม่พบช่างรายนี้');
    return id;
  }

  // ── รีวิว ──

  static Future<List<Map<String, dynamic>>> reviews(String technicianOwnerId) async {
    final id = await techId(technicianOwnerId);
    final data = await CmApi.call('GET', '/biddee/technicians/$id/reviews');
    if (data is! List) return [];
    return data.whereType<Map>().map((r) {
      final m = Map<String, dynamic>.from(r);
      return {
        'technicianOwnerId': technicianOwnerId,
        'customerId': '${m['customer_id'] ?? ''}',
        'customerName': m['customer_name'] ?? '',
        'stars': m['stars'] ?? 0,
        'comment': m['comment'] ?? '',
        'createdAt': m['created_at'] ?? m['updated_at'] ?? '',
      };
    }).toList();
  }

  static Future<void> saveReview(String technicianOwnerId, int stars, String comment) async {
    final id = await techId(technicianOwnerId);
    await CmApi.call('POST', '/biddee/technicians/$id/reviews', body: {'stars': stars, 'comment': comment});
  }

  // ── แชทกับช่าง ──

  /// เปิด/คืนห้องระหว่างฉัน (ลูกค้า) กับช่าง พร้อมข้อความทั้งหมด
  static Future<Map<String, dynamic>> openThread(String technicianOwnerId) async {
    final id = await techId(technicianOwnerId);
    final thread = Map<String, dynamic>.from(await CmApi.call('POST', '/biddee/technicians/$id/thread') as Map);
    return threadWithMessages(thread);
  }

  /// ห้องที่ฉันเกี่ยวข้อง (เป็นลูกค้าหรือช่าง) พร้อมข้อความ
  static Future<List<Map<String, dynamic>>> threads() async {
    final data = await CmApi.call('GET', '/biddee/technician-threads');
    if (data is! List) return [];
    final out = <Map<String, dynamic>>[];
    for (final t in data.whereType<Map>()) {
      out.add(await threadWithMessages(Map<String, dynamic>.from(t)));
    }
    return out;
  }

  static Future<Map<String, dynamic>> send(String technicianOwnerId, String text) async {
    final thread = await openThread(technicianOwnerId);
    await CmApi.call('POST', '/biddee/technician-threads/${thread['id']}/messages', body: {'text': text});
    return openThread(technicianOwnerId);
  }

  static Future<Map<String, dynamic>> threadWithMessages(Map<String, dynamic> t) async {
    final data = await CmApi.call('GET', '/biddee/technician-threads/${t['id']}/messages');
    final rows = data is Map && data['messages'] is List ? data['messages'] as List : const [];
    return {
      'id': '${t['id']}',
      'customerId': '${t['customer_id'] ?? ''}',
      'customerName': t['customer_name'] ?? '',
      'technicianOwnerId': '${t['technician_customer_id'] ?? ''}',
      'technicianName': t['technician_name'] ?? '',
      'messages': rows.whereType<Map>().map((m) => message(Map<String, dynamic>.from(m))).toList(),
    };
  }

  /// ข้อความ cm-api → ช่องของ TechnicianMessage
  static Map<String, dynamic> message(Map<String, dynamic> m) => {
        'id': '${m['id'] ?? ''}',
        'senderId': '${m['sender_id'] ?? ''}',
        'text': m['text'] ?? '',
        'sentAt': m['sent_at'] ?? '',
      };

  /// ข้อความในห้องที่ id มากกว่า [afterId] (เรียงเก่า → ใหม่) · F1 เปิดห้องครั้งเดียวแล้วดึงเฉพาะที่ใหม่
  static Future<List<Map<String, dynamic>>> messagesAfter(String threadId, int afterId) async {
    final data = await CmApi.call('GET', '/biddee/technician-threads/$threadId/messages?after_id=$afterId');
    final rows = data is Map && data['messages'] is List ? data['messages'] as List : const [];
    return rows.whereType<Map>().map((m) => message(Map<String, dynamic>.from(m))).toList();
  }

  /// ส่งข้อความในห้องที่รู้รหัสแล้ว → ข้อความที่บันทึก (ไม่ต้องเปิดห้องและโหลดทั้งห้องใหม่)
  static Future<Map<String, dynamic>> sendToThread(String threadId, String text) async => message(
      Map<String, dynamic>.from(
          await CmApi.call('POST', '/biddee/technician-threads/$threadId/messages', body: {'text': text}) as Map));

  // ── ประกาศจ้างช่าง ──

  static Map<String, dynamic> job(Map<String, dynamic> j) => {
        'id': '${j['id'] ?? ''}',
        'ownerId': '${j['owner_id'] ?? ''}',
        'ownerName': j['owner_name'] ?? '',
        'skill': j['skill'] ?? '',
        'title': j['title'] ?? '',
        'detail': j['detail'] ?? '',
        'area': j['area'] ?? '',
        'budget': j['budget'],
        'status': j['status'] ?? 'open',
        'awardedQuoteId': j['awarded_quote_id'] == null ? null : '${j['awarded_quote_id']}',
        'createdAt': j['created_at'] ?? '',
      };

  static Future<List<Map<String, dynamic>>> jobs() async {
    final data = await CmApi.call('GET', '/biddee/service-jobs?per_page=100');
    return data is List ? data.whereType<Map>().map((e) => job(Map<String, dynamic>.from(e))).toList() : [];
  }

  static Future<Map<String, dynamic>> createJob(Map<String, Object?> body) async =>
      job(Map<String, dynamic>.from(await CmApi.call('POST', '/biddee/service-jobs', body: body) as Map));

  static Future<List<Map<String, dynamic>>> quotes(String jobId) async {
    final data = await CmApi.call('GET', '/biddee/service-jobs/$jobId/quotes');
    if (data is! List) return [];
    return data.whereType<Map>().map((q) {
      final m = Map<String, dynamic>.from(q);
      return {
        'id': '${m['id'] ?? ''}',
        'jobId': jobId,
        'technicianOwnerId': '${m['technician_customer_id'] ?? m['technician_id'] ?? ''}',
        'technicianName': m['technician_name'] ?? '',
        'price': m['price'] ?? 0,
        'note': m['note'] ?? '',
        'createdAt': m['created_at'] ?? '',
      };
    }).toList();
  }

  static Future<Map<String, dynamic>> submitQuote(String jobId, double price, String note) async {
    final data = Map<String, dynamic>.from(
        await CmApi.call('POST', '/biddee/service-jobs/$jobId/quotes', body: {'price': price, 'note': note}) as Map);
    return {'id': '${data['id']}', 'jobId': jobId, 'price': data['price'] ?? price, 'note': note, 'createdAt': ''};
  }

  static Future<Map<String, dynamic>> award(String jobId, String quoteId) async => job(Map<String, dynamic>.from(
      await CmApi.call('POST', '/biddee/service-jobs/$jobId/award', body: {'quote_id': int.tryParse(quoteId) ?? quoteId})
          as Map));
}
