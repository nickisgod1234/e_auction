// ข้อมูลประมูลหนึ่งรายการ (T5)
// สร้างจาก Map รูปแบบแอป (ผลของ ProductService.convertToAppFormat) ทั้งทาง ERP และ cm-api
// หน้าที่ยังไม่ย้ายใช้ toMap() ได้ค่าเดิมทุกช่อง จึงค่อยๆ ย้ายทีละหน้าได้
import 'package:e_auction/core/server_clock.dart';

/// ประเภทประมูล
enum AuctionType {
  /// AS01 ประมูลราคา สูงสุดชนะ
  priceUp('AS01'),

  /// AS02 ประมูลย้อนกลับ ต่ำสุดชนะ
  priceDown('AS02'),

  /// AS03 ประมูลลดจำนวน ราคาเหมา จองตามจำนวน
  quantity('AS03'),

  unknown('');

  const AuctionType(this.code);
  final String code;

  static AuctionType fromCode(Object? code) {
    final c = '${code ?? ''}'.trim().toUpperCase();
    for (final t in values) {
      if (t != unknown && t.code == c) return t;
    }
    return unknown;
  }
}

/// สถานะตามเวลา (คิดจากเวลาเซิร์ฟเวอร์)
enum AuctionStatus { upcoming, live, ended, unknown }

class Auction {
  Auction._(this._map);

  /// สร้างจาก Map รูปแบบแอป · ไม่แก้ Map ต้นฉบับ
  factory Auction.fromApp(Map<String, dynamic> map) => Auction._(Map<String, dynamic>.unmodifiable(map));

  final Map<String, dynamic> _map;

  /// Map รูปแบบเดิมสำหรับหน้าที่ยังไม่ย้าย (ค่าเหมือนเดิมทุกช่อง)
  Map<String, dynamic> toMap() => Map<String, dynamic>.from(_map);

  String get id => _str(_map['id']);

  /// รหัสที่ API ประมูลใช้ (quotation_more_information_id · ไม่มีใช้ id)
  String get infoId => _str(_map['quotation_more_information_id'], id);

  /// ชื่อสินค้า (ข้อมูลบางทางมีแค่ short_text)
  String get title => _str(_map['title'], _str(_map['short_text']));
  String get description => _str(_map['description']);
  String get itemNote => _str(_map['item_note']);

  AuctionType get type => AuctionType.fromCode(_map['quotation_type_code']);
  String get typeCode => _str(_map['quotation_type_code']);
  String get typeDescription => _str(_map['quotation_type_description']);

  int get currentPrice => _int(_map['currentPrice']);
  int get startingPrice => _int(_map['startingPrice']);
  int get minimumIncrease => _int(_map['minimum_increase']);
  int get bidCount => _int(_map['bidCount']);

  /// จำนวนครั้งที่เสนอราคาทั้งหมด (ไม่มีข้อมูล = จำนวนผู้ประมูล แบบเดิม)
  int get totalBids => _map.containsKey('totalBids') ? _int(_map['totalBids']) : bidCount;
  String get currency => _str(_map['currency'], 'THB');

  /// รูปแรก (ไม่มีรูป = assets/images/noimage.jpg)
  String get image => _str(_map['image'], 'assets/images/noimage.jpg');
  List<String> get images {
    final v = _map['images'];
    if (v is List && v.isNotEmpty) return List.unmodifiable(v.map((e) => '$e'));
    return [image];
  }

  DateTime? get startAt => DateTime.tryParse(_str(_map['auction_start_date']));
  DateTime? get endAt => DateTime.tryParse(_str(_map['auction_end_date']));

  /// สถานะ ณ เวลาที่ส่งมา (ค่าเริ่มคือเวลาเซิร์ฟเวอร์)
  AuctionStatus statusAt([DateTime? now]) {
    final s = startAt, e = endAt;
    if (s == null || e == null) return AuctionStatus.unknown;
    final t = now ?? ServerClock.now();
    if (t.isBefore(s)) return AuctionStatus.upcoming;
    if (t.isAfter(e)) return AuctionStatus.ended;
    return AuctionStatus.live;
  }

  AuctionStatus get status => statusAt();

  /// เลยเวลาปิดแล้วหรือยัง (ไม่รู้เวลาปิด = ยัง)
  bool hasEndedAt([DateTime? now]) {
    final e = endAt;
    return e != null && (now ?? ServerClock.now()).isAfter(e);
  }

  /// เวลาที่เหลือก่อนปิด (ปิดแล้ว/ไม่รู้เวลา = Duration.zero)
  Duration remainingAt([DateTime? now]) {
    final e = endAt;
    if (e == null) return Duration.zero;
    final d = e.difference(now ?? ServerClock.now());
    return d.isNegative ? Duration.zero : d;
  }

  // AS03
  int get quantity => _int(_map['quantity']);
  int get quantitySold => _int(_map['current_quantity_sold']);
  int get quantityMax => _int(_map['max_quantity_available']);

  /// จำนวนที่ยังจองได้ (AS03)
  int get quantityLeft {
    final left = quantityMax - quantitySold;
    return left < 0 ? 0 : left;
  }

  /// AS03 จองครบจำนวนแล้ว
  bool get isQuantityFull => quantityMax > 0 && quantitySold >= quantityMax;

  String get sellerName => _str(_map['sellerName']);
  String get sellerRating => _str(_map['sellerRating']);
  String get brand => _str(_map['brand']);
  String get model => _str(_map['model']);
  String get material => _str(_map['material']);
  String get size => _str(_map['size']);
  String get color => _str(_map['color']);
  String get condition => _str(_map['condition']);

  static String _str(Object? v, [String fallback = '']) {
    final s = v?.toString() ?? '';
    return s.isEmpty ? fallback : s;
  }

  static int _int(Object? v) {
    if (v is int) return v;
    if (v is num) return v.toInt();
    final s = '${v ?? ''}'.trim();
    return int.tryParse(s) ?? double.tryParse(s)?.toInt() ?? 0;
  }

  @override
  bool operator ==(Object other) => other is Auction && other.id == id && id.isNotEmpty;

  @override
  int get hashCode => id.hashCode;

  @override
  String toString() => 'Auction($id, $typeCode, $title)';
}
