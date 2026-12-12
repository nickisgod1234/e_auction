import 'package:e_auction/core/cm_api.dart';
import 'package:e_auction/services/auction_cm.dart';
import 'dart:convert';
import 'package:e_auction/core/api_client.dart';
import 'package:e_auction/core/app_error.dart';
import 'package:e_auction/core/app_log.dart';
import 'package:e_auction/views/config/config_prod.dart';
import 'package:e_auction/core/app_url.dart';
import 'package:e_auction/core/server_clock.dart';
import 'package:e_auction/utils/time_calculator.dart';
import 'package:e_auction/models/bid_record.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// ประวัติ สถิติ และอันดับการประมูลของผู้ใช้ (ตัวนำร่องของ lib/core ขั้น 0)
/// เรียกเซิร์ฟเวอร์ผ่าน [ApiClient] เท่านั้น เมื่อมีปัญหาจะโยน [AppError]
class UserBidHistoryService {
  static String get baseUrl =>
      '${Config.apiUrlAuction}/${Config.erpCloudmate}/modules/sales/controllers/list_quotation_type_auction_price_controller.php';

  /// test เปลี่ยนเป็นตัวปลอมได้
  static ApiClient get _api => ApiClient.instance;

  /// อันดับของฉันต่อประมูล (id → rank) จาก /me/bids ล่าสุด (ทาง cm-api)
  static final Map<String, String> _cmRanks = {};

  // ดึงประวัติการประมูลของผู้ใช้
  // เซิร์ฟเวอร์ส่งมาได้ทั้ง List ของ bid หรือ Map ที่มี status/data
  // จึงแปลงให้เป็นรูป {status, data: {bid_history}} แบบเดียวกันเสมอ
  static Future<Map<String, dynamic>> getUserBidHistory(String bidderId) async {
    // ทาง cm-api: ของฉันจาก token (ไม่ส่ง bidder_id · คนอื่นขอประวัติของเราไม่ได้)
    if (CmApi.enabled) {
      final rows = await AuctionCm.myBids();
      // จำอันดับไว้ให้การ์ด "กำลังประมูล" อ่านต่อโดยไม่ต้องถามเซิร์ฟเวอร์ทีละประมูล
      _cmRanks
        ..clear()
        ..addAll({
          for (final r in rows)
            if (r['rank'] != null) '${r['quotation_more_information_id']}': '${r['rank']}',
        });
      return {
        'status': 'success',
        'data': {'bid_history': rows},
      };
    }
    final data = await _api.getJson(baseUrl,
        query: {'action': 'user_bid_history', 'bidder_id': bidderId});

    if (data is List) {
      AppLog.d('ประวัติการประมูล ${data.length} รายการ');
      return {
        'status': 'success',
        'data': {'bid_history': data},
      };
    }
    if (data is Map<String, dynamic>) return data;
    return {
      'status': 'success',
      'data': {'bid_history': []},
    };
  }

  // ดึงสถิติการประมูลของผู้ใช้
  static Future<Map<String, dynamic>> getUserBidStats(String bidderId) async {
    final data = await _api.getJson(baseUrl,
        query: {'action': 'user_bid_stats', 'bidder_id': bidderId});
    if (data is Map<String, dynamic>) return data;
    throw AppError(AppErrorKind.badResponse, cause: data);
  }

  /// ดึงข้อมูล user bid ranking สำหรับ auction เฉพาะรายการ
  /// ดึงไม่ได้คืนรายการว่าง (หน้าจอใช้แสดงอันดับเสริม ไม่ควรทำให้หน้าพัง)
  static Future<List<dynamic>> getUserBidRanking(String auctionId) async {
    // ทาง cm-api: อันดับมากับ /me/bids แล้ว (ช่อง my.rank) ไม่เรียก user_bid_ranking ของ ERP เดิม
    if (CmApi.enabled) {
      final rank = _cmRanks[auctionId];
      if (rank == null) return [];
      final prefs = await SharedPreferences.getInstance();
      return [
        {'bidder_id': prefs.getString('id') ?? '', 'rank': rank},
      ];
    }
    try {
      final data = await _api.getJson(baseUrl,
          query: {'id': auctionId, 'action': 'user_bid_ranking'});
      return data is List ? data : [];
    } on AppError catch (error) {
      AppLog.w('ดึงอันดับการประมูลไม่ได้: ${error.kind.name}');
      return [];
    }
  }

  /// ประวัติดิบ → BidRecord (T5)
  static List<BidRecord> toBidRecords(List<dynamic> bidHistory) =>
      convertBidHistoryToAppFormat(bidHistory).map(BidRecord.fromApp).toList();

  // แปลงข้อมูล bid history เป็นรูปแบบที่ใช้ในแอป
  static List<Map<String, dynamic>> convertBidHistoryToAppFormat(
      List<dynamic> bidHistory) {
    return bidHistory.map((bid) {

      // แปลง quotation_image จาก JSON string เป็น List
      List<String> images = [];
      String imageUrl = 'assets/images/noimage.jpg';
      
      try {
        if (bid['quotation_image'] != null &&
            bid['quotation_image'].toString().isNotEmpty) {
          final imageData = jsonDecode(bid['quotation_image']);
          if (imageData is List && imageData.isNotEmpty) {
            images = imageData.cast<String>();
            if (images.isNotEmpty && images.first.startsWith('http')) {
              imageUrl = AppUrl.secure(images.first); // cm-api ส่ง URL เต็ม
            } else if (images.isNotEmpty && images.first.isNotEmpty) {
              // สร้าง URL รูปภาพ
              final baseImageUrl = 'https://cm-mecustomers.com/${Config.erpCloudmate}/modules/sales/uploads/quotation/${images.first}';
              imageUrl = baseImageUrl;
            }
          }
        }
        // ถ้า quotation_image ว่างหรือพาร์สไม่ผ่าน ปล่อยให้ imageUrl เป็น
        // assets/images/noimage.jpg ตามค่าเริ่มต้น แล้วให้หน้าจอไปเรียก
        // getAuctionImageWithFallback() ดึงรูปจริงจาก quotation_id เอง
      } catch (e) {
        images = [];
      }

      return {
        'id': bid['quotation_more_information_id']?.toString() ?? '',
        'quotation_more_information_id':
            bid['quotation_more_information_id']?.toString() ?? '',
        'title': bid['short_text'] ??
            bid['quotation_description'] ??
            'ไม่ระบุชื่อสินค้า',
        'myBid': double.tryParse(bid['bid_amount']?.toString() ?? '0') ?? 0,
        'currentPrice':
            double.tryParse(bid['current_price']?.toString() ?? '0') ?? 0,
        'startingPrice':
            double.tryParse(bid['star_price']?.toString() ?? '0') ?? 0,
        'minimumIncrease':
            double.tryParse(bid['minimum_increase']?.toString() ?? '5') ?? 5,
        'bidTime': bid['bid_time'] ?? '',
        'quotationId': bid['quotation_id']?.toString() ?? '',
        'quotationSequence': bid['quotation_sequence'] ?? '',
        'quotationMainId': bid['quotation_main_id']?.toString() ?? '',
        'bidId': bid['bid_id']?.toString() ?? '',
        'bidderName': bid['bidder_name'] ?? '',
        'images': images,
        'image': imageUrl,
        'status': _determineBidStatus(bid),
        'timeRemaining': _calculateTimeRemaining(bid),
        'bidCount': 1, // จะต้องดึงจาก API อื่น
        'myBidRank': 1, // จะต้องดึงจาก API อื่น
        'description': bid['short_text'] ??
            bid['quotation_description'] ??
            'ไม่มีคำอธิบาย',
        'sellerName': 'CloudmateTH', // จะต้องดึงจาก API อื่น
        'sellerRating': '4.5', // จะต้องดึงจาก API อื่น
        'auction_end_date':
            bid['auction_end_date'] ?? bid['auction_end_time'] ?? '',
        'quotation_type_code': bid['quotation_type_code']?.toString() ?? '',
        'type_code': bid['type_code']?.toString() ?? '',
        // ข้อมูลเพิ่มเติมสำหรับ AS03
        'quantity_requested': int.tryParse(bid['quantity_requested']?.toString() ?? '0') ?? 0,
        'total_amount': double.tryParse(bid['total_amount']?.toString() ?? '0') ?? 0,
        'auction_type': bid['auction_type']?.toString() ?? '',
        'quantity_discount_enabled': bid['quantity_discount_enabled']?.toString() ?? '',
        'current_quantity_sold': int.tryParse(bid['current_quantity_sold']?.toString() ?? '0') ?? 0,
        'max_quantity_available': int.tryParse(bid['max_quantity_available']?.toString() ?? '0') ?? 0,
      };
    }).toList();
  }

  // กำหนดสถานะการประมูล (T13: เดิมคืน 'active' ทุกแถว)
  // winning กำลังชนะ · outbid ถูกแซง · won ชนะ · lost ไม่ชนะ · active ลดจำนวน AS03 ที่ยังไม่ปิด
  // cm-api ส่ง is_leading / won มาให้ · ทางเดิมเทียบราคาของฉันกับราคานำตามประเภท
  static String _determineBidStatus(Map<String, dynamic> bid) {
    if (bid['won'] == true) return 'won';
    final type = (bid['quotation_type_code'] ?? '').toString().toUpperCase();
    final end = _endDate(bid);
    final ended = end != null && !ServerClock.now().isBefore(end);
    if (type == 'AS03') return 'active'; // จองตามจำนวน ไม่มีการแข่งราคา

    bool? leading = bid['is_leading'] is bool ? bid['is_leading'] as bool : null;
    if (leading == null) {
      final my = double.tryParse(bid['bid_amount']?.toString() ?? '');
      final current = double.tryParse(bid['current_price']?.toString() ?? '');
      if (my == null || current == null || my <= 0 || current <= 0) return 'active';
      // AS02 ประมูลย้อนกลับ ต่ำสุดชนะ · อื่นๆ สูงสุดชนะ
      leading = type == 'AS02' ? my <= current : my >= current;
    }
    if (ended) return leading ? 'won' : 'lost';
    return leading ? 'winning' : 'outbid';
  }

  static DateTime? _endDate(Map<String, dynamic> bid) {
    final raw = (bid['auction_end_date'] ?? bid['auction_end_time'] ?? '').toString();
    return raw.isEmpty ? null : DateTime.tryParse(raw);
  }

  // คำนวณเวลาที่เหลือ (เดิมใส่ 'เหลือ 2:30:45' ตายตัว)
  static String _calculateTimeRemaining(Map<String, dynamic> bid) {
    final end = _endDate(bid);
    if (end == null) return 'ไม่ระบุเวลา';
    final start = DateTime.tryParse((bid['auction_start_date'] ?? '').toString()) ?? DateTime(2000);
    return TimeCalculator.calculateTimeRemaining(startDate: start, endDate: end, status: '');
  }
}
