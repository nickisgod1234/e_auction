import 'admin_api.dart';

/// คูปอง 1 แบบ (`GET /biddee/admin/coupons`)
class AdminCoupon {
  AdminCoupon(this.json);

  final Map<String, dynamic> json;

  int get id => json.integer('id');
  String get name => json.str('name');
  String get description => json.str('description');
  String get type => json.str('type');
  String get claimCode => json.str('claim_code');
  String get discountType => json.str('discount_type');
  double get discountValue => json.number('discount_value');
  double get minPurchase => json.number('min_purchase_amount');
  double? get maxDiscount => json.numberOrNull('max_discount_amount');
  int get validDays => json.integer('valid_days');
  DateTime? get startsAt => json.time('starts_at');
  DateTime? get endsAt => json.time('ends_at');
  int? get totalLimit => json.intOrNull('total_limit');
  int get perAccountLimit => json.integer('per_account_limit');
  String get status => json.str('status');
  bool get isActive => status == 'active';
  bool get availableNow => json.flag('available_now');
  int get issuedCount => json.integer('issued_count');

  static const typeLabels = {'bid_reward': 'รางวัลผู้ประมูล', 'promotion': 'โปรโมชัน (กรอกรหัส)', 'special': 'พิเศษ (แอดมินแจก)'};
  String get typeLabel => typeLabels[type] ?? type;

  /// "ลด 10%" / "ลด 100 บาท"
  String get discountLabel {
    String n(double v) => v == v.roundToDouble() ? v.toStringAsFixed(0) : v.toStringAsFixed(2);
    return discountType == 'percent' ? 'ลด ${n(discountValue)}%' : 'ลด ${n(discountValue)} บาท';
  }
}

/// คูปองที่ออกให้สมาชิกแล้ว 1 ใบ (`GET /biddee/admin/coupon-redemptions`)
class AdminRedemption {
  AdminRedemption(this.json);

  final Map<String, dynamic> json;

  int get id => json.integer('id');
  String get code => json.str('code');
  String get couponName => json.child('coupon').str('name');
  String get accountName {
    final a = json.child('account');
    final name = a.str('display_name');
    return name.isNotEmpty ? name : 'สมาชิก #${a.integer('customer_id')}';
  }

  String get accountPhoneMasked => json.child('account').str('phone_masked');

  /// active · used · expired · cancelled
  String get status => json.str('status');
  DateTime? get expiresAt => json.time('expires_at');
  DateTime? get usedAt => json.time('used_at');
  String get orderRef => json.str('used_in_order_ref');
  double? get discountAmount => json.numberOrNull('discount_amount');

  static const statusLabels = {'active': 'ใช้ได้', 'used': 'ใช้แล้ว', 'expired': 'หมดอายุ', 'cancelled': 'ยกเลิกแล้ว'};
  String get statusLabel => statusLabels[status] ?? status;
}

/// จัดการคูปองและคูปองที่ออกแล้วจากเมนูแอดมินในแอป (gaps ข้อ 8) · logic ตัวเดียวกับเว็บหลังบ้าน
class AdminCouponService {
  const AdminCouponService();

  static const _base = '/biddee/admin/coupons';
  static const _redemptions = '/biddee/admin/coupon-redemptions';

  Future<List<AdminCoupon>> list({String? q, String? status, String? type}) async =>
      (await AdminApi.list(_base, {'q': q?.trim(), 'status': status, 'type': type, 'per_page': 100}))
          .map(AdminCoupon.new)
          .toList();

  /// สร้าง · ต้องมี name type discount_type discount_value (promotion ต้องมี claim_code) · ผิดได้ `VALIDATION_ERROR`
  Future<AdminCoupon> create(Map<String, Object?> fields) async =>
      AdminCoupon(await AdminApi.map('POST', _base, body: fields));

  /// แก้ (ส่งเฉพาะช่องที่แก้)
  Future<AdminCoupon> update(int id, Map<String, Object?> fields) async =>
      AdminCoupon(await AdminApi.map('PUT', '$_base/$id', body: fields));

  /// เปิด/ปิดแจก (`active` / `inactive`) · ปิด = หยุดแจกใหม่ ใบเดิมยังใช้ได้
  Future<AdminCoupon> setStatus(int id, String status) async =>
      AdminCoupon(await AdminApi.map('POST', '$_base/$id/status', body: {'status': status}));

  /// แจกให้สมาชิก (id บัญชี สูงสุด 100) → (ได้, ข้าม) · คูปองใช้ไม่ได้ `COUPON_NOT_AVAILABLE`
  Future<({int issued, int skipped})> issue(int id, List<int> accountIds) async {
    final data = await AdminApi.map('POST', '$_base/$id/issue', body: {'account_ids': accountIds});
    return (issued: data.integer('issued'), skipped: data.integer('skipped'));
  }

  /// [q] = รหัสคูปองหรือเบอร์บางส่วน · [status] active/used/expired/cancelled
  Future<List<AdminRedemption>> redemptions({String? q, String? status, int page = 1}) async =>
      (await AdminApi.list(_redemptions, {'q': q?.trim(), 'status': status, 'page': page, 'per_page': 50}))
          .map(AdminRedemption.new)
          .toList();

  /// ยกเลิกคูปองที่ออกแล้ว · ใช้ไปแล้ว/ยกเลิกแล้วได้ `COUPON_NOT_USABLE`
  Future<AdminRedemption> cancelRedemption(int id) async =>
      AdminRedemption(await AdminApi.map('POST', '$_redemptions/$id/cancel'));

  /// บันทึกว่าใช้แล้วกับเอกสารขาย [orderRef] ยอด [amount] (ตรวจยอดขั้นต่ำที่เซิร์ฟเวอร์)
  Future<AdminRedemption> useRedemption(int id, {required double amount, required String orderRef}) async =>
      AdminRedemption(await AdminApi.map('POST', '$_redemptions/$id/use', body: {'amount': amount, 'order_ref': orderRef}));
}
