import 'package:e_auction/core/api_client.dart';
import 'package:e_auction/core/app_log.dart';
import 'package:e_auction/core/server_clock.dart';
import 'package:e_auction/core/app_error.dart';
import 'package:e_auction/core/cm_api.dart';
import 'package:e_auction/services/product_cm.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:http/http.dart' as http;
import 'dart:convert';
import 'dart:io';
import 'dart:async';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:e_auction/views/config/config_prod.dart';

class AddAuctionService {
  // Base URL for API - using config
  static String get baseUrl {
    return '${Config.erpWriteBaseUrl}/modules/sales/controllers';
  }

  // ใช้ตัวเชื่อมต่อกลาง (ตรวจใบรับรอง มีเวลารอ) close() ของตัวนี้ไม่ปิดตัวที่ใช้ร่วมกัน
  static http.Client _createHttpClient() => ApiClient.instance.raw;

  // Load Quotation Types
  static Future<List<Map<String, dynamic>>> loadQuotationTypes() async {
    // ทาง cm-api: ประเภทคงที่ 3 แบบ (เซิร์ฟเวอร์รับ type เป็นรหัส) ไม่เรียก quotation_type_controller ของ ERP เดิม
    if (CmApi.enabled) return cmQuotationTypes;
    http.Client? client;
    try {
      final url = '$baseUrl/quotation_type_controller.php';

      client = _createHttpClient();
      
      final response = await client.get(
        Uri.parse(url),
        headers: {
          'Content-Type': 'application/json',
          'Accept': 'application/json',
        },
      ).timeout(
        const Duration(seconds: 30),
        onTimeout: () {
          throw TimeoutException('Request timeout after 30 seconds');
        },
      );

      if (response.statusCode == 200) {
        final List<dynamic> data = jsonDecode(response.body);

        // Filter only auction types (starting with 'A')
        final auctionTypes = data.where((item) {
          final code = item['quotation_type_code']?.toString() ?? '';
          return code.startsWith('A');
        }).map((item) {
          final code = item['quotation_type_code']?.toString() ?? '';
          String customName = item['description']?.toString() ?? '';
          
          // Override names for specific types
          switch (code) {
            case 'AS01':
              customName = 'ประมูลแบบทั่วไป(ได้ราคาสูงสุดเป็นผู้ชนะ)';
              break;
            case 'AS02':
              customName = 'ประมูลแบบราคาลดลง(ได้ราคาต่ำสุดเป็นผู้ชนะ)';
              break;
            case 'AS03':
              customName = 'ประมูลแบบลดตามจำนวนของสินค้า';
              break;
          }
          
          return {
            'id': item['quotation_type_id']?.toString() ?? '',
            'name': customName,
            'description': customName,
            'code': code,
          };
        }).toList();

        return auctionTypes.cast<Map<String, dynamic>>();
      } else {
        throw Exception(
            'Failed to load quotation types: ${response.statusCode} - ${response.body}');
      }
    } catch (e) {
      if (e is SocketException) {
        throw Exception(
            'ไม่สามารถเชื่อมต่อกับเซิร์ฟเวอร์ได้ กรุณาตรวจสอบการเชื่อมต่ออินเทอร์เน็ต');
      } else if (e is TimeoutException) {
        throw Exception('การเชื่อมต่อใช้เวลานานเกินไป กรุณาลองใหม่อีกครั้ง');
      } else {
        throw Exception('Error loading quotation types: $e');
      }
    } finally {
      // Always close the client
      if (client != null) {
        try {
          client.close();
        } catch (closeError) {
          // Ignore close errors
        }
      }
    }
  }

  /// ประเภทประมูลทาง cm-api · id = รหัส (ฟอร์มส่ง quotation_type_code ไปที่ cm-api)
  static const List<Map<String, dynamic>> cmQuotationTypes = [
    {'id': 'AS01', 'code': 'AS01', 'name': 'ประมูลแบบทั่วไป(ได้ราคาสูงสุดเป็นผู้ชนะ)', 'description': 'ประมูลแบบทั่วไป(ได้ราคาสูงสุดเป็นผู้ชนะ)'},
    {'id': 'AS02', 'code': 'AS02', 'name': 'ประมูลแบบราคาลดลง(ได้ราคาต่ำสุดเป็นผู้ชนะ)', 'description': 'ประมูลแบบราคาลดลง(ได้ราคาต่ำสุดเป็นผู้ชนะ)'},
    {'id': 'AS03', 'code': 'AS03', 'name': 'ประมูลแบบลดตามจำนวนของสินค้า', 'description': 'ประมูลแบบลดตามจำนวนของสินค้า'},
  ];

  // Save Auction with new API
  // API Documentation: See docs/API_DOCUMENTATION.md
  // Endpoint: POST /quotation_controller.php?action=create_flutter_auction
  static Future<Map<String, dynamic>> saveAuction({
    required Map<String, dynamic> auctionData,
    List<File> imageFiles = const [],
  }) async {
    if (CmApi.enabled) return _saveViaCmApi(auctionData, imageFiles);
    try {
      // Validate image count (max 5 images according to API)
      const maxImages = 5;
      if (imageFiles.length > maxImages) {
        throw Exception(
            'Cannot upload more than $maxImages images. You tried to upload ${imageFiles.length} images.');
      }

      final url = '$baseUrl/quotation_controller.php?action=create_flutter_auction';

      // Create multipart request
      final request = http.MultipartRequest('POST', Uri.parse(url));

      // Add data as JSON string (required by API)
      // API expects: request.fields['data'] = jsonEncode(auctionData)
      final dataJson = jsonEncode(auctionData);
      request.fields['data'] = dataJson;
      
      // Debug: Print the data being sent
      AppLog.d('DEBUG: Sending auction data to API:');
      AppLog.d('URL: $url');
      AppLog.d('Data: $dataJson');
      AppLog.d('Data length: ${dataJson.length}');
      AppLog.d('Images count: ${imageFiles.length}');
      
      // Check if max_quantity_available is in the data
      try {
        final decodedData = jsonDecode(dataJson);
        if (decodedData is Map) {
          AppLog.d('DEBUG: Checking max_quantity_available in JSON:');
          AppLog.d('Has max_quantity_available: ${decodedData.containsKey('max_quantity_available')}');
          if (decodedData.containsKey('max_quantity_available')) {
            AppLog.d('max_quantity_available value: ${decodedData['max_quantity_available']}');
            AppLog.d('max_quantity_available type: ${decodedData['max_quantity_available'].runtimeType}');
          } else {
            AppLog.w('ERROR: max_quantity_available is NOT in the JSON data!');
            AppLog.d('Available keys: ${decodedData.keys.toList()}');
          }
        }
      } catch (e) {
        AppLog.w('DEBUG: Error checking JSON data: $e');
      }
      
      // For AS03, also add max_quantity_available as a separate field (in case API needs it)
      // This is in addition to the JSON data
      try {
        final decodedData = jsonDecode(dataJson);
        if (decodedData is Map && decodedData.containsKey('max_quantity_available')) {
          final maxQty = decodedData['max_quantity_available'];
          if (maxQty != null) {
            final qty = maxQty is int ? maxQty : (int.tryParse(maxQty.toString()) ?? 0);
            request.fields['max_quantity_available'] = qty.toString();
            AppLog.d('DEBUG: Also added max_quantity_available as separate form field: $qty');
          }
        }
      } catch (e) {
        AppLog.w('DEBUG: Error adding max_quantity_available as separate field: $e');
      }

      // Add images if provided
      // API expects: images[] field name (with brackets for array)
      for (int i = 0; i < imageFiles.length; i++) {
        final imageFile = imageFiles[i];
        if (await imageFile.exists()) {
          final imageStream = http.ByteStream(imageFile.openRead());
          final imageLength = await imageFile.length();
          
          final multipartFile = http.MultipartFile(
            'images[]', // Use array notation - PHP will receive as $_FILES['images']
            imageStream,
            imageLength,
            filename: imageFile.path.split('/').last,
          );
          
          request.files.add(multipartFile);
        }
      }
      
      // Debug: Print number of images
      AppLog.d('DEBUG: Sending ${imageFiles.length} image(s) with field name images[]');

      // Send request
      final streamedResponse = await ApiClient.instance.rawUpload.send(request).timeout(
        const Duration(seconds: 60), // เพิ่ม timeout สำหรับการอัปโหลดรูป
        onTimeout: () {
          throw TimeoutException('Request timeout after 60 seconds');
        },
      );

      // Get response
      final response = await http.Response.fromStream(streamedResponse);

      // API returns 201 on success, 200 is also acceptable
      if (response.statusCode == 200 || response.statusCode == 201) {
        try {
          final Map<String, dynamic> result = jsonDecode(response.body);
          
          // Debug: Print the response
          AppLog.d('DEBUG: API Response:');
          AppLog.d('Status Code: ${response.statusCode}');
          AppLog.d('Response Body: ${response.body}');
          AppLog.d('Parsed Result: $result');
          
          // Check if response has error status
          if (result['status'] == 'error') {
            final errorMessage = result['message'] ?? 'Unknown error';
            throw Exception('API Error: $errorMessage');
          }
          
          return result;
        } catch (e) {
          if (e is FormatException) {
            throw Exception('Invalid JSON response from server: ${response.body}');
          }
          rethrow;
        }
      } else {
        // Try to parse error response
        String errorMessage = 'Failed to save auction (${response.statusCode})';
        try {
          final errorResponse = jsonDecode(response.body);
          if (errorResponse is Map && errorResponse['message'] != null) {
            errorMessage = errorResponse['message'].toString();
          } else {
            errorMessage = response.body;
          }
        } catch (e) {
          errorMessage = response.body;
        }
        
        AppLog.w('DEBUG: API Error Response:');
        AppLog.d('Status Code: ${response.statusCode}');
        AppLog.d('Response Body: ${response.body}');
        
        throw Exception(errorMessage);
      }
    } catch (e) {
      if (e is SocketException) {
        throw Exception(
            'ไม่สามารถเชื่อมต่อกับเซิร์ฟเวอร์ได้ กรุณาตรวจสอบการเชื่อมต่ออินเทอร์เน็ต');
      } else if (e is TimeoutException) {
        throw Exception('การเชื่อมต่อใช้เวลานานเกินไป กรุณาลองใหม่อีกครั้ง');
      } else {
        throw Exception('Error saving auction: $e');
      }
    }
  }

  /// ลงขายทาง cm-api (POST /biddee/products) จากข้อมูลรูปแบบเดิมของ [formatAuctionDataForAPI]
  /// ไม่ส่ง customer_id / created_by / vendor_id · เซิร์ฟเวอร์ใส่ผู้ขายจาก token (T10)
  /// error ของเซิร์ฟเวอร์ส่งต่อเป็น AppError (ข้อความไทย) · คืนรูปแบบเดิม `{status: success, data}`
  static Future<Map<String, dynamic>> _saveViaCmApi(Map<String, dynamic> d, List<File> imageFiles) async {
    if (imageFiles.isEmpty || imageFiles.length > 5) {
      throw const AppError(AppErrorKind.rejected, serverMessage: 'สินค้าต้องมีรูป 1–5 รูป');
    }
    final type = d['quotation_type_code']?.toString() ?? 'AS01';
    num? number(Object? v) => v is num ? v : num.tryParse('${v ?? ''}');
    final product = await ProductCm.create(
      type: type,
      title: d['product_name']?.toString() ?? '',
      description: d['description']?.toString() ?? '',
      notes: d['notes']?.toString() ?? '',
      startPrice: number(d['starting_price']) ?? 0,
      step: type == 'AS03' ? null : number(d['min_increment']),
      quantity: type == 'AS03' ? number(d['max_quantity_available'])?.toInt() : null,
      startsAt: d['start_date']?.toString() ?? '',
      endsAt: d['end_date']?.toString() ?? '',
      imagePaths: [for (final f in imageFiles) f.path],
    );
    return {
      'status': 'success',
      'message': 'ลงสินค้าแล้ว รอเจ้าหน้าที่อนุมัติ',
      'data': {'quotation_id': product.quotationId},
    };
  }

  // Validate Auction Data
  static Map<String, dynamic> validateAuctionData(Map<String, dynamic> data) {
    final errors = <String, String>{};
    final isAS03 = data['quotation_type_code']?.toString() == 'AS03';

    // Required fields validation
    if (data['product_name']?.toString().isEmpty ?? true) {
      errors['product_name'] = 'กรุณากรอกชื่อสินค้า';
    }

    if (data['description']?.toString().isEmpty ?? true) {
      errors['description'] = 'กรุณากรอกรายละเอียดสินค้า';
    }

    // Fix starting_price validation (for AS03, this is bulk price)
    final startingPrice = data['starting_price'];
    if (startingPrice == null) {
      errors['starting_price'] = isAS03 
          ? 'กรุณากรอกราคาเหมา' 
          : 'กรุณากรอกราคาเริ่มต้น';
    } else {
      try {
        final price = double.tryParse(startingPrice.toString());
        if (price == null || price <= 0) {
          errors['starting_price'] = isAS03 
              ? 'กรุณากรอกราคาเหมา' 
              : 'กรุณากรอกราคาเริ่มต้น';
        }
      } catch (e) {
        errors['starting_price'] = isAS03 
            ? 'กรุณากรอกราคาเหมา' 
            : 'กรุณากรอกราคาเริ่มต้น';
      }
    }

    if (data['start_date']?.toString().isEmpty ?? true) {
      errors['start_date'] = 'กรุณาเลือกวันที่เริ่มต้น';
    }

    if (data['end_date']?.toString().isEmpty ?? true) {
      errors['end_date'] = 'กรุณาเลือกวันที่สิ้นสุด';
    }

    // วันจบต้องหลังวันเริ่ม และวันเริ่มต้องไม่ย้อนหลัง (เวลาเซิร์ฟเวอร์) · ⚠1
    final start = DateTime.tryParse(data['start_date']?.toString() ?? '');
    final end = DateTime.tryParse(data['end_date']?.toString() ?? '');
    if (start != null && end != null && !end.isAfter(start)) {
      errors['end_date'] = 'วันเวลาสิ้นสุดต้องหลังวันเวลาเริ่มต้น';
    }
    if (start != null && start.isBefore(ServerClock.now().subtract(const Duration(minutes: 5)))) {
      errors['start_date'] = 'วันเวลาเริ่มต้นต้องไม่ย้อนหลัง';
    }

    // AS01/AS02 ต้องกรอกขั้นต่ำเอง (เดิมว่างแล้วกลายเป็น 100 โดยผู้ขายไม่รู้)
    if (!isAS03) {
      final inc = double.tryParse(data['min_increment']?.toString() ?? '');
      if (inc == null || inc <= 0) {
        errors['min_increment'] = 'กรุณากรอกราคาขั้นต่ำต่อครั้ง';
      }
    }

    // ลบการตรวจสอบ seller_name และ seller_phone ออกเพราะไม่ใช้แล้ว

    if (data['purchase_order_type_id']?.toString().isEmpty ?? true) {
      errors['purchase_order_type_id'] = 'กรุณาเลือกประเภทสินค้า';
    }

    // For AS03, validate quantity fields instead of min_increment
    if (isAS03) {
      // Validate max_quantity_available (จำนวนสินค้าทั้งหมด - ส่งไป API)
      final maxQuantityAvailable = data['max_quantity_available'];
      if (maxQuantityAvailable == null || maxQuantityAvailable.toString().isEmpty) {
        errors['max_quantity_available'] = 'กรุณากรอกจำนวนสินค้าทั้งหมด';
      } else {
        try {
          final qty = int.tryParse(maxQuantityAvailable.toString());
          if (qty == null || qty <= 0) {
            errors['max_quantity_available'] = 'กรุณากรอกจำนวนสินค้าที่ถูกต้อง';
          }
        } catch (e) {
          errors['max_quantity_available'] = 'กรุณากรอกจำนวนสินค้าที่ถูกต้อง';
        }
      }
    }

    return {
      'isValid': errors.isEmpty,
      'errors': errors,
    };
  }

  // Format Auction Data for new API
  /// ผู้ใช้ระบบ ERP ที่สร้างใบเสนอราคาจากแอป (ค่าเริ่มต้นใน quotation_controller.php)
  static const int erpAppUserId = 2;

  /// ผู้ขายหลัก Cloudmate ใน ERP (ค่าเริ่มต้นใน quotation_controller.php)
  static const int erpCloudmateVendorId = 8;

  static Future<Map<String, dynamic>> formatAuctionDataForAPI(
      Map<String, dynamic> data) async {
    // Check if this is AS03 (bulk sale)
    // Try to get quotation_type_code from data, or check if max_quantity_available exists (indicates AS03)
    String? quotationTypeCode = data['quotation_type_code']?.toString();
    
    // If quotation_type_code is null but max_quantity_available exists, it's likely AS03
    if (quotationTypeCode == null && data.containsKey('max_quantity_available')) {
      quotationTypeCode = 'AS03';
      AppLog.d('DEBUG: formatAuctionDataForAPI - quotation_type_code was null, but max_quantity_available exists, assuming AS03');
    }
    
    final isAS03 = quotationTypeCode == 'AS03';
    
    // Debug: Check quotation type
    AppLog.d('DEBUG: formatAuctionDataForAPI - quotation_type_code: $quotationTypeCode, isAS03: $isAS03');
    AppLog.d('DEBUG: formatAuctionDataForAPI - data keys: ${data.keys.toList()}');
    AppLog.d('DEBUG: formatAuctionDataForAPI - has max_quantity_available: ${data.containsKey('max_quantity_available')}');
    
    // Convert prices to integers (API expects int, not string)
    final startingPrice = data['starting_price'];
    final minIncrement = data['min_increment'];
    
    int startingPriceInt = 0;
    int minIncrementInt = 100;
    
    if (startingPrice != null) {
      try {
        final price = double.tryParse(startingPrice.toString());
        startingPriceInt = price?.toInt() ?? 0;
      } catch (e) {
        startingPriceInt = 0;
      }
    }
    
    // For AS03, set min_increment to 1 (API requires > 0)
    // For other types, use the provided min_increment or default to 100
    if (isAS03) {
      minIncrementInt = 1; // API requires min_increment > 0 even for bulk sales
    } else if (minIncrement != null) {
      try {
        final increment = double.tryParse(minIncrement.toString());
        if (increment != null && increment > 0) {
          minIncrementInt = increment.toInt();
        } else {
          minIncrementInt = 100; // Default if invalid
        }
      } catch (e) {
        minIncrementInt = 100;
      }
    }
    
    // Get customer_id from SharedPreferences
    int customerId = 0;
    try {
      final prefs = await SharedPreferences.getInstance();
      final userIdStr = prefs.getString('id');
      if (userIdStr != null && userIdStr.isNotEmpty) {
        customerId = int.tryParse(userIdStr) ?? 0;
      }
    } catch (e) {
      AppLog.w('Error getting customer_id from SharedPreferences: $e');
    }
    
    final formattedData = {
      'product_name': data['product_name']?.toString() ?? '',
      'description': data['description']?.toString() ?? '',
      'customer_id': customerId, // เพิ่ม customer_id จาก user session
      'notes': data['notes']?.toString() ?? '',
      'starting_price': startingPriceInt, // Send as int (not string)
      'min_increment': minIncrementInt, // Send as int (not string)
      'start_date': data['start_date']?.toString() ?? '',
      'end_date': data['end_date']?.toString() ?? '',
      'purchase_order_type_id': data['purchase_order_type_id']?.toString() ?? '',
      // ลบ seller_name และ seller_phone ออกเพราะไม่ใช้แล้ว
      // เพิ่มข้อมูลที่จำเป็นตามตัวอย่าง API response
      'sourcing': true, // ใช้ boolean แทน string 'true'
      // ค่าเริ่มต้นของ ERP: ผู้ใช้ระบบที่สร้างใบเสนอราคาจากแอป และผู้ขายหลัก Cloudmate
      // เจ้าของสินค้าระบุด้วย customer_id ด้านบน (ERP ใช้ค่าเดียวกันนี้ถ้าไม่ส่ง) · ย้ายไป cm-api ในระยะ B
      'created_by': erpAppUserId,
      'vendor_id': erpCloudmateVendorId,
      // เก็บ quotation_type_code ไว้เพื่อใช้ในการตรวจสอบในครั้งต่อไป
      'quotation_type_code': quotationTypeCode ?? data['quotation_type_code']?.toString(),
    };
    
    // Add quantity data for AS03 (use max_quantity_available for API)
    // IMPORTANT: Always add max_quantity_available for AS03, even if 0
    // Also check if max_quantity_available already exists in data (from previous format call)
    if (isAS03 || data.containsKey('max_quantity_available')) {
      final maxQuantityAvailable = data['max_quantity_available'];
      AppLog.d('DEBUG: AS03 detected (isAS03: $isAS03) or max_quantity_available exists - value: $maxQuantityAvailable (type: ${maxQuantityAvailable.runtimeType})');
      
      // Convert to int (API expects int, not string)
      int qty = 0;
      if (maxQuantityAvailable != null) {
        if (maxQuantityAvailable is int) {
          qty = maxQuantityAvailable;
        } else if (maxQuantityAvailable is String) {
          qty = int.tryParse(maxQuantityAvailable.trim()) ?? 0;
        } else {
          qty = int.tryParse(maxQuantityAvailable.toString().trim()) ?? 0;
        }
      }
      
      // Always add max_quantity_available for AS03 (even if 0)
      formattedData['max_quantity_available'] = qty;
      AppLog.d('DEBUG: Added max_quantity_available to formattedData: $qty (type: ${qty.runtimeType})');
    } else {
      AppLog.d('DEBUG: Not AS03 - isAS03: $isAS03, quotation_type_code: $quotationTypeCode, has max_quantity_available: ${data.containsKey('max_quantity_available')}');
    }
    
    // Debug: Print the formatted data
    AppLog.d('DEBUG: Formatted auction data for API:');
    AppLog.d('Formatted Data: $formattedData');
    AppLog.d('Is AS03: $isAS03');
    AppLog.d('Quotation Type Code: $quotationTypeCode');
    if (isAS03) {
      AppLog.d('Max Quantity Available: ${formattedData['max_quantity_available']}');
      AppLog.d('Max Quantity Available Type: ${formattedData['max_quantity_available'].runtimeType}');
      if (!formattedData.containsKey('max_quantity_available')) {
        AppLog.w('ERROR: max_quantity_available is missing from formattedData!');
      }
    } else {
      AppLog.d('WARNING: Not AS03, max_quantity_available will not be added');
    }
    
    return formattedData;
  }

  // Get user's previous auctions (for relisting)
  static Future<List<Map<String, dynamic>>> getUserPreviousAuctions() async {
    // ทาง cm-api: สินค้าของฉันจาก token (/me/products) ที่หมดเวลาแล้ว ไม่โหลดรายการทั้งก้อนจาก ERP เดิมมากรอง
    if (CmApi.enabled) return _previousViaCmApi();
    http.Client? client;
    try {
      // Get customer_id from SharedPreferences
      final prefs = await SharedPreferences.getInstance();
      final userIdStr = prefs.getString('id') ?? '';
      
      if (userIdStr.isEmpty) {
        return [];
      }

      final customerId = int.tryParse(userIdStr) ?? 0;
      if (customerId == 0) {
        return [];
      }

      // Use ProductService to get all quotations
      // Note: We'll filter by customer_id on the client side since API might not support it
      final url = Uri.parse(
          '${Config.erpWriteBaseUrl}/modules/sales/controllers/list_quotation_type_auction_price_controller.php');
      
      client = _createHttpClient();
      
      final response = await client.get(
        url,
        headers: {
          'Content-Type': 'application/json',
          'Accept': 'application/json',
        },
      ).timeout(
        const Duration(seconds: 30),
        onTimeout: () {
          throw TimeoutException('Request timeout after 30 seconds');
        },
      );

      if (response.statusCode == 200) {
        final List<dynamic> data = jsonDecode(response.body);
        
        // Filter auctions by customer_id and only completed/ended auctions
        final now = DateTime.now();
        final userAuctions = data.where((item) {
          final itemCustomerId = item['customer_id']?.toString() ?? '';
          final endDateStr = item['auction_end_date']?.toString() ?? '';
          
          // Check if this auction belongs to the user
          if (itemCustomerId != userIdStr) {
            return false;
          }
          
          // Only include completed auctions (ended)
          if (endDateStr.isNotEmpty) {
            try {
              final endDate = DateTime.parse(endDateStr);
              return now.isAfter(endDate);
            } catch (e) {
              return false;
            }
          }
          
          return false;
        }).map((item) {
          return {
            'id': item['quotation_more_information_id']?.toString() ?? item['quotation_id']?.toString() ?? '',
            'quotation_id': item['quotation_id']?.toString() ?? '',
            'quotation_more_information_id': item['quotation_more_information_id']?.toString() ?? '',
            'product_name': item['short_text']?.toString() ?? item['description']?.toString() ?? '',
            'description': item['description']?.toString() ?? item['quotation_description']?.toString() ?? '',
            'notes': item['item_note']?.toString() ?? '',
            'starting_price': item['star_price']?.toString() ?? '0',
            'min_increment': item['minimum_increase']?.toString() ?? '0',
            'start_date': item['auction_start_date']?.toString() ?? '',
            'end_date': item['auction_end_date']?.toString() ?? '',
            'purchase_order_type_id': item['quotation_type_id']?.toString() ?? '',
            'quotation_type_code': item['quotation_type_code']?.toString() ?? '',
            'quotation_type_name': item['quotation_type_description']?.toString() ?? '',
            'image_url': item['quotation_image']?.toString() ?? '',
            'quantity': item['quantity']?.toString() ?? '1',
          };
        }).toList();

        return userAuctions.cast<Map<String, dynamic>>();
      } else {
        throw Exception(
            'Failed to load previous auctions: ${response.statusCode} - ${response.body}');
      }
    } catch (e) {
      if (e is SocketException) {
        throw Exception(
            'ไม่สามารถเชื่อมต่อกับเซิร์ฟเวอร์ได้ กรุณาตรวจสอบการเชื่อมต่ออินเทอร์เน็ต');
      } else if (e is TimeoutException) {
        throw Exception('การเชื่อมต่อใช้เวลานานเกินไป กรุณาลองใหม่อีกครั้ง');
      } else {
        AppLog.w('Error loading previous auctions: $e');
        return [];
      }
    } finally {
      if (client != null) {
        try {
          client.close();
        } catch (closeError) {
          // Ignore close errors
        }
      }
    }
  }

  /// สินค้าที่ฉันเคยลงและหมดเวลาแล้ว (ทาง cm-api) → ช่องเดียวกับทางเดิม ให้ป๊อปอัปลงขายซ้ำใช้ต่อได้ · รูปเป็น URL เต็มของ cm-api
  static Future<List<Map<String, dynamic>>> _previousViaCmApi() async {
    final now = DateTime.now();
    String n(double? v) => v == null ? '0' : (v == v.roundToDouble() ? '${v.round()}' : '$v');
    final mine = await ProductCm.mine();
    return [
      for (final item in mine)
        if (DateTime.tryParse(item.auctionEndDate ?? '')?.isBefore(now) ?? false)
          {
            'id': '${item.quotationId}',
            'quotation_id': '${item.quotationId}',
            'quotation_more_information_id': '',
            'product_name': item.description ?? '',
            'description': item.detail ?? '',
            'notes': item.itemNote ?? '',
            'starting_price': n(item.starPrice),
            'min_increment': n(item.minimumIncrease),
            'start_date': item.auctionStartDate ?? '',
            'end_date': item.auctionEndDate ?? '',
            'purchase_order_type_id': item.typeCode ?? '',
            'quotation_type_code': item.typeCode ?? '',
            'quotation_type_name': cmQuotationTypes
                    .firstWhere((t) => t['code'] == item.typeCode, orElse: () => const {})['name'] ??
                '',
            'image_url': jsonEncode(item.imageList ?? const <String>[]),
            'quantity': '${item.quantityTotal ?? 1}',
          },
    ];
  }

  /// โหลดรูปจาก URL ลงไฟล์ชั่วคราว (ใช้ตอนลงสินค้าซ้ำจากรายการเดิม) ผ่านตัวเชื่อมต่อกลาง
  /// URL ว่าง/ไม่ใช่ http(s)/รูปตัวอย่างในแอป หรือโหลดไม่ได้ คืน null · [dir] สำหรับ test
  static Future<File?> downloadImage(String imageUrl, {Directory? dir}) async {
    if (imageUrl.isEmpty ||
        imageUrl == 'assets/images/noimage.jpg' ||
        (!imageUrl.startsWith('http://') && !imageUrl.startsWith('https://'))) {
      return null;
    }
    try {
      final response = await ApiClient.instance.raw.get(Uri.parse(imageUrl));
      if (response.statusCode != 200) {
        AppLog.w('โหลดรูปไม่ได้: HTTP ${response.statusCode}');
        return null;
      }
      final folder = dir ?? await getTemporaryDirectory();
      final ext = p.extension(Uri.parse(imageUrl).path);
      final file = File(p.join(folder.path, '${DateTime.now().microsecondsSinceEpoch}${ext.isEmpty ? '.jpg' : ext}'));
      await file.writeAsBytes(response.bodyBytes);
      return file;
    } catch (error) {
      AppLog.w('โหลดรูปไม่ได้: ${error.runtimeType}');
      return null;
    }
  }
}
