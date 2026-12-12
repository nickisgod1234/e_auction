
import 'package:shared_preferences/shared_preferences.dart';

import '../core/api_client.dart';
import '../core/app_error.dart';
import '../core/app_log.dart';
import '../core/cm_api.dart';
import 'auction_cm.dart';
export 'auction_cm.dart' show AuctionStateSnapshot;
import 'auth_service/cm_auth_service.dart';
import '../core/server_clock.dart';
import '../views/config/config_prod.dart';

/// ทำไมกดลงประมูลไม่ได้ (ข้อ T8)
enum BidBlock {
  /// ยังไม่ login: ไม่มีรหัสผู้ใช้ในเครื่อง
  notLoggedIn,

  /// ยังไม่ถึงเวลาเริ่ม
  notStarted,

  /// หมดเวลาแล้ว (นับด้วยเวลาเซิร์ฟเวอร์)
  ended,

  /// ทาง cm-api: ยังไม่ได้กรอกชื่อ (เซิร์ฟเวอร์ตอบ 403 PROFILE_INCOMPLETE) · หน้าจอเปิดฟอร์มกรอกชื่อ
  profileIncomplete,
}

/// ผลการส่งราคา
class BidResult {
  const BidResult.ok(this.calculation)
      : success = true,
        message = null,
        code = null;
  const BidResult.rejected(this.message, {this.code})
      : success = false,
        calculation = null;

  final bool success;

  /// ข้อความจากเซิร์ฟเวอร์เมื่อไม่รับราคา (อาจว่าง)
  final String? message;

  /// ข้อความคำนวณที่ ERP ส่งมาเมื่อสำเร็จ (อาจว่าง)
  final String? calculation;

  /// รหัส error ของ cm-api (เช่น PROFILE_INCOMPLETE) · ทางเดิม null
  final String? code;
}

/// เสนอราคาประมูล AS01 / AS02 (ขั้น 4)
///
/// - ทุกคำขอผ่าน [ApiClient]: มีเวลารอ ตรวจใบรับรอง ไม่สร้างตัวเชื่อมต่อใหม่ทุกรอบ (ข้อ F2 F3 S1)
/// - ตรวจก่อนเปิดช่องกรอกราคา: login แล้ว · ถึงเวลาเริ่ม · ยังไม่หมดเวลา ([check]) (ข้อ T8)
///   เซิร์ฟเวอร์ยังต้องกันเองด้วย (ข้อ B1) เพราะแอปถูกแก้ได้
class BidService {
  const BidService();

  /// คูปองรางวัลจากการเสนอราคาครั้งล่าสุด (ทาง cm-api · null = ไม่ได้)
  static Map<String, dynamic>? lastCoupon;

  String get _url {
    var base = Config.apiUrlAuction;
    return '$base/${Config.erpCloudmate}/modules/sales/controllers/list_quotation_type_auction_price_controller.php';
  }

  /// ข้อมูลล่าสุดของประมูลหนึ่งรายการ (ราคา · เวลา · ประวัติ) · ไม่พบคืน null
  Future<Map<String, dynamic>?> latest(String quotationId) async {
    if (CmApi.enabled) return AuctionCm.detail(quotationId);
    final data = await ApiClient.instance.getJson(_url, query: {'id': quotationId});
    if (data is Map && data['quotation_more_information_id'] != null) {
      return Map<String, dynamic>.from(data);
    }
    return null;
  }

  /// ทาง cm-api: สถานะย่อของประมูล (version + ETag) ใช้ถามถี่แทนรายละเอียดเต็ม (F1)
  /// คืน null = ไม่มีอะไรเปลี่ยนจาก [etag] (304) · ทางเดิมไม่มี endpoint นี้ โยน AppError ให้หน้าจอใช้ [latest] แทน
  Future<AuctionStateSnapshot?> state(String quotationId, {String? etag}) {
    if (!CmApi.enabled) throw const AppError(AppErrorKind.unknown);
    return AuctionCm.state(quotationId, etag: etag);
  }

  /// ประวัติผู้จอง/ผู้เสนอราคาของประมูลหนึ่งรายการ (ทางเดิม action=bid_history) · โหลดไม่ได้คืน null
  /// ทาง cm-api ประวัติมากับ [latest] แล้ว จึงคืน null
  Future<List<dynamic>?> bidHistory(String quotationId) async {
    if (CmApi.enabled) return null;
    try {
      final data = await ApiClient.instance.getJson(_url, query: {'id': quotationId, 'action': 'bid_history'});
      return data is List ? data : null;
    } on AppError {
      return null;
    }
  }

  /// เหตุที่กดลงประมูลไม่ได้ · null = กดได้
  /// [auction] ใช้ `auction_start_date` / `auction_end_date` (หรือ `start_date` / `end_date` ของการ์ด)
  static Future<BidBlock?> check(Map<String, dynamic> auction, {DateTime? now}) async {
    final prefs = await SharedPreferences.getInstance();
    if ((prefs.getString('id') ?? '').isEmpty) return BidBlock.notLoggedIn;
    final time = timeBlock(auction, now: now);
    if (time != null) return time;
    if (CmApi.enabled && prefs.getBool(CmAuthService.profileCompleteKey) == false) return BidBlock.profileIncomplete;
    return null;
  }

  /// ตรวจเฉพาะเวลา (ใช้ตอนวาดปุ่ม ไม่ต้องรออ่านเครื่อง)
  static BidBlock? timeBlock(Map<String, dynamic> auction, {DateTime? now}) {
    final at = now ?? ServerClock.now();
    final start = _date(auction['auction_start_date'] ?? auction['start_date']);
    final end = _date(auction['auction_end_date'] ?? auction['end_date']);
    if (end != null && !at.isBefore(end)) return BidBlock.ended;
    if (start != null && at.isBefore(start)) return BidBlock.notStarted;
    return null;
  }

  /// ข้อความไทยของเหตุที่กดไม่ได้
  static String message(BidBlock block) => switch (block) {
        BidBlock.notLoggedIn => 'กรุณาเข้าสู่ระบบก่อนลงประมูล',
        BidBlock.notStarted => 'ประมูลนี้ยังไม่เริ่ม',
        BidBlock.ended => 'ประมูลนี้ปิดแล้ว',
        BidBlock.profileIncomplete => 'กรุณากรอกชื่อ-นามสกุลก่อนลงประมูล',
      };

  /// ส่งราคา · เน็ตหลุด/เซิร์ฟเวอร์ล่มโยน [AppError] · เซิร์ฟเวอร์ไม่รับคืน [BidResult.rejected]
  Future<BidResult> place({
    required String quotationId,
    required String minimumIncrease,
    required String bidAmount,
    required String bidderId,
    required String bidderName,
  }) async {
    // ทาง cm-api: ส่งแค่ราคา ผู้เสนอมาจาก token ขั้นราคาและเวลาปิดตรวจที่เซิร์ฟเวอร์ (B1)
    if (CmApi.enabled) {
      try {
        final r = await AuctionCm.placeBid(quotationId, num.parse(bidAmount));
        lastCoupon = r.coupon;
        return const BidResult.ok(null);
      } on AppError catch (error) {
        if (error.code == 'PROFILE_INCOMPLETE') await CmAuthService.markProfileIncomplete();
        if (error.kind == AppErrorKind.rejected) return BidResult.rejected(error.message, code: error.code);
        rethrow;
      }
    }
    final data = await ApiClient.instance.postJson(_url, {
      'minimum_increase': minimumIncrease,
      'bid_amount': bidAmount,
      'bidder_id': bidderId,
      'bidder_name': bidderName,
    }, query: {
      'id': quotationId,
    });
    if (data is Map && data['status'] == 'success') {
      final inner = data['data'];
      return BidResult.ok(inner is Map ? inner['calculation']?.toString() : null);
    }
    final message = data is Map ? data['message']?.toString() : null;
    AppLog.w('ERP ไม่รับราคา: ${message ?? 'ไม่มีข้อความ'}');
    return BidResult.rejected(message);
  }

  /// จองสินค้า AS03 ตามจำนวน (action=place_bid) · คืนข้อมูลประมูลล่าสุดหลังจอง (อาจเป็น null)
  /// เซิร์ฟเวอร์ไม่รับโยน [ReservationRejected] พร้อมเหตุผล · เน็ต/เซิร์ฟเวอร์ล่มโยน [AppError]
  Future<Map<String, dynamic>?> reserve({
    required String quotationId,
    required int quantity,
    required num price,
    required String bidderId,
    required String bidderName,
  }) async {
    // ทาง cm-api: ส่งแค่จำนวน ราคาเหมาและยอดคงเหลือตรวจที่เซิร์ฟเวอร์ (กันจองเกิน)
    if (CmApi.enabled) {
      try {
        return await AuctionCm.reserve(quotationId, quantity);
      } on AppError catch (error) {
        if (error.code == 'PROFILE_INCOMPLETE') await CmAuthService.markProfileIncomplete();
        if (error.kind == AppErrorKind.rejected) throw ReservationRejected(error.message, code: error.code);
        rethrow;
      }
    }
    final data = await ApiClient.instance.postJson(_url, {
      'bidder_id': int.tryParse(bidderId) ?? 0,
      'bidder_name': bidderName,
      'bid_amount': price.toDouble(),
      'quantity_requested': quantity,
    }, query: {
      'id': quotationId,
      'action': 'place_bid',
    });
    if (data is Map && data['status'] == 'success') {
      final inner = data['data'];
      final auction = inner is Map ? inner['auction'] : null;
      return auction is Map ? Map<String, dynamic>.from(auction) : null;
    }
    // รูปแบบเก่าบางรุ่นตอบข้อมูลประมูลตรงๆ เมื่อสำเร็จ
    if (data is Map && data['quotation_more_information_id'] != null) return Map<String, dynamic>.from(data);
    final message = data is Map ? data['message']?.toString() : null;
    AppLog.w('ERP ไม่รับการจอง: ${message ?? 'ไม่มีข้อความ'}');
    throw ReservationRejected(message);
  }

  static DateTime? _date(Object? value) {
    final text = value?.toString() ?? '';
    return text.isEmpty ? null : DateTime.tryParse(text);
  }
}

/// ERP ไม่รับการจอง (เช่น ของไม่พอ) · [message] เป็นข้อความจากเซิร์ฟเวอร์ อาจว่าง
class ReservationRejected implements Exception {
  const ReservationRejected(this.message, {this.code});
  final String? message;

  /// รหัส error ของ cm-api (เช่น PROFILE_INCOMPLETE) · ทางเดิม null
  final String? code;
}

/// เฝ้าการเปลี่ยนแปลงของประมูลหนึ่งรายการด้วยสถานะย่อ + ETag (ทาง cm-api · F1)
/// ใช้ร่วมกันหน้าราคา realtime (AS01/AS02) และหน้าจอง AS03: ถามถี่ได้เพราะคำตอบเล็กมาก (ไม่เปลี่ยน = 304 ไม่มีเนื้อหา)
/// แล้วดึงรายละเอียด + ประวัติเต็มเฉพาะเมื่อ version เปลี่ยน
class AuctionStateWatch {
  AuctionStateWatch(this.quotationId, {BidService service = const BidService()}) : _service = service;

  final String quotationId;
  final BidService _service;

  String? _etag;
  String? _version;

  /// สถานะย่อล่าสุดที่ได้ (null = ยังไม่เคยได้)
  AuctionStateSnapshot? last;

  /// เวลา (เซิร์ฟเวอร์) ที่เห็นการเสนอราคา/จองใหม่ครั้งล่าสุดระหว่างเปิดหน้า
  DateTime? lastBidSeenAt;

  /// true = มีอะไรเปลี่ยน (หรือรอบแรก) ควรดึงรายละเอียดเต็ม · false = เหมือนเดิม
  /// ถามสถานะย่อไม่ได้ (เซิร์ฟเวอร์รุ่นที่ยังไม่มี endpoint นี้ / เน็ตหลุด) = true ให้หน้าจอดึงเต็มแบบเดิม
  Future<bool> check() async {
    final AuctionStateSnapshot? snap;
    try {
      snap = await _service.state(quotationId, etag: _etag);
    } on AppError catch (error) {
      AppLog.d('ถามสถานะย่อของประมูลไม่ได้ (${error.kind.name}) ดึงรายละเอียดเต็มแทน');
      return true;
    }
    if (snap == null) return false;
    final previous = last;
    if (previous != null && snap.lastBidId != previous.lastBidId) lastBidSeenAt = ServerClock.now();
    final changed = snap.version != _version;
    _etag = snap.etag;
    _version = snap.version;
    last = snap;
    return changed;
  }

  /// ลืม ETag/version ที่จดไว้ ให้รอบถัดไปถือว่าเปลี่ยน (ดึงเต็มใหม่)
  /// เรียกเมื่อ [check] บอกว่าเปลี่ยนแต่หน้าจอดึงรายละเอียดเต็มไม่สำเร็จ
  /// ไม่งั้นรอบถัดไปได้ 304 แล้วข้อมูลบนจอค้างเป็นค่าเก่า (พบจากผลตรวจ F1)
  void reset() {
    _etag = null;
    _version = null;
  }

  /// ปิดรับแล้วตามสถานะย่อ (หมดเวลา / จองครบ / ไม่อนุมัติ)
  bool get closed => last?.closed ?? false;

  /// ช่วงถามรอบถัดไป: 3 วิเมื่อเหลือ ≤ 5 นาที หรือมีคนเสนอ/จองภายใน 1 นาที · นอกนั้น 10 วิ
  static Duration interval({DateTime? endsAt, DateTime? lastBidAt, DateTime? now}) {
    final at = now ?? ServerClock.now();
    if (endsAt != null) {
      final left = endsAt.difference(at);
      if (!left.isNegative && left <= const Duration(minutes: 5)) return fast;
    }
    if (lastBidAt != null && at.difference(lastBidAt).abs() <= const Duration(minutes: 1)) return fast;
    return slow;
  }

  static const Duration fast = Duration(seconds: 3);
  static const Duration slow = Duration(seconds: 10);
}
