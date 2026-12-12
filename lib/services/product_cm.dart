import '../core/cm_api.dart';
import 'product_approval_service.dart';

/// สินค้าลงขายทาง cm-api (`/biddee/products*`, `/biddee/me/products`, `/biddee/admin/products*`)
/// ตามสัญญา `cm-api/docs/contracts/03-05-auctions.md` ข้อ 5
///
/// - ผู้ขายมาจาก token: ไม่ส่ง `customer_id` / `vendor_id` / `created_by` (เซิร์ฟเวอร์ใส่เอง · T10)
/// - สิทธิ์แอดมินตรวจที่เซิร์ฟเวอร์ (B2) · ผู้ใช้ทั่วไปได้ 403
/// - แจ้งผลอนุมัติ: เซิร์ฟเวอร์ส่ง push และข้อความเข้าห้องแชทของผู้ขายเอง (T12) แอปไม่ต้องส่งแชท
/// - แปลงผลเป็น [ProductQuotation] ตัวเดิม ให้หน้าสินค้าของฉัน/หน้าอนุมัติใช้ต่อได้
class ProductCm {
  ProductCm._();

  static const _statusCodes = {'pending': 0, 'approved': 1, 'rejected': 2, 'sold_out': 3};

  /// ลงขาย (multipart) → สินค้าที่สร้าง สถานะรออนุมัติ
  /// [startsAt] / [endsAt] รูปแบบ `yyyy-MM-dd HH:mm:ss` เวลาไทย
  static Future<ProductQuotation> create({
    required String type,
    required String title,
    String description = '',
    String notes = '',
    required num startPrice,
    num? step,
    int? quantity,
    required String startsAt,
    required String endsAt,
    required List<String> imagePaths,
  }) async {
    final data = await CmApi.multipart('/biddee/products', fields: [
      MapEntry('type', type),
      MapEntry('title', title),
      MapEntry('description', description),
      MapEntry('notes', notes),
      MapEntry('start_price', _n(startPrice)),
      if (type != 'AS03' && step != null) MapEntry('step', _n(step)),
      if (type == 'AS03' && quantity != null) MapEntry('quantity', '$quantity'),
      MapEntry('starts_at', startsAt),
      MapEntry('ends_at', endsAt),
    ], files: [
      for (final p in imagePaths) MapEntry('images[]', p),
    ]);
    return fromCm(Map<String, dynamic>.from(data as Map));
  }

  /// สินค้าของฉันทุกหน้า (ใหม่ → เก่า)
  static Future<List<ProductQuotation>> mine() async {
    final out = <ProductQuotation>[];
    for (var page = 1; page <= 20; page++) {
      final data = await CmApi.call('GET', '/biddee/me/products?per_page=100&page=$page');
      final rows = _rows(data);
      out.addAll(rows.map(fromCm));
      if (rows.length < 100) break;
    }
    return out;
  }

  /// แก้สินค้า (เจ้าของ) ส่งเฉพาะช่องที่ส่งมา · [keepImages] = URL รูปเดิมที่เก็บไว้ · [newImages] = path รูปใหม่
  /// แก้แล้วกลับไปรออนุมัติ · แก้ไม่ได้ได้ AppError code `PRODUCT_HAS_BIDS` / `PRODUCT_STARTED` / `PRODUCT_CLOSED`
  static Future<ProductQuotation> update(
    int productId, {
    String? title,
    String? description,
    String? notes,
    num? startPrice,
    num? step,
    int? quantity,
    String? startsAt,
    String? endsAt,
    List<String>? keepImages,
    List<String> newImages = const [],
  }) async {
    final fields = <MapEntry<String, String>>[
      if (title != null) MapEntry('title', title),
      if (description != null) MapEntry('description', description),
      if (notes != null) MapEntry('notes', notes),
      if (startPrice != null) MapEntry('start_price', _n(startPrice)),
      if (step != null) MapEntry('step', _n(step)),
      if (quantity != null) MapEntry('quantity', '$quantity'),
      if (startsAt != null) MapEntry('starts_at', startsAt),
      if (endsAt != null) MapEntry('ends_at', endsAt),
      // ไม่เก็บรูปเดิมเลย: ส่งค่าที่ไม่ตรงกับรูปไหน (ค่าว่างถูกแปลงเป็น null แล้วไม่ผ่านการตรวจของเซิร์ฟเวอร์)
      if (keepImages != null && keepImages.isEmpty) const MapEntry('keep_images[]', '-'),
      if (keepImages != null) for (final k in keepImages) MapEntry('keep_images[]', k),
    ];
    final data = await CmApi.multipart('/biddee/products/$productId',
        fields: fields, files: [for (final p in newImages) MapEntry('images[]', p)]);
    return fromCm(Map<String, dynamic>.from(data as Map));
  }

  /// ยกเลิกสินค้า (เจ้าของ) · มีผู้เสนอราคาแล้วได้ `PRODUCT_HAS_BIDS`
  static Future<void> cancel(int productId) => CmApi.call('DELETE', '/biddee/products/$productId');

  /// รายการของแอดมิน (`status` = pending / approved / rejected / sold_out · null = ทุกสถานะ)
  static Future<List<ProductQuotation>> adminList({String? status}) async {
    final out = <ProductQuotation>[];
    for (var page = 1; page <= 20; page++) {
      final q = [if (status != null) 'status=$status', 'per_page=100', 'page=$page'].join('&');
      final rows = _rows(await CmApi.call('GET', '/biddee/admin/products?$q'));
      out.addAll(rows.map(fromCm));
      if (rows.length < 100) break;
    }
    return out;
  }

  /// แอดมินอนุมัติ/ปฏิเสธ (ปฏิเสธต้องมี [comment]) · [erp] = ส่งเข้า ERP พร้อมกัน `{vendor_id, vendor_name, vendor_sequence}`
  /// คืนสินค้าหลังพิจารณา และผลส่ง ERP (ถ้าส่ง · ส่งไม่ผ่านไม่ย้อนการอนุมัติ)
  static Future<({ProductQuotation product, Map<String, dynamic>? erp})> review(int productId,
      {required String decision, String? comment, Map<String, String>? erp}) async {
    final data = Map<String, dynamic>.from(await CmApi.call('POST', '/biddee/admin/products/$productId/review', body: {
      'decision': decision,
      if (comment != null && comment.trim().isNotEmpty) 'comment': comment.trim(),
      if (erp != null) 'erp': erp,
    }) as Map);
    final erpResult = data['erp'] is Map ? Map<String, dynamic>.from(data['erp'] as Map) : null;
    return (product: fromCm(data), erp: erpResult);
  }

  /// ส่งสินค้าที่อนุมัติแล้วเข้ารายการรออนุมัติ material master ของ ERP → `{staging_id, material_code, status, created}`
  static Future<Map<String, dynamic>> submitToErp(int productId,
      {required String vendorId, required String vendorName, String? vendorSequence}) async {
    final data = await CmApi.call('POST', '/biddee/admin/products/$productId/erp', body: {
      'vendor_id': vendorId,
      'vendor_name': vendorName,
      if (vendorSequence != null && vendorSequence.isNotEmpty) 'vendor_sequence': vendorSequence,
    });
    return data is Map ? Map<String, dynamic>.from(data) : <String, dynamic>{};
  }

  /// สินค้า cm-api → [ProductQuotation]
  static ProductQuotation fromCm(Map<String, dynamic> a) {
    final q = a['quantity'] is Map ? a['quantity'] as Map : const {};
    final images = a['images'] is List ? (a['images'] as List).map((e) => '$e').where((e) => e.isNotEmpty).toList() : <String>[];
    final comment = a['review_comment']?.toString().trim() ?? '';
    final phone = a['seller_phone']?.toString() ?? '';
    return ProductQuotation(
      quotationId: _int(a['product_id']) ?? 0,
      customerId: _int(a['seller_customer_id']),
      description: a['title']?.toString(),
      detail: a['description']?.toString(),
      additionalNotes: a['description']?.toString(),
      itemNote: a['notes']?.toString(),
      typeDescription: a['type']?.toString(),
      phone: phone.isEmpty ? null : phone,
      starPrice: _double(a['start_price']),
      minimumIncrease: _double(a['step']),
      auctionStartDate: a['starts_at']?.toString(),
      auctionEndDate: a['ends_at']?.toString(),
      status: _statusCodes[a['approval_status']?.toString()] ?? 0,
      createdAt: a['created_at']?.toString(),
      approvalComment: comment.isEmpty ? null : comment,
      fromCmApi: true,
      typeCode: a['type']?.toString(),
      state: a['state']?.toString(),
      bidCount: _int(a['bid_count']) ?? 0,
      quantityTotal: _int(q['total']),
      imageList: images,
    );
  }

  static List<Map<String, dynamic>> _rows(Object? data) =>
      data is List ? data.whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList() : const [];

  static int? _int(Object? v) => v is int ? v : int.tryParse('${v ?? ''}');

  static double? _double(Object? v) => v is num ? v.toDouble() : double.tryParse('${v ?? ''}');

  /// ตัวเลขเป็นข้อความ ไม่มี .0 ท้ายจำนวนเต็ม
  static String _n(num v) => v == v.roundToDouble() ? '${v.round()}' : '$v';
}
