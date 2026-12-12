import 'package:e_auction/models/winner.dart';
import 'package:e_auction/core/server_clock.dart';
import 'package:e_auction/core/app_error.dart';
import 'package:e_auction/core/app_log.dart';
import 'package:e_auction/core/cm_api.dart';
import 'package:e_auction/services/auth_service/cm_auth_service.dart';
import 'package:e_auction/services/winner_cm.dart';
import 'dart:convert';
import 'package:http/http.dart' as http;
import 'package:e_auction/core/api_client.dart';
import 'package:e_auction/views/config/config_prod.dart';

class WinnerService {
  static const Map<String, dynamic> _autoAnnounced = {
    'status': 'error',
    'message': 'ระบบประกาศผู้ชนะอัตโนมัติเมื่อหมดเวลา ไม่ต้องกดประกาศเอง',
  };

  static String get baseUrl {
    final url = '${Config.apiUrlAuction}/${Config.erpCloudmate}/modules/sales/controllers/list_quotation_type_auction_price_controller.php';
    return url;
  }
  
  /// ตัวเชื่อมต่อกลางของแอป (ตรวจใบรับรอง มีเวลารอ) ใช้ตัวเดียวซ้ำ ไม่สร้างใหม่ทุกคำขอ
  static http.Client _getHttpClient() => ApiClient.instance.raw;

  // ดึงข้อมูลผู้ชนะของแต่ละการประมูล
  static Future<Map<String, dynamic>> getWinnerByAuctionId(
      String auctionId) async {
    // ทาง cm-api: ผลจาก /auctions/{id}/result (ไม่เรียก get_winner ของ ERP เดิม)
    if (CmApi.enabled) return WinnerCm.result(auctionId);
    try {
      final client = _getHttpClient();
      final response = await client.get(
        Uri.parse('$baseUrl?id=$auctionId&action=get_winner'),
      );

      if (response.statusCode == 200) {
        final data = jsonDecode(response.body);

        return data;
      } else {
        throw Exception('Failed to get winner: ${response.statusCode}');
      }
    } catch (e) {
      throw Exception('Error getting winner: $e');
    }
  }

  // ดึงข้อมูลผู้ชนะตาม user_id
  static Future<Map<String, dynamic>> getWinnersByUserId(String userId) async {
    // ทาง cm-api: ของฉันจาก token (/me/bids แถวที่ชนะ) ไม่ส่ง user_id และไม่เรียก get_all_winners ของ ERP เดิม
    if (CmApi.enabled) {
      try {
        return {'status': 'success', 'data': await WinnerCm.myWins()};
      } catch (e) {
        return {'status': 'error', 'message': AppError.from(e).message, 'data': null};
      }
    }
    try {
      final client = _getHttpClient();
      final response = await client.get(
        Uri.parse('$baseUrl?action=get_all_winners&winner_bidder_id=$userId'),
      );

      if (response.statusCode == 200) {
        final data = jsonDecode(response.body);

        // ถ้า API ส่งกลับมาเป็น List ให้ wrap เป็น Map
        if (data is List) {
          return {
            'status': 'success',
            'data': data,
          };
        }
        if (data is Map<String, dynamic>) {
          return data;
        }
        // กรณีอื่นๆ
        return {
          'status': 'error',
          'message': 'Unknown response format',
          'data': null,
        };
      } else {
        throw Exception('Failed to get user winners: ${response.statusCode}');
      }
    } catch (e) {
      return {
        'status': 'error',
        'message': e.toString(),
        'data': null,
      };
    }
  }

  // ดึงข้อมูลผู้ชนะทั้งหมด
  /// ผลที่ยกเลิกแล้ว (เฉพาะทาง cm-api · ทางเดิมไม่มีการยกเลิกผล คืนว่าง)
  static Future<List<Map<String, dynamic>>> getCancelledWinners() async {
    if (!CmApi.enabled) return const [];
    final raw = await WinnerCm.adminList('cancelled');
    final rows = convertWinnersToAppFormat(raw);
    for (var i = 0; i < rows.length; i++) {
      rows[i]['quotation_image'] = raw[i]['quotation_image']; // รูปให้การ์ดใช้
    }
    return rows;
  }

  /// ยกเลิกผลประมูล (เฉพาะทาง cm-api) · [reason] อย่างน้อย 3 ตัวอักษร · โยน [AppError] ข้อความไทยเมื่อไม่สำเร็จ
  /// คืนผลได้ภายหลัง ([restoreResult]) หรือประกาศผู้เสนอถัดไป ([announceNextWinner])
  static Future<WinnerResult> cancelResult(int resultId, String reason) => WinnerCm.cancel(resultId, reason);

  /// คืนผลที่ยกเลิกไว้ให้ผู้ชนะเดิม (เฉพาะทาง cm-api) · [reason] บังคับ 3–500 ตัว
  static Future<WinnerResult> restoreResult(int resultId, String reason) => WinnerCm.restore(resultId, reason);

  /// ประกาศผู้เสนอราคาอันดับถัดไปแทนผลที่ยกเลิก (เฉพาะทาง cm-api · AS03 ไม่รองรับ)
  static Future<WinnerResult> announceNextWinner(int resultId, {String? reason}) =>
      WinnerCm.announceNext(resultId, reason: reason);

  /// ประวัติยกเลิก/คืนผล/ประกาศถัดไป (เฉพาะทาง cm-api)
  static Future<WinnerHistory> resultHistory(int resultId) => WinnerCm.history(resultId);

  /// เบอร์เต็มของผู้ชนะ (เฉพาะทาง cm-api · ลง audit) แสดงแล้วไม่เก็บ
  static Future<String> revealWinnerPhone(int resultId) => WinnerCm.revealPhone(resultId);

  static Future<Map<String, dynamic>> getAllWinners() async {
    // ทาง cm-api: GET /biddee/admin/winners (สิทธิ์แอดมินจาก token · ไม่ใช่แอดมินโยน AppError ข้อความไทย)
    if (CmApi.enabled) return {'status': 'success', 'data': await WinnerCm.adminList('announced')};
    try {
      final client = _getHttpClient();
      final response = await client.get(
        Uri.parse('$baseUrl?action=get_all_winners'),
      );

      if (response.statusCode == 200) {
        final data = jsonDecode(response.body);

        // ถ้า API ส่งกลับมาเป็น List โดยตรง ให้ wrap เป็น Map
        if (data is List) {
          return {
            'status': 'success',
            'data': data,
          };
        }
        
        // ถ้าเป็น Map อยู่แล้ว ให้ return ตามเดิม
        if (data is Map<String, dynamic>) {
          return data;
        }

        // กรณีอื่นๆ
        return {
          'status': 'error',
          'message': 'Unknown response format',
          'data': null,
        };
      } else {
        throw Exception('Failed to get all winners: ${response.statusCode}');
      }
    } catch (e) {
      throw Exception('Error getting all winners: $e');
    }
  }

  /// เติมผลประมูล (จาก [getWinnerByAuctionId]) ลงข้อมูลที่หน้า "รายละเอียดการประมูล" ใช้
  ///
  /// - ชื่อ/เบอร์ผู้ชนะ: ใช้ชื่อที่ผู้ใช้กรอกในฟอร์ม ([savedName]) ก่อน ถ้าไม่มีใช้ชื่อจากผล
  /// - AS03 ทาง cm-api: เติมจำนวน/ยอดรวมของฉัน ราคาต่อชิ้น และยอดจองทั้งรอบ · ทางเดิม (ERP) ไม่มีช่องนี้ ข้อมูลคงเดิม
  static Map<String, dynamic> applyResult(
    Map<String, dynamic> detail,
    Map<String, dynamic>? result, {
    Map<String, String>? savedName,
  }) {
    final out = Map<String, dynamic>.from(detail);
    final data = result?['data'] is Map ? Map<String, dynamic>.from(result!['data'] as Map) : null;
    final hasSaved = savedName != null &&
        ((savedName['winner_firstname'] ?? '').isNotEmpty || (savedName['winner_lastname'] ?? '').isNotEmpty);
    if (hasSaved) {
      out['winner_firstname'] = savedName['winner_firstname'] ?? '';
      out['winner_lastname'] = savedName['winner_lastname'] ?? '';
      out['winner_phone'] = savedName['winner_phone'] ?? '';
    } else if (data != null) {
      out['winner_firstname'] = data['winner_firstname'];
      out['winner_lastname'] = data['winner_lastname'];
      out['winner_phone'] = data['winner_phone'];
    }
    if (data != null && data['quotation_type_code'] == 'AS03') {
      for (final k in const ['quotation_type_code', 'unit_price', 'my_quantity', 'my_total_amount', 'total_reserved_quantity', 'reserver_count']) {
        if (data[k] != null) out[k] = data[k];
      }
      // ราคาที่แสดงเป็นยอดรวมของฉัน (เดิมได้ราคาต่อชิ้นของผู้จองรายแรก)
      if (data['my_total_amount'] != null) out['finalPrice'] = data['my_total_amount'];
    }
    return out;
  }

  /// ข้อมูลผู้ชนะดิบ → Winner (T5)
  static List<Winner> toWinners(List<dynamic> winners) =>
      convertWinnersToAppFormat(winners).map(Winner.fromApp).toList();

  // แปลงข้อมูลผู้ชนะเป็นรูปแบบที่ใช้ในแอป
  static List<Map<String, dynamic>> convertWinnersToAppFormat(
      List<dynamic> winners) {
    return winners.map((winner) {
      // สร้างข้อมูลที่อยู่เต็มรูปแบบ
      final addressData = {
        'addr': winner['winner_address'] ?? winner['addr'] ?? '',
        'village': winner['winner_village'] ?? winner['village'] ?? '',
        'road': winner['winner_road'] ?? winner['road'] ?? '',
        'sub': winner['winner_sub'] ?? winner['sub'] ?? '',
        'postal_code': winner['winner_postal_code'] ?? winner['postal_code'] ?? '',
        'country': winner['winner_country'] ?? winner['country'] ?? 'Thailand',
      };

      return {
        'id': winner['quotation_more_information_id']?.toString() ?? '',
        'title': winner['short_text'] ??
            winner['quotation_description'] ??
            'ไม่ระบุชื่อสินค้า',
        'finalPrice':
            double.tryParse(winner['winning_amount']?.toString() ?? '0') ?? 0,
        'myBid':
            double.tryParse(winner['winning_amount']?.toString() ?? '0') ?? 0,
        'completedDate': _formatCompletedDate(winner['winner_announced_time']),
        'image': 'assets/images/noimage.jpg', // จะต้องดึงจาก API อื่น
        'status': 'won',
        'sellerName': 'CloudmateTH', // จะต้องดึงจาก API อื่น
        'paymentStatus': 'pending', // จะต้องดึงจาก API อื่น
        'auctionId': winner['quotation_sequence'] ?? '',
        'winnerId': winner['winner_id']?.toString() ?? '',
        'quotationId': winner['quotation_id']?.toString() ?? '',
        'winnerBidderId': winner['winner_bidder_id']?.toString() ?? '',
        'winnerBidderName': winner['winner_bidder_name'] ?? '',
        // AS03: ประเภท + จำนวนที่จอง (แท็บชนะของฉัน = จำนวนของฉัน การ์ดแสดง "จองได้ N ชิ้น" · หน้าแอดมิน = ยอดจองรวม) · ทางที่ไม่มีช่องนี้ไม่เติม
        if (winner['quotation_type_code'] != null) 'quotationTypeCode': winner['quotation_type_code'],
        if (winner['quotation_type_code'] == 'AS03' && winner['quantity'] != null) 'reservedQuantity': winner['quantity'],
        // ชื่อในป๊อปอัปรายละเอียด (มีเฉพาะทาง cm-api · ทางเดิมคงแสดงเหมือนเดิม)
        if (winner['winner_name'] != null) 'winnerName': winner['winner_name'],
        'winningBidId': winner['winning_bid_id']?.toString() ?? '',
        'auctionEndTime': winner['auction_end_time'] ?? '',
        'winnerAnnouncedTime': winner['winner_announced_time'] ?? '',
        'winnerStatus': winner['status'] ?? '',
        'winnerFirstname': winner['winner_firstname'] ?? '',
        'winnerLastname': winner['winner_lastname'] ?? '',
        'winnerPhone': winner['winner_phone'] ?? '',
        'winnerEmail': winner['winner_email'] ?? '',
        'winnerAddress': winner['winner_address'] ?? '',
        // ข้อมูลที่อยู่ใหม่
        'winnerVillage': winner['winner_village'] ?? winner['village'] ?? '',
        'winnerRoad': winner['winner_road'] ?? winner['road'] ?? '',
        'winnerPostalCode': winner['winner_postal_code'] ?? winner['postal_code'] ?? '',
        'winnerCountry': winner['winner_country'] ?? winner['country'] ?? 'Thailand',
        'winnerSub': winner['winner_sub'] ?? winner['sub'] ?? '',
        // สร้างที่อยู่เต็มรูปแบบ (ทาง cm-api เซิร์ฟเวอร์จัดรูปแบบมาแล้ว ใช้ตามนั้น)
        'winnerFullAddress':
            winner['result_id'] != null ? (winner['winner_address'] ?? '') : buildFullAddress(addressData),
        // เฉพาะทาง cm-api: ยกเลิกผล + เลขเอกสาร ERP
        if (winner['result_id'] != null) ...{
          'resultId': winner['result_id'],
          'resultStatus': winner['result_status'] ?? '',
          'erpPoRef': winner['erp_po_ref'] ?? '',
          'cancelledAt': winner['cancelled_at'] ?? '',
          'cancelReason': winner['cancel_reason'] ?? '',
          'resultVersion': winner['result_version'],
          'replacesResultId': winner['replaces_result_id'],
          'supersededByResultId': winner['superseded_by_result_id'],
          if (winner['result_actions'] != null) 'resultActions': winner['result_actions'],
          'winnerPhoneMasked': winner['winner_phone_masked'] ?? '',
          'canRevealPhone': winner['can_reveal_phone'] == true,
        },
        'quotationSequence': winner['quotation_sequence'] ?? '',
        'quotationDescription': winner['quotation_description'] ?? '',
        'shortText': winner['short_text'] ?? '',
        'itemNumber': winner['item_number'] ?? '',
        'quantity': winner['quantity'] ?? '',
        'countUnitId': winner['count_unit_id'] ?? '',
        'description': winner['short_text'] ??
            winner['quotation_description'] ??
            'ไม่มีคำอธิบาย',
        'auction_end_date':
            winner['auction_end_date'] ?? winner['auction_end_time'] ?? '',
        'announcedBy': winner['announced_by']?.toString() ?? '',
        'announcedAt': winner['announced_at'] ?? '',
      };
    }).toList();
  }

  // แปลงวันที่ให้เป็นรูปแบบที่อ่านง่าย
  static String _formatCompletedDate(String? dateString) {
    if (dateString == null || dateString.isEmpty) {
      return 'ไม่ระบุวันที่';
    }

    try {
      final date = DateTime.parse(dateString);
      final now = DateTime.now();
      final difference = now.difference(date);

      if (difference.inDays > 0) {
        return '${difference.inDays} วันที่แล้ว';
      } else if (difference.inHours > 0) {
        return '${difference.inHours} ชั่วโมงที่แล้ว';
      } else if (difference.inMinutes > 0) {
        return '${difference.inMinutes} นาทีที่แล้ว';
      } else {
        return 'เพิ่งเสร็จสิ้น';
      }
    } catch (e) {
      return 'ไม่ระบุวันที่';
    }
  }

  // ประกาศผู้ชนะ (เรียบง่าย - ส่งแค่ user_id)
  static Future<Map<String, dynamic>> announceWinner(
      String auctionId, String userId) async {
    // ทาง cm-api ประกาศผู้ชนะอัตโนมัติบนเซิร์ฟเวอร์ (biddee:close-auctions) และไม่เขียนทับ customer_id ผู้ขาย
    // ห้ามยิง announce_winner เดิม เพราะของเดิมเขียนทับ tb_quotation.customer_id เป็นผู้ชนะ (B3)
    if (CmApi.enabled) return _autoAnnounced;
    try {
      // ส่งแค่ user_id อย่างเดียว
      final Map<String, dynamic> requestBody = {
        'user_id': int.tryParse(userId) ?? 0,
      };

      AppLog.d('📤 ANNOUNCE: Sending request to announce winner for auction $auctionId');
      AppLog.d('📤 ANNOUNCE: Request body: ${jsonEncode(requestBody)}');

      final client = _getHttpClient();
      final response = await client.post(
        Uri.parse('$baseUrl?id=$auctionId&action=announce_winner'),
        headers: {
          'Content-Type': 'application/json',
        },
        body: jsonEncode(requestBody),
      );

      AppLog.d('📥 ANNOUNCE: Response status: ${response.statusCode}');
      AppLog.d('📥 ANNOUNCE: Response body: ${response.body}');

      if (response.statusCode == 200) {
        final data = jsonDecode(response.body);

        if (data['status'] == 'success') {
          AppLog.d('✅ ANNOUNCE: Winner announced successfully for auction $auctionId');
        } else {
          AppLog.d('⚠️ ANNOUNCE: API returned non-success status: ${data['status']}');
          AppLog.d('⚠️ ANNOUNCE: Message: ${data['message'] ?? 'No message'}');
        }
        return data;
      } else {
        // พยายาม parse error message จาก response
        String errorMessage = 'Failed to announce winner: ${response.statusCode}';
        try {
          final errorData = jsonDecode(response.body);
          errorMessage = errorData['message'] ?? errorData['error'] ?? errorMessage;
          AppLog.w('❌ ANNOUNCE: Error message from API: $errorMessage');
        } catch (e) {
          AppLog.w('❌ ANNOUNCE: Could not parse error response: ${response.body}');
        }
        throw Exception(errorMessage);
      }
    } catch (e) {
      AppLog.w('❌ ANNOUNCE: Exception occurred: $e');
      throw Exception('Error announcing winner: $e');
    }
  }

  // เช็คว่า auction หมดเวลาหรือยัง (ปรับปรุงให้ถูกต้อง)
  static bool _isAuctionEnded(String endDate, [String? endTime]) {
    try {
      String dateTimeString = endDate;
      if (endTime != null && endTime.isNotEmpty) {
        // ถ้า endDate ไม่มีเวลา ให้เพิ่ม endTime
        if (!endDate.contains(' ')) {
          dateTimeString = '$endDate $endTime';
        }
      }

      final endDateTime = DateTime.parse(dateTimeString);
      final now = ServerClock.now();

      return now.isAfter(endDateTime);
    } catch (e) {
      return false;
    }
  }

  // ฟังก์ชัน trigger ประกาศผู้ชนะโดยตรง (เรียบง่าย - ส่งแค่ user_id)
  static Future<Map<String, dynamic>> triggerAnnounceWinner(
      String auctionId, String userId) async {
    // ทาง cm-api ประกาศผู้ชนะอัตโนมัติบนเซิร์ฟเวอร์ (biddee:close-auctions) และไม่เขียนทับ customer_id ผู้ขาย
    // ห้ามยิง announce_winner เดิม เพราะของเดิมเขียนทับ tb_quotation.customer_id เป็นผู้ชนะ (B3)
    if (CmApi.enabled) return _autoAnnounced;
    try {
      final url = '$baseUrl?id=$auctionId&action=announce_winner';

      // ส่งแค่ user_id อย่างเดียว
      final Map<String, dynamic> requestBody = {
        'user_id': int.tryParse(userId) ?? 0,
      };

      AppLog.d('📤 TRIGGER: Sending request to announce winner for auction $auctionId');
      AppLog.d('📤 TRIGGER: User ID: $userId');
      AppLog.d('📤 TRIGGER: Request body: ${jsonEncode(requestBody)}');
      AppLog.d('📤 TRIGGER: URL: $url');

      final client = _getHttpClient();
      final response = await client.post(
        Uri.parse(url),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode(requestBody),
      );

      AppLog.d('📥 TRIGGER: Response status: ${response.statusCode}');
      AppLog.d('📥 TRIGGER: Response body: ${response.body}');

      if (response.statusCode == 200) {
        final data = jsonDecode(response.body);
        if (data['status'] == 'success') {
          AppLog.d('✅ TRIGGER: Winner announced successfully for auction $auctionId');
          return data;
        } else {
          AppLog.d('⚠️ TRIGGER: API returned non-success status: ${data['status']}');
          AppLog.w('⚠️ TRIGGER: Message: ${data['message'] ?? data['error'] ?? 'No message'}');
          return data;
        }
      } else {
        // พยายาม parse error message จาก response
        String errorMessage = 'HTTP Error: ${response.statusCode}';
        try {
          final errorData = jsonDecode(response.body);
          errorMessage = errorData['message'] ?? errorData['error'] ?? errorMessage;
          AppLog.w('❌ TRIGGER: Error message from API: $errorMessage');
        } catch (e) {
          AppLog.w('❌ TRIGGER: Could not parse error response: ${response.body}');
        }
        throw Exception(errorMessage);
      }
    } catch (e) {
      AppLog.w('❌ TRIGGER: Exception occurred: $e');
      throw Exception('Error announcing winner: $e');
    }
  }

  // ฟังก์ชันใหม่: ตรวจสอบว่าประกาศผู้ชนะแล้วหรือยัง
  static Future<bool> isWinnerAnnounced(
      String quotationMoreInformationId) async {
    try {
      final client = _getHttpClient();
      final response = await client.get(
        Uri.parse('$baseUrl?id=$quotationMoreInformationId&action=get_winner'),
      );

      if (response.statusCode == 200) {
        final data = jsonDecode(response.body);
        final isAnnounced = data['status'] == 'success' && data['data'] != null;

        return isAnnounced;
      } else {
        return false;
      }
    } catch (e) {
      return false;
    }
  }

  // ฟังก์ชันใหม่: บันทึกข้อมูลผู้ชนะ
  static Future<Map<String, dynamic>> saveWinnerInfo(
      Map<String, dynamic> winnerInfo) async {
    try {
      // แสดงเบอร์โทรศัพท์ที่ทำความสะอาดแล้ว
      final originalPhone = winnerInfo['phone'];
      final cleanPhone =
          originalPhone.toString().replaceAll(RegExp(r'[^0-9]'), '');
      if (originalPhone != cleanPhone) {
        winnerInfo['phone'] = cleanPhone;
      }

      // ตรวจสอบและเพิ่มข้อมูลที่อยู่ที่จำเป็น
      winnerInfo = _validateAndCompleteAddressInfo(winnerInfo);

      // ทาง cm-api: PUT /biddee/me ด้วย token (เซิร์ฟเวอร์รู้ว่าเป็นใครจาก token ไม่เชื่อ customer_id ที่ส่งมา)
      if (CmApi.enabled) {
        try {
          return await const CmAuthService().saveLegacyProfile(winnerInfo);
        } on AppError catch (error) {
          final details = error.details?.values.whereType<List>().expand((e) => e).join(' · ');
          return {'success': false, 'message': details?.isNotEmpty == true ? details : error.message};
        }
      }

      final url =
          '${Config.apiUrl}/HR-API-morket/login_phone_auction/save_user.php';


      final client = _getHttpClient();
      final response = await client.post(
        Uri.parse(url),
        headers: {
          'Content-Type': 'application/json',
        },
        body: jsonEncode(winnerInfo),
      );

      AppLog.d('🔍 WINNER_SERVICE: API Response Status: ${response.statusCode}');

      if (response.statusCode == 200) {
        final data = jsonDecode(response.body);
        if (data['success'] == true) {
          return data;
        } else {
          return data;
        }
      } else {
        throw Exception('HTTP Error: ${response.statusCode}');
      }
    } catch (e) {
      throw Exception('Error saving winner information: $e');
    }
  }

  // ฟังก์ชันใหม่: ตรวจสอบและเพิ่มข้อมูลที่อยู่ที่จำเป็น
  static Map<String, dynamic> _validateAndCompleteAddressInfo(
      Map<String, dynamic> winnerInfo) {
    // ตรวจสอบและเพิ่มข้อมูลที่จำเป็น
    winnerInfo['village'] = winnerInfo['village'] ?? '';
    winnerInfo['road'] = winnerInfo['road'] ?? '';
    winnerInfo['postal_code'] = winnerInfo['postal_code'] ?? '';
    winnerInfo['country'] = winnerInfo['country'] ?? 'Thailand';

    // ตรวจสอบและทำความสะอาดรหัสไปรษณีย์
    if (winnerInfo['postal_code'] != null && winnerInfo['postal_code'].toString().isNotEmpty) {
      final postalCode = winnerInfo['postal_code'].toString().trim();
      if (postalCode.length == 5 && int.tryParse(postalCode) != null) {
        winnerInfo['postal_code'] = postalCode;
      } else {
        AppLog.d('⚠️ WINNER_SERVICE: Invalid postal code format: $postalCode');
      }
    }

    return winnerInfo;
  }

  // ฟังก์ชันใหม่: สร้างที่อยู่เต็มรูปแบบ
  static String buildFullAddress(Map<String, dynamic> customerData) {
    final List<String> addressParts = [];

    // เพิ่มส่วนต่างๆ ของที่อยู่
    if (customerData['addr'] != null && customerData['addr'].toString().isNotEmpty) {
      addressParts.add(customerData['addr'].toString());
    }

    if (customerData['village'] != null && customerData['village'].toString().isNotEmpty) {
      addressParts.add('หมู่ ${customerData['village']}');
    }

    if (customerData['road'] != null && customerData['road'].toString().isNotEmpty) {
      addressParts.add('ถนน${customerData['road']}');
    }

    if (customerData['sub'] != null && customerData['sub'].toString().isNotEmpty) {
      addressParts.add('ซอย ${customerData['sub']}');
    }

    if (customerData['postal_code'] != null && customerData['postal_code'].toString().isNotEmpty) {
      addressParts.add('${customerData['postal_code']}');
    }

    if (customerData['country'] != null && customerData['country'].toString().isNotEmpty) {
      addressParts.add(customerData['country'].toString());
    }

    return addressParts.join(' ');
  }

  // ฟังก์ชันใหม่: สร้างข้อมูลผู้ชนะจาก form
  static Map<String, dynamic> createWinnerInfo({
    required String customerId,
    required String fullname,
    required String email,
    required String phone,
    required String addr,
    required String provinceId,
    required String districtId,
    required String subDistrictId,
    required String sub,
    String type = 'individual',
    String companyId = '1',
    String taxNumber = '',
    String name = '',
    String code = '',
    String village = '',
    String road = '',
    String postalCode = '',
    String country = 'Thailand',
  }) {
    // ทำความสะอาดเบอร์โทรศัพท์ - ลบเครื่องหมายที่ไม่ใช่ตัวเลข
    final cleanPhone = phone.replaceAll(RegExp(r'[^0-9]'), '');

    return {
      'customer_id': customerId,
      'fullname': fullname,
      'email': email,
      'phone': cleanPhone,
      'addr': addr,
      'province_id': provinceId,
      'district_id': districtId,
      'sub_district_id': subDistrictId,
      'sub': sub,
      'type': type,
      'company_id': companyId,
      'tax_number': taxNumber,
      'name': name.isNotEmpty ? name : fullname.split(' ').first,
      'code': code.isNotEmpty ? code : 'CUST$customerId',
      'village': village,
      'road': road,
      'postal_code': postalCode,
      'country': country,
    };
  }

  // ฟังก์ชันใหม่: ดึงข้อมูล auction ที่หมดเวลาแล้วแต่ยังไม่ประกาศผู้ชนะ (เฉพาะที่มี bid)
  static Future<List<Map<String, dynamic>>> getEndedAuctionsWithoutWinner() async {
    // ทาง cm-api: เซิร์ฟเวอร์กรองให้ (อนุมัติแล้ว หมดเวลา มีผู้เสนอ ยังไม่มีผู้ชนะ) แทนยิง get_winner/get_bids ทีละประมูล
    // error ส่งต่อให้หน้าจอบอกผู้ใช้ (ทางเดิมคืนรายการว่างเงียบๆ)
    if (CmApi.enabled) return WinnerCm.adminList('pending');
    try {
      AppLog.d('🔍 ADMIN: Fetching ended auctions without winner (with bids only)...');
      
      final client = _getHttpClient();
      final response = await client.get(
        Uri.parse('$baseUrl?action=get_all_auctions'),
      );

      if (response.statusCode == 200) {
        final data = jsonDecode(response.body);
        List<dynamic> auctions = [];
        
        // จัดการ response format ที่แตกต่างกัน
        if (data is List) {
          auctions = data;
        } else if (data is Map<String, dynamic> && data['data'] != null) {
          if (data['data'] is List) {
            auctions = data['data'];
          }
        }

        if (auctions.isEmpty) {
          return [];
        }

        List<Map<String, dynamic>> endedAuctions = [];

        // กรองเฉพาะ auction ที่หมดเวลาแล้ว
        for (final auction in auctions) {
          try {
            final auctionId = auction['quotation_more_information_id']?.toString() ?? 
                             auction['quotation_sequence']?.toString() ?? 
                             auction['id']?.toString() ?? '';
            
            if (auctionId.isEmpty) {
              continue;
            }

            final endDateStr = auction['auction_end_date']?.toString() ?? 
                              auction['auction_end_time']?.toString() ?? '';
            
            if (endDateStr.isEmpty) {
              continue;
            }

            // เช็คว่า auction หมดเวลาหรือยัง
            if (!_isAuctionEnded(endDateStr)) {
              continue;
            }

            // เช็คว่ามีผู้ชนะแล้วหรือยัง
            final isAlreadyAnnounced = await isWinnerAnnounced(auctionId);
            
            if (isAlreadyAnnounced) {
              continue;
            }

            // เช็คว่า auction มี bid หรือไม่ (ใช้ข้อมูลจาก auction object ก่อน)
            // เช็คจาก field ที่มีใน auction object
            final totalBids = auction['total_bids'] ?? auction['number_bids'] ?? 0;
            final numberBidders = auction['number_bidders'] ?? auction['total_bidders'] ?? 0;
            final hasBidFromData = (totalBids is num && totalBids > 0) || 
                                  (numberBidders is num && numberBidders > 0);

            // ถ้าไม่มี bid จากข้อมูล ให้เช็คจาก API
            bool hasBid = hasBidFromData;
            if (!hasBidFromData) {
              hasBid = await hasBids(auctionId);
            }

            // ถ้าไม่มี bid ให้ skip
            if (!hasBid) {
          
              continue;
            }

            // แปลงข้อมูลเป็นรูปแบบที่ใช้ในแอป
            final auctionData = {
              'id': auctionId,
              'quotation_more_information_id': auctionId,
              'quotation_sequence': auction['quotation_sequence'] ?? auctionId,
              'quotation_id': auction['quotation_id']?.toString() ?? '',
              'short_text': auction['short_text'] ?? '',
              'quotation_description': auction['quotation_description'] ?? '',
              'auction_end_date': endDateStr,
              'auction_end_time': endDateStr,
              'quotation_image': auction['quotation_image'],
              'quantity': auction['quantity'] ?? '1',
              'item_number': auction['item_number'] ?? '',
              'total_bids': totalBids,
              'number_bidders': numberBidders,
            };
            
            endedAuctions.add(auctionData);
          } catch (e) {
            AppLog.w('❌ ADMIN: Error processing auction: $e');
            continue;
          }
        }

        AppLog.d('✅ ADMIN: Found ${endedAuctions.length} ended auctions without winner (with bids)');
        return endedAuctions;
      } else {
        AppLog.w('❌ ADMIN: Failed to fetch auctions: ${response.statusCode}');
        return [];
      }
    } catch (e) {
      AppLog.w('❌ ADMIN: Error in getEndedAuctionsWithoutWinner: $e');
      return [];
    }
  }

  // ฟังก์ชันใหม่: เช็คว่า auction มี bid หรือไม่
  static Future<bool> hasBids(String auctionId) async {
    try {
      final client = _getHttpClient();
      final response = await client.get(
        Uri.parse('$baseUrl?id=$auctionId&action=get_bids'),
      );

      if (response.statusCode == 200) {
        final data = jsonDecode(response.body);
        if (data is Map<String, dynamic>) {
          final bids = data['data'] ?? data['bids'] ?? [];
          return bids is List && bids.isNotEmpty;
        } else if (data is List) {
          return data.isNotEmpty;
        }
      }
      return false;
    } catch (e) {
      AppLog.d('⚠️ ADMIN: Could not check bids for auction $auctionId: $e');
      // สำหรับ admin page ถ้าเช็คไม่ได้ให้ return false (ไม่แสดง)
      return false;
    }
  }
}
