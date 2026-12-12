/// คูปองของผู้ใช้ (ช่องตาม `CouponResource` ของ cm-api · สัญญา `docs/contracts/06-coupons-chat.md`)
///
/// - `discount_amount` = ส่วนลดแบบบาทของแม่แบบ · `used_discount` = ส่วนลดที่ได้จริงตอนใช้
/// - `status` จากเซิร์ฟเวอร์คิดวันหมดอายุมาให้แล้ว (active / used / expired / cancelled)
class Coupon {
  final String id;
  final String code;
  final String userId;
  final String? userName;
  final String? userPhone;
  final String quotationId;
  final String? quotationTitle;
  final String status; // 'active', 'used', 'expired', 'cancelled'
  final double? discountAmount;
  final double? discountPercent;
  final double? minPurchaseAmount;
  final double? maxDiscountAmount;
  final DateTime createdAt;
  final DateTime? usedAt;
  final DateTime? expiresAt;
  final String? usedInOrderId;
  final String type; // 'bid_reward', 'promotion', 'special'
  final String? description;

  /// ชื่อคูปอง (ชื่อแม่แบบที่แอดมินตั้ง)
  final String? name;

  /// ส่วนลดที่ได้จริงตอนใช้ (บาท)
  final double? usedDiscount;

  Coupon({
    required this.id,
    required this.code,
    this.userId = '',
    this.userName,
    this.userPhone,
    this.quotationId = '',
    this.quotationTitle,
    required this.status,
    this.discountAmount,
    this.discountPercent,
    this.minPurchaseAmount,
    this.maxDiscountAmount,
    required this.createdAt,
    this.usedAt,
    this.expiresAt,
    this.usedInOrderId,
    this.type = 'bid_reward',
    this.description,
    this.name,
    this.usedDiscount,
  });

  static double? _d(Object? v) => v == null ? null : double.tryParse(v.toString());

  static DateTime? _t(Object? v) => v == null ? null : DateTime.tryParse(v.toString())?.toLocal();

  factory Coupon.fromJson(Map<String, dynamic> json) {
    return Coupon(
      id: json['id']?.toString() ?? '',
      code: json['code']?.toString() ?? '',
      userId: json['user_id']?.toString() ?? '',
      userName: json['user_name']?.toString(),
      userPhone: json['user_phone']?.toString(),
      quotationId: json['quotation_id']?.toString() ?? '',
      quotationTitle: json['quotation_title']?.toString(),
      status: json['status']?.toString() ?? 'active',
      discountAmount: _d(json['discount_amount']),
      discountPercent: _d(json['discount_percent']),
      minPurchaseAmount: _d(json['min_purchase_amount']),
      maxDiscountAmount: _d(json['max_discount_amount']),
      createdAt: _t(json['created_at']) ?? DateTime.now(),
      usedAt: _t(json['used_at']),
      expiresAt: _t(json['expires_at']),
      usedInOrderId: json['used_in_order_id']?.toString(),
      type: json['type']?.toString() ?? 'bid_reward',
      description: json['description']?.toString(),
      name: json['name']?.toString(),
      usedDiscount: _d(json['used_discount']),
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'code': code,
      'user_id': userId,
      'user_name': userName,
      'user_phone': userPhone,
      'quotation_id': quotationId,
      'quotation_title': quotationTitle,
      'status': status,
      'discount_amount': discountAmount,
      'discount_percent': discountPercent,
      'min_purchase_amount': minPurchaseAmount,
      'max_discount_amount': maxDiscountAmount,
      'created_at': createdAt.toIso8601String(),
      'used_at': usedAt?.toIso8601String(),
      'expires_at': expiresAt?.toIso8601String(),
      'used_in_order_id': usedInOrderId,
      'type': type,
      'description': description,
      'name': name,
      'used_discount': usedDiscount,
    };
  }

  bool get isActive => status == 'active' && !isExpired;
  bool get isExpired => status == 'expired' || (status == 'active' && expiresAt != null && DateTime.now().isAfter(expiresAt!));
  bool get isUsed => status == 'used';
  bool get isCancelled => status == 'cancelled';
  bool get canUse => isActive;

  /// รหัสประมูลที่ใช้คูปอง (`used_in_order_id` = `auction:<id>`) ไม่มีคืน null
  String? get usedAuctionId {
    final ref = usedInOrderId ?? '';
    return ref.startsWith('auction:') ? ref.substring('auction:'.length) : null;
  }

  /// ชื่อที่แสดง: ชื่อแม่แบบ ไม่มีใช้ชื่อตามประเภท
  String get displayName {
    final n = name?.trim() ?? '';
    if (n.isNotEmpty) return n;
    return switch (type) {
      'bid_reward' => 'คูปองรางวัลร่วมประมูล',
      'promotion' => 'คูปองโปรโมชัน',
      _ => 'คูปองพิเศษ',
    };
  }

  String get statusText {
    if (isUsed) return 'ใช้แล้ว';
    if (isCancelled) return 'ยกเลิก';
    if (isExpired) return 'หมดอายุ';
    return 'ใช้งานได้';
  }
}
