import '../core/app_error.dart';
import '../core/cm_api.dart';
import '../models/coupon_model.dart';
import 'auction_cm.dart';

/// จำนวนคูปองแยกตามสถานะ (เหมือน `meta.stats` ของ `GET /coupons`)
class CouponStats {
  const CouponStats({this.total = 0, this.active = 0, this.used = 0, this.expired = 0, this.cancelled = 0});

  final int total;
  final int active;
  final int used;
  final int expired;
  final int cancelled;

  /// นับจากรายการ (สถานะจากเซิร์ฟเวอร์คิดวันหมดอายุมาแล้ว)
  factory CouponStats.of(List<Coupon> coupons) => CouponStats(
        total: coupons.length,
        active: coupons.where((c) => c.status == 'active').length,
        used: coupons.where((c) => c.status == 'used').length,
        expired: coupons.where((c) => c.status == 'expired').length,
        cancelled: coupons.where((c) => c.status == 'cancelled').length,
      );
}

/// ยอดส่วนลดที่เซิร์ฟเวอร์คำนวณ (`POST /coupons/{code}/quote`)
class CouponQuote {
  const CouponQuote({required this.amount, required this.discount, required this.total});

  final double amount;
  final double discount;
  final double total;

  factory CouponQuote.fromJson(Map<String, dynamic> j) => CouponQuote(
        amount: _d(j['amount']),
        discount: _d(j['discount']),
        total: _d(j['total']),
      );
}

/// ประมูลที่ฉันชนะ/จองได้แล้ว ที่ใช้คูปองได้ (จาก `GET /me/bids` ที่ `won` = true)
class WonAuction {
  const WonAuction({required this.auctionId, required this.title, required this.type, required this.amount});

  /// รหัสประมูล (`id` ของ cm-api = quotation_more_information_id เดิม) ใช้ส่งไป `/use`
  final String auctionId;
  final String title;
  final String type;

  /// ยอดที่ต้องจ่าย: AS01/AS02 ราคาที่ชนะ · AS03 ยอดจองรวมของฉัน
  final double amount;
}

/// คูปองของฉันทาง cm-api (`/biddee/coupons*`) ตามสัญญา `cm-api/docs/contracts/06-coupons-chat.md` (ข้อ T6)
///
/// - ใช้ได้เฉพาะเมื่อ [CmApi.enabled] · ทางเดิมไม่มีระบบคูปอง (เดิมเป็น mock ที่ปิดไว้ทั้งไฟล์ ผู้ใช้ไม่เห็นเมนู)
/// - ผู้ใช้มาจาก token: ไม่ส่ง user_id · คูปองของคนอื่นเซิร์ฟเวอร์ตอบ 404
/// - คูปองรางวัลเซิร์ฟเวอร์ออกเองเมื่อเสนอราคา/จองครั้งแรก (แอปไม่ต้องสร้าง)
/// - error ของเซิร์ฟเวอร์เป็น AppError พร้อมข้อความไทย (`COUPON_NOT_FOUND` `COUPON_UNAVAILABLE`
///   `COUPON_NOT_USABLE` `COUPON_MIN_PURCHASE` `AUCTION_NOT_WON` `COUPON_ALREADY_APPLIED`)
class CouponService {
  CouponService._();

  /// คูปองทั้งหมดของฉัน (ใหม่ → เก่า) · แยกแท็บในเครื่อง ยิงครั้งเดียวแทนแท็บละครั้ง
  static Future<List<Coupon>> list() async {
    final data = await CmApi.call('GET', '/biddee/coupons');
    return _rows(data).map(Coupon.fromJson).toList();
  }

  /// คูปองใบเดียวของฉัน (หน้ารายละเอียด)
  static Future<Coupon> detail(String code) async =>
      Coupon.fromJson(_map(await CmApi.call('GET', '/biddee/coupons/${Uri.encodeComponent(code)}')));

  /// กรอกรหัสโปรโมชันรับคูปอง → คูปองใบใหม่
  static Future<Coupon> claim(String claimCode) async =>
      Coupon.fromJson(_map(await CmApi.call('POST', '/biddee/coupons/claim', body: {'code': claimCode.trim()})));

  /// ดูว่าลดเท่าไรกับยอด [amount] (ยังไม่ตัดคูปอง)
  static Future<CouponQuote> quote(String code, double amount) async => CouponQuote.fromJson(
      _map(await CmApi.call('POST', '/biddee/coupons/${Uri.encodeComponent(code)}/quote', body: {'amount': amount})));

  /// ใช้คูปองกับประมูลที่ฉันชนะ → คูปองสถานะ used พร้อม used_discount
  static Future<Coupon> use(String code, String auctionId) async => Coupon.fromJson(_map(await CmApi.call(
      'POST', '/biddee/coupons/${Uri.encodeComponent(code)}/use',
      body: {'auction_id': int.tryParse(auctionId) ?? auctionId})));

  /// จำนวนคูปองที่ใช้ได้ (ตัวเลขบนไอคอนหน้าแรก) · ไม่ใช้ cm-api หรือโหลดไม่ได้คืน 0 (ไม่รบกวนหน้าแรก)
  static Future<int> activeCount() async {
    if (!CmApi.enabled) return 0;
    try {
      return CouponStats.of(await list()).active;
    } catch (_) {
      return 0;
    }
  }

  /// ประมูลที่ใช้คูปองไปแล้ว (ส่งเป็น exclude ของ [wonAuctions]) · นับเฉพาะคูปองสถานะ used เหมือนเซิร์ฟเวอร์
  /// (`COUPON_ALREADY_APPLIED` ตรวจเฉพาะ used) คูปองที่ถูกยกเลิกไม่กันประมูลนั้น
  static Set<String> usedAuctionIds(Iterable<Coupon> coupons) =>
      {for (final c in coupons) if (c.isUsed && c.usedAuctionId != null) c.usedAuctionId!};

  /// ประมูลที่ฉันชนะ/จองได้แล้ว ตัดรายการที่อยู่ใน [exclude] (ใช้คูปองไปแล้ว · 1 ประมูลใช้ได้ 1 ใบ)
  static Future<List<WonAuction>> wonAuctions({Set<String> exclude = const {}}) async {
    final rows = await AuctionCm.myBids();
    return [
      for (final r in rows)
        if (r['won'] == true && !exclude.contains('${r['quotation_more_information_id']}'))
          WonAuction(
            auctionId: '${r['quotation_more_information_id']}',
            title: '${r['short_text'] ?? ''}',
            type: '${r['quotation_type_code'] ?? ''}',
            amount: _d(r['total_amount']),
          ),
    ];
  }

  static List<Map<String, dynamic>> _rows(Object? data) =>
      data is List ? data.whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList() : const [];

  static Map<String, dynamic> _map(Object? data) {
    if (data is Map) return Map<String, dynamic>.from(data);
    throw const AppError(AppErrorKind.badResponse);
  }
}

double _d(Object? v) => v is num ? v.toDouble() : double.tryParse('${v ?? ''}') ?? 0;
