// ผลผู้ชนะประมูลหนึ่งรายการ (T5)
// สร้างจาก Map ของ WinnerService.convertWinnersToAppFormat หรือข้อมูลที่หน้าประมูลของฉันเติมชื่อผู้ชนะให้
// รวมคีย์ชื่อผู้ชนะที่เคยกระจาย (winner / winnerName / winner_name / ชื่อ+นามสกุล) เป็นช่องเดียว
import 'package:e_auction/core/server_clock.dart';

class Winner {
  Winner._(this._map);

  factory Winner.fromApp(Map<String, dynamic> map) => Winner._(Map<String, dynamic>.unmodifiable(map));

  final Map<String, dynamic> _map;

  /// Map รูปแบบเดิมสำหรับการ์ดที่ยังไม่ย้าย
  Map<String, dynamic> toMap() => Map<String, dynamic>.from(_map);

  String get id => _str(_map['id']);
  String get title => _str(_map['title']);
  String get quotationId => _str(_map['quotationId']);
  String get winnerBidderId => _str(_map['winnerBidderId']);

  /// ชื่อผู้ชนะ (ไม่มีข้อมูล = ว่าง)
  String get winnerName {
    for (final k in const ['winner', 'winnerName', 'winner_name']) {
      final v = _str(_map[k]);
      if (v.isNotEmpty) return v;
    }
    final full = [
      _str(_map['winner_firstname'], _str(_map['winnerFirstname'])),
      _str(_map['winner_lastname'], _str(_map['winnerLastname'])),
    ].where((e) => e.isNotEmpty).join(' ');
    if (full.isNotEmpty) return full;
    return _str(_map['winnerBidderName']);
  }

  String get winnerPhone => _str(_map['winner_phone'], _str(_map['winnerPhone'], _str(_map['phone'])));

  /// เบอร์ผู้ชนะซ่อน 4 ตัวท้าย (ไม่มี = ว่าง)
  String get maskedPhone {
    final p = winnerPhone;
    return p.length >= 4 ? '${p.substring(0, p.length - 4)} xxxx' : p;
  }

  /// ราคาที่ชนะ (null = ไม่มีข้อมูลราคา)
  num? get finalPrice {
    for (final k in const ['currentPrice', 'finalPrice', 'final_price', 'winnerPrice', 'winner_price', 'price']) {
      final v = _map[k];
      if (v == null) continue;
      if (v is num) return v;
      final n = num.tryParse('$v'.trim());
      if (n != null) return n;
    }
    return null;
  }

  /// วันจบ (ข้อความตามที่ได้มา สำหรับแสดงผล)
  String get completedText {
    for (final k in const ['auction_end_date', 'completedDate', 'completed_date', 'endDate', 'end_date']) {
      final v = _str(_map[k]);
      if (v.isNotEmpty) return v;
    }
    return '';
  }

  DateTime? get endAt => DateTime.tryParse(_str(_map['auction_end_date'], _str(_map['auctionEndTime'])));

  /// ปิดแล้วหรือยัง (เวลาเซิร์ฟเวอร์ · ไม่รู้เวลาปิด = ยัง)
  bool hasEndedAt([DateTime? now]) {
    final e = endAt;
    return e != null && (now ?? ServerClock.now()).isAfter(e);
  }

  String get fullAddress => _str(_map['winnerFullAddress']);

  /// ประมูลแบบลดจำนวน (AS03): ผู้จองทุกคนได้ตามที่จอง ไม่มีผู้ชนะคนเดียว
  bool get isAs03 =>
      _str(_map['quotation_type_code'], _str(_map['quotationTypeCode'], _str(_map['type']))).toUpperCase() == 'AS03';

  /// จำนวนที่ฉันจองได้ (AS03 · ไม่มีข้อมูล = null)
  /// `my_quantity` จากผลประมูล · `reservedQuantity` จากแท็บชนะของฉัน (ไม่อ่าน `quantity` เพราะบางหน้าคือจำนวนทั้งรอบ)
  int? get myQuantity => _int(_map['my_quantity'] ?? _map['reservedQuantity']);

  /// ยอดรวมที่ฉันจอง (AS03)
  num? get myTotalAmount => _num(_map['my_total_amount']);

  /// ราคาต่อชิ้น (AS03)
  num? get unitPrice => _num(_map['unit_price']);

  /// จำนวนที่จองทั้งรอบ / จำนวนผู้จอง (AS03 · ทางเดิมไม่มี = null)
  int? get totalReservedQuantity => _int(_map['total_reserved_quantity']);
  int? get reserverCount => _int(_map['reserver_count']);

  static num? _num(Object? v) => v is num ? v : num.tryParse('${v ?? ''}'.trim());
  static int? _int(Object? v) => _num(v)?.toInt();

  static String _str(Object? v, [String fallback = '']) {
    final s = v?.toString().trim() ?? '';
    return s.isEmpty ? fallback : s;
  }

  @override
  String toString() => 'Winner($id, $winnerName)';
}
