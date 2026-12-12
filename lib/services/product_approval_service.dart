import 'dart:convert';
import 'package:e_auction/core/app_log.dart';
import 'package:http/http.dart' as http;
import 'package:e_auction/core/api_client.dart';
import 'package:e_auction/core/app_error.dart';
import 'package:e_auction/core/cm_api.dart';
import 'package:e_auction/services/product_cm.dart';
import 'package:e_auction/views/config/config_prod.dart';

class ProductApprovalService {
  static String get baseUrl => Config.erpWriteBaseUrl;
  ProductApprovalService();

  // ใช้ baseUrl จาก Config
  ProductApprovalService.defaultInstance();

  /// ตัวเชื่อมต่อกลางของแอป (ตรวจใบรับรอง มีเวลารอ)
  http.Client get _client => ApiClient.instance.raw;

  // แปลง HTTPS เป็น HTTP สำหรับ Android
  String _getBaseUrl() {
    return baseUrl;
  }

  static const Map<String, String> _headers = {
    'Content-Type': 'application/json',
    'Accept': 'application/json',
  };

  // ดึงรายการสินค้าที่รออนุมัติ
  Future<ProductApprovalResponse> getPendingProducts({
    String? status,
    String? type,
    String? date,
  }) async {
    if (CmApi.enabled) return _cmList(status: status, type: type, date: date);
    try {
      final Map<String, String> queryParams = {};
      if (status != null && status.isNotEmpty) queryParams['status'] = status;
      if (type != null && type.isNotEmpty) queryParams['type'] = type;
      if (date != null && date.isNotEmpty) queryParams['date'] = date;

      final uri = Uri.parse(
              '${_getBaseUrl()}/modules/sales/controllers/flutter_quotation_approval_controller.php')
          .replace(queryParameters: queryParams);

      // print('ProductApprovalService.getPendingProducts URL: $uri');

      final response = await _client.get(uri, headers: _headers);

      // print(
      //     'ProductApprovalService.getPendingProducts Response: ${response.statusCode}');
      // print('ProductApprovalService.getPendingProducts Body: ${response.body}');

      if (response.statusCode == 200) {
        final data = jsonDecode(response.body);
        // print('ProductApprovalService.getPendingProducts Raw Data: $data');
        return ProductApprovalResponse.fromJson(data);
      } else {
        // print(
        //     'ProductApprovalService.getPendingProducts Error Status: ${response.statusCode}');
        // print(
        //     'ProductApprovalService.getPendingProducts Error Body: ${response.body}');
        return ProductApprovalResponse(
          status: 'error',
          message: 'เกิดข้อผิดพลาดในการดึงข้อมูล',
          data: [],
        );
      }
    } catch (e) {
      return ProductApprovalResponse(
        status: 'error',
        message: 'เกิดข้อผิดพลาดในการเชื่อมต่อ: $e',
        data: [],
      );
    }
  }

  // ดึงรายละเอียดสินค้า
  Future<ProductApprovalResponse> getProductDetail(int quotationId) async {
    if (CmApi.enabled) return _cmDetail(quotationId);
    try {
      final uri = Uri.parse(
              '${_getBaseUrl()}/modules/sales/controllers/flutter_quotation_approval_controller.php')
          .replace(queryParameters: {'id': quotationId.toString()});

      final response = await _client.get(uri, headers: _headers);

      if (response.statusCode == 200) {
        final data = jsonDecode(response.body);
        final parsed = ProductApprovalResponse.fromJson(data);
        if (parsed.status != 'success') return parsed;

        // ถ้าเซิร์ฟเวอร์เพิกเฉย ?id= แล้วคืนรายการทั้งหมด ผู้เรียกที่หยิบ
        // ตัวแรกจะได้ใบของคนอื่นไปใช้เงียบๆ จึงต้องยืนยันว่าได้ใบที่ขอจริง
        final matched = parsed.data
            .where((item) => item.quotationId == quotationId)
            .toList();

        if (matched.isEmpty) {
          return ProductApprovalResponse(
            status: 'error',
            message: 'ไม่พบข้อมูลสินค้ารหัส $quotationId',
            data: [],
          );
        }

        return ProductApprovalResponse(
          status: parsed.status,
          message: parsed.message,
          data: matched,
        );
      } else {
        return ProductApprovalResponse(
          status: 'error',
          message: 'เกิดข้อผิดพลาดในการดึงข้อมูล',
          data: [],
        );
      }
    } catch (e) {
      return ProductApprovalResponse(
        status: 'error',
        message: 'เกิดข้อผิดพลาดในการเชื่อมต่อ: $e',
        data: [],
      );
    }
  }

  // อนุมัติสินค้า
  Future<ProductApprovalResponse> approveProduct({
    required int quotationId,
    required String status, // 'approved' หรือ 'rejected'
    String? comment,
  }) async {
    if (CmApi.enabled) return _cmReview(quotationId, status, comment);
    try {
      final requestData = {
        'quotation_id': quotationId,
        'status': status,
        'comment': comment ??
            (status == 'approved' ? 'อนุมัติโดย admin' : 'ปฏิเสธโดย admin'),
      };

      final uri = Uri.parse(
          '${_getBaseUrl()}/modules/sales/controllers/flutter_quotation_approval_controller.php');

      AppLog.d('ProductApprovalService.approveProduct URL: $uri');
      AppLog.d('ProductApprovalService.approveProduct Body: ${jsonEncode(requestData)}');

      final response = await _client.post(
        uri,
        headers: _headers,
        body: jsonEncode(requestData),
      );

      AppLog.d('ProductApprovalService.approveProduct Response: ${response.statusCode}');
      AppLog.d('ProductApprovalService.approveProduct Body: ${response.body}');

      if (response.statusCode == 200) {
        final data = jsonDecode(response.body);
        return ProductApprovalResponse.fromJson(data);
      } else {
        return ProductApprovalResponse(
          status: 'error',
          message: 'เกิดข้อผิดพลาดในการอนุมัติ',
          data: [],
        );
      }
    } catch (e) {
      return ProductApprovalResponse(
        status: 'error',
        message: 'เกิดข้อผิดพลาดในการเชื่อมต่อ: $e',
        data: [],
      );
    }
  }

  // ส่งสินค้าเข้า ERP (รายการรออนุมัติใน ERP)
  Future<SimpleApiResponse> submitItemsToErp({
    required List<Map<String, dynamic>> items,
  }) async {
    if (CmApi.enabled) return _cmSubmitToErp(items);
    try {
      final cleanedItems = items
          .map(_removeEmptyValues)
          .where((item) => item.isNotEmpty)
          .toList();

      if (cleanedItems.isEmpty) {
        return SimpleApiResponse(
          success: false,
          message: 'ไม่มีข้อมูลสินค้าที่ส่งเข้า ERP',
        );
      }

      final candidates = _getErpSubmitUris();
      final body = jsonEncode({'items': cleanedItems});

      String lastError = '';
      for (final uri in candidates) {
        final response = await _client.post(
          uri,
          headers: _headers,
          body: body,
        );

        if (response.statusCode == 200) {
          final data = jsonDecode(response.body);
          final status = data['status']?.toString().toLowerCase();
          final message = data['message']?.toString() ?? '';
          final errorCount = int.tryParse(data['error_count']?.toString() ?? '0') ?? 0;
          final normalizedMessage = message.toLowerCase();
          final hasSuccessMessage = normalizedMessage.contains('completed') ||
              normalizedMessage.contains('sync completed') ||
              normalizedMessage.contains('success');
          final success = errorCount == 0 &&
              (status == 'success' || status == 'ok' || hasSuccessMessage);
          return SimpleApiResponse(
            success: success,
            message: message.isNotEmpty
                ? message
                : data['message']?.toString() ??
                (success
                    ? 'ส่งข้อมูลเข้า ERP สำเร็จ'
                    : 'ส่งข้อมูลเข้า ERP ไม่สำเร็จ (URL: $uri)'),
          );
        }

        final shortBody = response.body.length > 240
            ? '${response.body.substring(0, 240)}...'
            : response.body;
        lastError =
            'HTTP ${response.statusCode} | URL: $uri | BODY: $shortBody';
      }

      return SimpleApiResponse(
        success: false,
        message: 'ส่งข้อมูลเข้า ERP ไม่สำเร็จ: $lastError',
      );
    } catch (e) {
      return SimpleApiResponse(
        success: false,
        message: 'เกิดข้อผิดพลาดในการส่งเข้า ERP: $e',
      );
    }
  }

  // ---------- ทาง cm-api (สิทธิ์แอดมินตรวจที่เซิร์ฟเวอร์ด้วย token · B2) ----------

  /// สินค้าที่โหลดล่าสุด ใช้เปิดรายละเอียดโดยไม่ต้องโหลดใหม่ (cm-api ไม่มี endpoint รายการเดียวของแอดมิน)
  static final Map<int, ProductQuotation> _cmCache = {};

  static const _cmStatus = {'0': 'pending', '1': 'approved', '2': 'rejected', '3': 'sold_out'};

  Future<ProductApprovalResponse> _cmList({String? status, String? type, String? date}) async {
    try {
      var rows = await ProductCm.adminList(status: _cmStatus[status ?? '']);
      for (final p in rows) {
        _cmCache[p.quotationId] = p;
      }
      // กรองประเภท/วันที่ในเครื่อง (cm-api กรองแค่สถานะ)
      if (type != null && type.isNotEmpty) {
        rows = rows.where((p) => p.typeCode == type || p.typeDescription == type).toList();
      }
      if (date != null && date.isNotEmpty) {
        rows = rows.where((p) {
          final start = p.startsAt?.toLocal();
          return start != null && start.toIso8601String().startsWith(date);
        }).toList();
      }
      return ProductApprovalResponse(status: 'success', message: '', data: rows);
    } catch (e) {
      return ProductApprovalResponse(status: 'error', message: AppError.from(e).message, data: []);
    }
  }

  Future<ProductApprovalResponse> _cmDetail(int quotationId) async {
    var product = _cmCache[quotationId];
    if (product == null) {
      final list = await _cmList();
      if (list.status != 'success') return list;
      product = _cmCache[quotationId];
    }
    return product == null
        ? ProductApprovalResponse(status: 'error', message: 'ไม่พบข้อมูลสินค้ารหัส $quotationId', data: [])
        : ProductApprovalResponse(status: 'success', message: '', data: [product]);
  }

  /// อนุมัติ/ปฏิเสธ · ข้อความสำเร็จรูปของแอปตอนอนุมัติไม่ส่ง (ไม่ให้ไปโผล่เป็นหมายเหตุในแชทของผู้ขาย)
  /// ปฏิเสธต้องมีเหตุผล (เซิร์ฟเวอร์บังคับ) จึงส่งข้อความที่แอปใส่ให้ไปด้วย
  /// เซิร์ฟเวอร์แจ้งผู้ขายเองทั้ง push และแชท (T12)
  Future<ProductApprovalResponse> _cmReview(int quotationId, String status, String? comment) async {
    final text = comment?.trim() ?? '';
    final send = (status == 'approved' && ProductQuotation._boilerplateComments.contains(text)) ? null : text;
    try {
      final r = await ProductCm.review(quotationId, decision: status, comment: send);
      _cmCache[quotationId] = r.product;
      return ProductApprovalResponse(status: 'success', message: 'บันทึกผลแล้ว', data: [r.product]);
    } catch (e) {
      return ProductApprovalResponse(status: 'error', message: AppError.from(e).message, data: []);
    }
  }

  /// ส่งเข้า ERP ผ่าน cm-api (POST /admin/products/{id}/erp) แทนการเดา URL ของ ERP
  /// รหัสสินค้าอ่านจาก material_code `MAT-00563` ที่หน้าอนุมัติสร้างจาก quotation_id
  Future<SimpleApiResponse> _cmSubmitToErp(List<Map<String, dynamic>> items) async {
    final codes = <String>[];
    for (final item in items) {
      final match = RegExp(r'^MAT-0*(\d+)$').firstMatch(item['material_code']?.toString() ?? '');
      final productId = int.tryParse(match?.group(1) ?? '');
      final vendorId = item['vendor_id']?.toString().trim() ?? '';
      final vendorName = item['vendor_name']?.toString().trim() ?? '';
      if (productId == null || vendorId.isEmpty || vendorName.isEmpty) {
        return SimpleApiResponse(success: false, message: 'ข้อมูลส่ง ERP ไม่ครบ (รหัสสินค้า vendor_id vendor_name)');
      }
      try {
        final r = await ProductCm.submitToErp(productId,
            vendorId: vendorId, vendorName: vendorName, vendorSequence: item['vendor_sequence']?.toString());
        codes.add(r['material_code']?.toString() ?? 'MAT-${productId.toString().padLeft(5, '0')}');
      } catch (e) {
        return SimpleApiResponse(success: false, message: AppError.from(e).message);
      }
    }
    return SimpleApiResponse(
        success: true, message: 'ส่งเข้ารายการรออนุมัติของ ERP แล้ว (${codes.join(', ')}) รอเจ้าหน้าที่ ERP อนุมัติ');
  }

  Map<String, dynamic> _removeEmptyValues(Map<String, dynamic> input) {
    final result = <String, dynamic>{};
    input.forEach((key, value) {
      if (value == null) return;
      if (value is String && value.trim().isEmpty) return;
      if (value is List && value.isEmpty) return;
      result[key] = value;
    });
    return result;
  }

  List<Uri> _getErpSubmitUris() {
    final base = _getBaseUrl(); // server base

    final alternateHost =
        Config.apiUrlAuction.contains('www.')
            ? Config.apiUrlAuction.replaceFirst('www.', '')
            : Config.apiUrlAuction.replaceFirst('://', '://www.');
    final altBase = alternateHost;

    // ลองหลาย path เพราะ server บางชุดตั้ง route ไม่เหมือนกัน
    const candidatePaths = [
      '/modules/procurements/controllers/material_master_controller.php',
      '/modules/procurement/controllers/material_master_controller.php',
      '/modules/procurements/material_master_controller.php',
      '/modules/procurement/material_master_controller.php',
    ];

    // ใช้สำหรับ dev บนเครื่อง local เท่านั้น
    // final localBase = 'http://localhost/${Config.erpCloudmate}';

    final uris = <Uri>[];
    for (final path in candidatePaths) {
      // uris.add(Uri.parse('$localBase$path'));
      uris.add(Uri.parse('$base$path'));
      uris.add(Uri.parse('$altBase/${Config.erpPrd}$path'));
    }
    return uris.toSet().toList();
  }
}

class ProductApprovalResponse {
  final String status;
  final String message;
  final List<ProductQuotation> data;

  ProductApprovalResponse({
    required this.status,
    required this.message,
    required this.data,
  });

  factory ProductApprovalResponse.fromJson(Map<String, dynamic> json) {
    AppLog.d('ProductApprovalResponse.fromJson Input: $json');

    List<ProductQuotation> quotations = [];

    if (json['data'] != null) {
      AppLog.d('ProductApprovalResponse.fromJson Data type: ${json['data'].runtimeType}');
      AppLog.d('ProductApprovalResponse.fromJson Data content: ${json['data']}');

      if (json['data'] is List) {
        quotations = (json['data'] as List).map((item) {
          AppLog.d('ProductApprovalResponse.fromJson Processing item: $item');
          return ProductQuotation.fromJson(item);
        }).toList();
      } else if (json['data'] is Map) {
        quotations = [ProductQuotation.fromJson(json['data'])];
      }
    }

    AppLog.d('ProductApprovalResponse.fromJson Final quotations count: ${quotations.length}');

    return ProductApprovalResponse(
      status: json['status'] ?? 'error',
      message: json['message'] ?? 'ไม่ระบุข้อความ',
      data: quotations,
    );
  }
}

class ProductQuotation {
  final int quotationId;
  // มีเฉพาะตอนดึงรายละเอียด (?id=) รายการรวมยังไม่ส่ง customer_id มา
  final int? customerId;
  final String? sequence;
  final String? description;
  final String? additionalNotes;
  final String? itemNote; // Add itemNote field
  final String? typeDescription;
  final String? phone;
  final double? starPrice;
  final double? minimumIncrease;
  final String? auctionStartDate;
  final String? auctionEndDate;
  final int? status;
  final String? createdAt;
  final String? quotationImage;
  /// ความเห็นที่ admin กรอกตอนอนุมัติ/ปฏิเสธ เป็น null ถ้ายังไม่เคยพิจารณา
  final String? approvalComment;
  final List<QuotationMessage>? messages;

  // ช่องที่มีเฉพาะข้อมูลจาก cm-api (ProductCm.fromCm) · ทางเดิมเป็นค่าเริ่มต้น
  /// มาจาก cm-api (แก้/ยกเลิกได้ตามกติกาของเซิร์ฟเวอร์)
  final bool fromCmApi;

  /// รหัสประเภท AS01 / AS02 / AS03
  final String? typeCode;

  /// สถานะประมูล live / upcoming / ended / sold_out / pending / rejected
  final String? state;

  /// จำนวนครั้งที่เสนอราคา/จองแล้ว
  final int bidCount;

  /// AS03: จำนวนทั้งหมด
  final int? quantityTotal;

  /// รายละเอียดสินค้า (ชื่ออยู่ใน [description] ตามช่องเดิม)
  final String? detail;

  /// รูปเป็น URL เต็มจาก cm-api (ทางเดิม null แล้วต่อ URL จาก [quotationImage])
  final List<String>? imageList;

  ProductQuotation({
    required this.quotationId,
    this.customerId,
    this.sequence,
    this.description,
    this.additionalNotes,
    this.itemNote,
    this.typeDescription,
    this.phone,
    this.starPrice,
    this.minimumIncrease,
    this.auctionStartDate,
    this.auctionEndDate,
    this.status,
    this.createdAt,
    this.quotationImage,
    this.approvalComment,
    this.messages,
    this.fromCmApi = false,
    this.typeCode,
    this.state,
    this.bidCount = 0,
    this.quantityTotal,
    this.detail,
    this.imageList,
  });

  factory ProductQuotation.fromJson(Map<String, dynamic> json) {

    List<QuotationMessage>? messages;
    if (json['messages'] != null) {
      messages = (json['messages'] as List)
          .map((msg) => QuotationMessage.fromJson(msg))
          .toList();
    }

    // Safe type conversion
    int quotationId = 0;
    if (json['quotation_id'] != null) {
      if (json['quotation_id'] is int) {
        quotationId = json['quotation_id'];
      } else if (json['quotation_id'] is String) {
        quotationId = int.tryParse(json['quotation_id']) ?? 0;
      }
    }

    double? starPrice;
    if (json['star_price'] != null) {
      if (json['star_price'] is double) {
        starPrice = json['star_price'];
      } else if (json['star_price'] is int) {
        starPrice = json['star_price'].toDouble();
      } else if (json['star_price'] is String) {
        starPrice = double.tryParse(json['star_price']);
      }
    }

    double? minimumIncrease;
    if (json['minimum_increase'] != null) {
      if (json['minimum_increase'] is double) {
        minimumIncrease = json['minimum_increase'];
      } else if (json['minimum_increase'] is int) {
        minimumIncrease = json['minimum_increase'].toDouble();
      } else if (json['minimum_increase'] is String) {
        minimumIncrease = double.tryParse(json['minimum_increase']);
      }
    }

    int? status;
    if (json['status'] != null) {
      if (json['status'] is int) {
        status = json['status'];
      } else if (json['status'] is String) {
        status = int.tryParse(json['status']);
      }
    }

    // API รุ่นก่อนยังไม่ส่งฟิลด์นี้ และใบที่ยังไม่เคยพิจารณาจะเป็น null
    // ตัดค่าว่างให้เป็น null ด้วย เพื่อให้ฝั่ง UI เช็คแค่ null อย่างเดียว
    final rawComment = json['approval_comment']?.toString().trim();
    final approvalComment =
        (rawComment == null || rawComment.isEmpty) ? null : rawComment;

    int? customerId;
    if (json['customer_id'] != null) {
      if (json['customer_id'] is int) {
        customerId = json['customer_id'];
      } else {
        customerId = int.tryParse(json['customer_id'].toString());
      }
    }

    return ProductQuotation(
      quotationId: quotationId,
      customerId: customerId,
      sequence: json['sequence']?.toString(),
      description: json['description']?.toString(),
      additionalNotes: json['additional_notes']?.toString(),
      itemNote: json['item_note']?.toString(),
      typeDescription: json['type_description']?.toString(),
      phone: json['phone']?.toString(),
      starPrice: starPrice,
      minimumIncrease: minimumIncrease,
      auctionStartDate: json['auction_start_date']?.toString(),
      auctionEndDate: json['auction_end_date']?.toString(),
      status: status,
      createdAt: json['created_at']?.toString(),
      quotationImage: json['quotation_image']?.toString(),
      approvalComment: approvalComment,
      messages: messages,
    );
  }

  // Helper methods
  String get statusText {
    switch (status) {
      case 0:
      case null:
        return 'รออนุมัติ';
      case 1:
        return 'อนุมัติแล้ว';
      case 2:
        return 'ปฏิเสธ';
      case 3:
        return 'ปิดการขายแล้ว';
      default:
        return 'รออนุมัติ';
    }
  }

  String get statusColor {
    switch (status) {
      case 0:
      case null:
        return 'orange';
      case 1:
        return 'green';
      case 2:
        return 'red';
      case 3:
        return 'grey';
      default:
        return 'orange';
    }
  }

  bool get canApprove => status == 0 || status == null;

  /// เวลาเริ่มประมูล (null ถ้าอ่านไม่ได้)
  DateTime? get startsAt => DateTime.tryParse(auctionStartDate?.trim() ?? '');

  /// แก้ได้ไหม (ทาง cm-api · ตรงกับกติกาเซิร์ฟเวอร์ ซึ่งตรวจซ้ำเสมอ):
  /// ยังไม่มีผู้เสนอราคา/จอง · ไม่ใช่ปิดการขาย · อนุมัติแล้วต้องยังไม่ถึงเวลาเริ่ม
  bool canEditAt(DateTime now) {
    if (!fromCmApi || bidCount > 0 || status == 3) return false;
    if (status == 1) {
      final start = startsAt;
      return start != null && now.isBefore(start);
    }
    return true;
  }

  /// ยกเลิกได้ไหม (ทาง cm-api): ยังไม่มีผู้เสนอราคา/จอง และไม่ใช่ปิดการขาย (เริ่มแล้วก็ยกเลิกได้)
  bool get canCancel => fromCmApi && bidCount == 0 && status != 3;

  /// เหตุผลที่แก้/ยกเลิกไม่ได้ เป็นข้อความไทย (null = ทำได้หรือไม่ใช่ทาง cm-api)
  String? lockReasonAt(DateTime now) {
    if (!fromCmApi) return null;
    if (status == 3) return 'สินค้านี้ปิดการขายแล้ว แก้ไขหรือยกเลิกไม่ได้';
    if (bidCount > 0) return 'มีผู้เสนอราคาหรือจองแล้ว แก้ไขหรือยกเลิกไม่ได้ กรุณาติดต่อเจ้าหน้าที่';
    if (!canEditAt(now)) return 'ประมูลเริ่มแล้ว แก้ไขไม่ได้ ยกเลิกได้ถ้ายังไม่มีผู้เสนอราคา';
    return null;
  }

  /// ข้อความที่แอปส่งไปเองเมื่อ admin กดอนุมัติ/ปฏิเสธโดยไม่กรอกเหตุผล
  ///
  /// ในฐานข้อมูลจริงส่วนใหญ่เป็นแบบนี้ (อนุมัติ 136 จาก 137, ปฏิเสธ 6 จาก 9)
  /// จึงต้องแยกออกจากเหตุผลจริง ไม่งั้นจะพาผู้ใช้ไปอ่านข้อความที่ไม่มีเนื้อหา
  static const Set<String> _boilerplateComments = {
    'อนุมัติโดย admin',
    'ปฏิเสธโดย admin',
  };

  /// ความเห็นที่มีเนื้อหาจริง คืน null ถ้าเป็นข้อความสำเร็จรูป
  String? get meaningfulApprovalComment {
    final comment = approvalComment;
    if (comment == null) return null;
    return _boilerplateComments.contains(comment) ? null : comment;
  }

  String get formattedPhone {
    if (phone == null || phone!.trim().isEmpty) return '-';

    String phoneNumber = phone!.trim();
    if (phoneNumber.length == 9 && !phoneNumber.startsWith('0')) {
      phoneNumber = '0$phoneNumber';
    }
    return phoneNumber;
  }

  String get formattedPrice {
    if (starPrice == null) return '-';
    return '฿${starPrice!.toStringAsFixed(0).replaceAllMapped(
          RegExp(r'(\d{1,3})(?=(\d{3})+(?!\d))'),
          (Match m) => '${m[1]},',
        )}';
  }

  String get formattedMinIncrement {
    if (minimumIncrease == null) return '-';
    return '฿${minimumIncrease!.toStringAsFixed(0).replaceAllMapped(
          RegExp(r'(\d{1,3})(?=(\d{3})+(?!\d))'),
          (Match m) => '${m[1]},',
        )}';
  }

  List<String> get imageUrls {
    final list = imageList;
    if (list != null) return list;
    if (quotationImage == null || quotationImage!.isEmpty) {
      return [];
    }

    try {
      String imageData = quotationImage!;

      // ลบ quotes และ escape characters ที่ไม่จำเป็น
      imageData = imageData.trim();

      // ลอง parse JSON เพื่อจัดการกับ double encoding
      try {
        imageData = jsonDecode(imageData);
      } catch (e) {
        // ถ้า parse ไม่ได้ก็ใช้ค่าเดิม
      }

      // ตรวจสอบว่า imageData เป็น List หรือไม่
      if (imageData is List) {
        final urls = (imageData as List).map((img) {
          // ใช้ baseUrl จาก Config
          String baseUrl =
              '${Config.apiUrlAuction}/${Config.erpPrd}/modules/sales/uploads/quotation/$img';
          return baseUrl;
        }).toList();

        return urls;
      } else {
        // ถ้าไม่ใช่ List ให้ลอง parse อีกครั้ง
        try {
          final parsed = jsonDecode(imageData);
          if (parsed is List) {
            final urls = parsed.map((img) {
              String baseUrl =
                  '${Config.apiUrlAuction}/${Config.erpPrd}/modules/sales/uploads/quotation/$img';
              return baseUrl;
            }).toList();

            return urls;
          }
        } catch (e) {
          // Ignore parse errors
        }
      }
    } catch (e) {
      AppLog.w('Error parsing image data: $e');
    }

    AppLog.d('ProductQuotation.imageUrls - Returning empty list');
    return [];
  }
}

class QuotationMessage {
  final String? quotationMessage;

  QuotationMessage({this.quotationMessage});

  factory QuotationMessage.fromJson(Map<String, dynamic> json) {
    return QuotationMessage(
      quotationMessage: json['quotation_message'],
    );
  }
}

class SimpleApiResponse {
  final bool success;
  final String message;

  SimpleApiResponse({
    required this.success,
    required this.message,
  });
}
