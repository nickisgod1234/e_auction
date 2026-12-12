// รายการที่ฉันเสนอราคา/จองไว้ (T5) หนึ่งแถวต่อหนึ่งครั้งที่เสนอ
// สร้างจาก Map ของ UserBidHistoryService.convertBidHistoryToAppFormat (ทั้งทาง ERP และ cm-api)
// การ์ดที่ยังไม่ย้ายใช้ toMap() ได้ค่าเดิมทุกช่อง
import 'package:e_auction/core/server_clock.dart';
import 'package:e_auction/models/auction.dart';

/// สถานะของฉันในประมูลนั้น
enum MyBidStatus {
  winning('winning', 'กำลังชนะ'),
  outbid('outbid', 'ถูกแซง'),
  won('won', 'ชนะการประมูล'),
  lost('lost', 'ไม่ชนะการประมูล'),

  /// AS03 ที่ยังไม่ปิด หรือข้อมูลไม่พอจะเทียบราคา
  active('active', 'กำลังประมูล'),
  unknown('unknown', 'ไม่ทราบสถานะ');

  const MyBidStatus(this.code, this.label);
  final String code;
  final String label;

  static MyBidStatus fromCode(Object? code) {
    final c = '${code ?? ''}';
    for (final s in values) {
      if (s.code == c) return s;
    }
    return unknown;
  }
}

class BidRecord {
  BidRecord._(this._map);

  factory BidRecord.fromApp(Map<String, dynamic> map) => BidRecord._(Map<String, dynamic>.unmodifiable(map));

  final Map<String, dynamic> _map;

  /// Map รูปแบบเดิมสำหรับการ์ดที่ยังไม่ย้าย
  Map<String, dynamic> toMap() => Map<String, dynamic>.from(_map);

  String get id => _str(_map['id']);

  /// รหัสที่ API ประมูลใช้
  String get infoId => _str(_map['quotation_more_information_id'], id);

  /// รหัสสินค้า (ใช้จัดกลุ่มหลายครั้งที่เสนอในประมูลเดียวกัน)
  String get quotationId => _str(_map['quotationId']);
  String get bidId => _str(_map['bidId']);
  String get title => _str(_map['title']);

  AuctionType get type => AuctionType.fromCode(_map['quotation_type_code'] ?? _map['type_code']);

  double get myBid => _num(_map['myBid']);
  double get currentPrice => _num(_map['currentPrice']);
  double get startingPrice => _num(_map['startingPrice']);
  double get minimumIncrease => _num(_map['minimumIncrease']);
  String get bidTime => _str(_map['bidTime']);

  String get image => _str(_map['image'], 'assets/images/noimage.jpg');

  MyBidStatus get status => MyBidStatus.fromCode(_map['status']);

  /// ข้อความเวลาที่เหลือ ณ ตอนแปลงข้อมูล
  String get timeRemaining => _str(_map['timeRemaining']);

  DateTime? get endAt => DateTime.tryParse(_str(_map['auction_end_date'], _str(_map['auction_end_time'])));

  /// ปิดแล้วหรือยัง (เวลาเซิร์ฟเวอร์ · ไม่รู้เวลาปิด = ยัง)
  bool hasEndedAt([DateTime? now]) {
    final e = endAt;
    return e != null && (now ?? ServerClock.now()).isAfter(e);
  }

  // AS03
  int get quantityRequested => _num(_map['quantity_requested']).toInt();
  double get totalAmount => _num(_map['total_amount']);

  /// ราคานี้ดีกว่าอีกราคาไหม (AS02 ต่ำกว่าดีกว่า · อื่นๆ สูงกว่าดีกว่า)
  bool isBetterThan(BidRecord other) => type == AuctionType.priceDown ? myBid < other.myBid : myBid > other.myBid;

  /// เหลือแถวที่ดีที่สุดของฉันในแต่ละประมูล (เรียงตามลำดับที่พบครั้งแรก)
  static List<BidRecord> bestPerAuction(Iterable<BidRecord> bids) {
    final best = <String, BidRecord>{};
    for (final b in bids) {
      final cur = best[b.quotationId];
      if (cur == null || b.isBetterThan(cur)) best[b.quotationId] = b;
    }
    return best.values.toList();
  }

  static String _str(Object? v, [String fallback = '']) {
    final s = v?.toString() ?? '';
    return s.isEmpty ? fallback : s;
  }

  static double _num(Object? v) => v is num ? v.toDouble() : double.tryParse('${v ?? ''}'.trim()) ?? 0;

  @override
  String toString() => 'BidRecord($infoId, ${status.code}, $myBid)';
}
