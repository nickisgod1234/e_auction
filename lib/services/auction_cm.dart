import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

import '../core/api_client.dart';
import '../core/app_error.dart';
import '../core/app_log.dart';
import '../core/cm_api.dart';
import '../core/token_store.dart';

/// สถานะย่อของประมูล (`GET /biddee/auctions/{id}/state`) · ใช้ตัดสินว่าต้องดึงรายละเอียดเต็มหรือไม่ (F1)
///
/// [version] เปลี่ยนเมื่อมีเสนอราคา จอง ลบการเสนอ หรือสถานะ จำนวนเหลือ ราคา เวลา การประกาศผลเปลี่ยน
/// ให้เทียบ [version] ไม่ใช่เทียบแค่ [lastBidId]
class AuctionStateSnapshot {
  const AuctionStateSnapshot({
    required this.etag,
    required this.version,
    required this.state,
    required this.currentPrice,
    required this.endsAt,
    required this.bidCount,
    required this.lastBidId,
    required this.remainingQty,
    required this.announced,
  });

  /// ค่า ETag ตามที่เซิร์ฟเวอร์ส่ง (มีเครื่องหมายคำพูด) ส่งกลับใน If-None-Match ได้เลย
  final String etag;
  final String version;

  /// live / upcoming / ended / sold_out / pending / rejected
  final String state;
  final num currentPrice;
  final DateTime? endsAt;
  final int bidCount;
  final int? lastBidId;

  /// เฉพาะ AS03 · ประเภทอื่น null
  final int? remainingQty;
  final bool announced;

  /// ปิดรับแล้ว (หมดเวลา / จองครบ / ไม่อนุมัติ)
  bool get closed => state == 'ended' || state == 'sold_out' || state == 'rejected';

  factory AuctionStateSnapshot.fromJson(Map<String, dynamic> d, {String? etag}) {
    final version = '${d['version'] ?? ''}';
    return AuctionStateSnapshot(
      etag: (etag == null || etag.isEmpty) ? '"$version"' : etag,
      version: version,
      state: '${d['state'] ?? ''}',
      currentPrice: d['current_price'] is num ? d['current_price'] as num : num.tryParse('${d['current_price']}') ?? 0,
      endsAt: DateTime.tryParse('${d['ends_at'] ?? ''}'),
      bidCount: int.tryParse('${d['bid_count'] ?? 0}') ?? 0,
      lastBidId: int.tryParse('${d['last_bid_id'] ?? ''}'),
      remainingQty: int.tryParse('${d['remaining_qty'] ?? ''}'),
      announced: d['announced'] == true,
    );
  }
}

/// ประมูลทาง cm-api (`/biddee/auctions*`) ตามสัญญา `cm-api/docs/contracts/03-05-auctions.md` ข้อ 4
///
/// - เสนอราคา/จอง: ผู้เสนอมาจาก token · ขั้นราคา ราคาเหมา และเวลาปิดตรวจที่เซิร์ฟเวอร์ (ปิด B1 · T8 ฝั่งเซิร์ฟเวอร์)
/// - รายการกรองและแบ่งหน้าบนเซิร์ฟเวอร์ ไม่ต้องโหลดทั้งก้อน ~850KB (F1)
/// - ข้างหลังยังเป็นตารางเดิมใน cm_pos แอปรุ่นเก่าเห็นข้อมูลชุดเดียวกัน
///
/// แปลงผลเป็นรูปแบบเดิมของ list_quotation_type_auction_price_controller.php
/// (หลัง `_parseQuotationList`) เพื่อให้หน้าจอและ `convertToAppFormat` เดิมใช้ต่อได้
class AuctionCm {
  AuctionCm._();

  /// รายการประมูลตามสถานะ (live / upcoming / ended) ทุกหน้า
  static Future<List<Map<String, dynamic>>> list(List<String> states) async {
    final out = <Map<String, dynamic>>[];
    for (final state in states) {
      for (var page = 1; page <= 20; page++) {
        final data = await CmApi.call('GET', '/biddee/auctions?state=$state&per_page=100&page=$page');
        final rows = data is List ? data.whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList() : const [];
        out.addAll(rows.map((a) => quotation(a)));
        if (rows.length < 100) break;
      }
    }
    return out;
  }

  /// รายละเอียดหนึ่งรายการ พร้อมประวัติการเสนอราคา (เก่า → ใหม่ แบบเดิม) · ไม่พบโยน AppError
  static Future<Map<String, dynamic>> detail(String id) async {
    final a = Map<String, dynamic>.from(await CmApi.call('GET', '/biddee/auctions/$id') as Map);
    final bidsData = await CmApi.call('GET', '/biddee/auctions/$id/bids');
    final bids = bidsData is List ? bidsData : (a['recent_bids'] is List ? a['recent_bids'] as List : const []);
    return quotation(a, bids: await _bids(bids));
  }

  /// สถานะย่อ (เล็กมาก) พร้อม ETag · ส่ง [etag] ของรอบก่อนแล้วไม่มีอะไรเปลี่ยน เซิร์ฟเวอร์ตอบ 304 → คืน null
  /// ใช้ได้ทั้ง AS01/AS02/AS03 · แนบ token ถ้ามี (ผู้ขายเห็นประมูลที่ยังไม่อนุมัติของตัวเอง) · ไม่พบ/ไม่มีสิทธิ์ โยน AppError
  static Future<AuctionStateSnapshot?> state(String id, {String? etag}) async {
    final token = await TokenStore.instance.read();
    final uri = Uri.parse(CmApi.url('/biddee/auctions/$id/state'));
    final http.Response response;
    try {
      response = await ApiClient.instance.raw.get(uri, headers: {
        'Accept': 'application/json',
        if (token != null && token.isNotEmpty) 'Authorization': 'Bearer $token',
        if (etag != null && etag.isNotEmpty) 'If-None-Match': etag,
      });
    } catch (error) {
      throw AppError.from(error);
    }
    if (response.statusCode == 304) return null;
    dynamic json;
    try {
      json = ApiClient.decode(utf8.decode(response.bodyBytes));
    } on AppError {
      json = null;
    }
    if (response.statusCode == 200 && json is Map && json['ok'] == true && json['data'] is Map) {
      return AuctionStateSnapshot.fromJson(Map<String, dynamic>.from(json['data'] as Map), etag: response.headers['etag']);
    }
    final error = json is Map && json['error'] is Map ? Map<String, dynamic>.from(json['error'] as Map) : null;
    AppLog.w('GET /biddee/auctions/{id}/state ได้ HTTP ${response.statusCode} ${error?['code'] ?? ''}');
    throw AppError(
      response.statusCode == 401 ? AppErrorKind.notLoggedIn : (error == null ? AppErrorKind.server : AppErrorKind.rejected),
      statusCode: response.statusCode,
      code: error?['code']?.toString(),
      serverMessage: error?['message']?.toString(),
    );
  }

  /// เสนอราคา AS01/AS02 → ข้อมูลประมูลล่าสุด (รูปแบบเดิม) และคูปองรางวัล (ถ้าได้)
  static Future<({Map<String, dynamic> auction, Map<String, dynamic>? coupon})> placeBid(String id, num amount) async {
    final r = Map<String, dynamic>.from(await CmApi.call('POST', '/biddee/auctions/$id/bids', body: {'amount': amount}) as Map);
    return (auction: quotation(Map<String, dynamic>.from(r['auction'] as Map)), coupon: _map(r['coupon']));
  }

  /// จอง AS03 ตามจำนวน → ข้อมูลประมูลล่าสุด (รูปแบบเดิม)
  static Future<Map<String, dynamic>> reserve(String id, int quantity) async {
    final r = Map<String, dynamic>.from(
        await CmApi.call('POST', '/biddee/auctions/$id/reservations', body: {'quantity': quantity}) as Map);
    return quotation(Map<String, dynamic>.from(r['auction'] as Map));
  }

  /// ประวัติการประมูลของฉัน (GET /me/bids ด้วย token) → แถวแบบ user_bid_history เดิม หนึ่งแถวต่อประมูล
  static Future<List<Map<String, dynamic>>> myBids() async {
    final prefs = await SharedPreferences.getInstance();
    final myPhone = prefs.getString('phone_number') ?? '';
    final out = <Map<String, dynamic>>[];
    for (var page = 1; page <= 20; page++) {
      final data = await CmApi.call('GET', '/biddee/me/bids?page=$page');
      final rows = data is List ? data.whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList() : const [];
      for (final a in rows) {
        final my = a['my'] is Map ? Map<String, dynamic>.from(a['my'] as Map) : const <String, dynamic>{};
        out.add({
          ...quotation(a),
          'bid_id': '${a['id']}-${my['last_bid_at'] ?? ''}',
          'bid_amount': _num(my['best_bid']),
          'bid_time': my['last_bid_at'] ?? '',
          'bidder_name': myPhone,
          'quantity_requested': _num(my['reserved_quantity']),
          'total_amount': _num(my['total_amount']),
          'is_leading': my['is_leading'] == true,
          // อันดับของฉัน (1 = นำ · AS03 null) แทน user_bid_ranking เดิม
          'rank': my['rank'],
          'won': my['won'] == true,
          // เวลาประกาศผล (ISO) · ยังไม่ประกาศ = null
          'announced_at': my['announced_at'],
        });
      }
      if (rows.length < 20) break;
    }
    return out;
  }

  /// ประมูล cm-api → ช่องเดิม
  static Map<String, dynamic> quotation(Map<String, dynamic> a, {List<Map<String, dynamic>>? bids}) {
    final q = a['quantity'] is Map ? Map<String, dynamic>.from(a['quantity'] as Map) : const <String, dynamic>{};
    final images = a['images'] is List ? (a['images'] as List).map((e) => '$e').toList() : const <String>[];
    final description = a['description']?.toString() ?? '';
    return {
      'quotation_id': '${a['product_id'] ?? ''}',
      'quotation_more_information_id': '${a['id'] ?? ''}',
      'quotation_type_code': a['type'] ?? '',
      'short_text': a['title'] ?? '',
      'description': description,
      'purchase_message': description,
      'item_note': a['notes'] ?? '',
      'auction_start_date': a['starts_at'] ?? '',
      'auction_end_date': a['ends_at'] ?? '',
      'quotation_image': jsonEncode(images), // URL เต็ม
      'star_price': _num(a['start_price']),
      'current_price': _num(a['current_price']),
      'minimum_increase': _num(a['step']),
      'number_bidders': _num(a['bidder_count']),
      // จำนวนครั้งที่เสนอราคา (หน้ารายละเอียดเคยขึ้น 0 ครั้งเสมอเพราะไม่ได้แปลงช่องนี้ · พบจาก test J1 2 ธ.ค. 2026)
      'total_bids': _num(a['bid_count']),
      'status': '1', // cm-api ส่งเฉพาะที่อนุมัติแล้ว
      'state': a['state'] ?? '',
      'quantity': _num(q['total'] ?? 1),
      'current_quantity_sold': _num(q['reserved'] ?? 0),
      'max_quantity_available': _num(q['total'] ?? 0),
      'customer_id': '${a['seller_customer_id'] ?? ''}',
      if (a['mine'] is Map) 'mine': a['mine'],
      if (bids != null) 'bid_history': bids,
    };
  }

  /// ประวัติเสนอราคา cm-api → ช่องเดิม (เรียงเก่า → ใหม่)
  /// ของคนอื่นชื่อถูกปิดบังจากเซิร์ฟเวอร์ · ของฉันใส่รหัสและเบอร์ของฉัน ให้โค้ดเดิมที่หา "ของฉัน" ใช้ต่อได้
  static Future<List<Map<String, dynamic>>> _bids(List rows) async {
    final prefs = await SharedPreferences.getInstance();
    final myId = prefs.getString('id') ?? '';
    final myPhone = prefs.getString('phone_number') ?? '';
    final out = rows.whereType<Map>().map((raw) {
      final b = Map<String, dynamic>.from(raw);
      final mine = b['is_mine'] == true;
      final amount = _num(b['amount']);
      final quantity = _num(b['quantity'] ?? 1);
      return <String, dynamic>{
        'bid_id': '${b['id'] ?? ''}',
        'bidder_id': mine ? myId : '',
        'bidder_name': mine ? myPhone : (b['bidder'] ?? ''),
        'bid_amount': amount,
        'quantity_requested': quantity,
        'total_amount': amount * quantity,
        'bid_time': b['bid_at'] ?? '',
        'is_mine': mine,
      };
    }).toList();
    out.sort((x, y) => '${x['bid_time']}'.compareTo('${y['bid_time']}'));
    return out;
  }

  static num _num(Object? v) => v is num ? v : num.tryParse('${v ?? ''}') ?? 0;

  static Map<String, dynamic>? _map(Object? v) => v is Map ? Map<String, dynamic>.from(v) : null;
}
