import 'admin_api.dart';

/// สินค้าเดิมที่นำเข้ามาแบบไม่ทราบผู้ขาย (`GET /biddee/admin/products?seller_unresolved=1`)
class UnresolvedProduct {
  UnresolvedProduct(this.json);

  final Map<String, dynamic> json;

  /// id ประมูล (ใช้แสดง)
  int get auctionId => json.integer('id');

  /// id สินค้า (ใช้กับ POST products/{id}/seller)
  int get productId => json.integer('product_id');
  String get title => json.str('title');
  String get type => json.str('type');
  List<String> get images => (json['images'] is List ? json['images'] as List : const []).map((e) => '$e').toList();
  DateTime? get endsAt => json.time('ends_at');
  String get sellerName => json.str('seller_name');
  bool get sellerUnresolved => json.flag('seller_unresolved');
}

/// งานสินค้าของแอดมินที่ยังไม่มีในหน้าอนุมัติสินค้า: ตั้งผู้ขายให้สินค้าที่ไม่ทราบผู้ขาย (gaps ข้อ 11)
class AdminProductService {
  const AdminProductService();

  static const _base = '/biddee/admin/products';

  /// [status] pending / approved / rejected (สินค้าเดิมส่วนใหญ่อนุมัติแล้ว)
  Future<List<UnresolvedProduct>> unresolvedSellers({String status = 'approved', int page = 1}) async =>
      (await AdminApi.list(_base, {'status': status, 'seller_unresolved': 1, 'page': page, 'per_page': 50}))
          .map(UnresolvedProduct.new)
          .toList();

  /// ตั้งผู้ขายด้วยเลขสมาชิก (ครั้งเดียว) · ไม่พบ `SELLER_NOT_FOUND` · ตั้งแล้ว `SELLER_ALREADY_SET` · บัญชีไม่ active `SELLER_INACTIVE`
  Future<UnresolvedProduct> assignSeller(int productId, int customerNo) async =>
      UnresolvedProduct(await AdminApi.map('POST', '$_base/$productId/seller', body: {'customer_no': customerNo}));
}
