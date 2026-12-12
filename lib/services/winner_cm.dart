import 'package:intl/intl.dart';

import 'package:shared_preferences/shared_preferences.dart';

import '../core/cm_api.dart';
import 'auction_cm.dart';

/// ผู้ชนะทาง cm-api สำหรับหน้า "ตรวจสอบผู้ชนะ" ของแอดมิน (`GET /biddee/admin/winners` อ่านอย่างเดียว)
///
/// - สิทธิ์แอดมินตรวจที่เซิร์ฟเวอร์จาก token (ผู้ใช้ทั่วไป/ผู้ขายได้ 403 แสดงข้อความไทยจาก AppError)
/// - ข้อมูลมาจาก `cm_pos.tb_auction_winners` ที่งานตั้งเวลาของ cm-api เขียน (ไม่เขียนทับ customer_id ผู้ขาย)
/// - แปลงเป็นช่องแบบ `get_all_winners` / `get_all_auctions` เดิม ให้หน้าจอและ `convertWinnersToAppFormat` ใช้ต่อได้
class WinnerCm {
  WinnerCm._();

  /// [status] = `announced` (ประกาศแล้ว) · `cancelled` (ยกเลิกผลแล้ว) · `pending` (หมดเวลา มีผู้เสนอ รองานตั้งเวลาปิด) · ดึงทุกหน้า
  static Future<List<Map<String, dynamic>>> adminList(String status) async {
    final out = <Map<String, dynamic>>[];
    for (var page = 1; page <= 20; page++) {
      final data = await CmApi.call('GET', '/biddee/admin/winners?status=$status&per_page=100&page=$page');
      final rows = data is List
          ? data.whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList()
          : <Map<String, dynamic>>[];
      out.addAll(rows.map(legacyRow));
      if (rows.length < 100) break;
    }
    return out;
  }

  /// ยกเลิกผลประมูล (`POST /biddee/admin/winners/{result_id}/cancel`) → ผลประมูล ([WinnerResult])
  /// คืนผลได้ภายหลัง ([restore]) หรือประกาศผู้เสนอถัดไป ([announceNext]) · เซิร์ฟเวอร์คืนคูปองที่ใช้กับประมูลนั้น
  /// ส่ง `status=cancelled` ให้ ERP และแจ้งผู้ชนะ (push `result_cancelled`) · ยกเลิกซ้ำได้ `RESULT_ALREADY_CANCELLED`
  static Future<WinnerResult> cancel(int resultId, String reason) async => WinnerResult(
      await _map('POST', '/biddee/admin/winners/$resultId/cancel', {'reason': reason.trim()}));

  /// คืนผล (`POST .../restore`) ผู้ชนะเดิมกลับเป็นผู้ชนะ · [reason] บังคับ 3–500 ตัว
  /// 409 `RESULT_NOT_CANCELLED` / `RESULT_SUPERSEDED` / `RESULT_ANNOUNCED_EXISTS` · ผู้ชนะได้ push `result_restored`
  static Future<WinnerResult> restore(int resultId, String reason) async => WinnerResult(
      await _map('POST', '/biddee/admin/winners/$resultId/restore', {'reason': reason.trim()}));

  /// ประกาศผู้เสนอราคาอันดับถัดไปแทนผลที่ยกเลิก (`POST .../next`) → ผลใหม่ (result_id ใหม่ · replaces_result_id = ผลเดิม)
  /// 409 `NEXT_NOT_SUPPORTED` (AS03) / `NO_NEXT_BIDDER` / `RESULT_NOT_CANCELLED` / `RESULT_SUPERSEDED` · ผู้ชนะใหม่ได้ push `won`
  static Future<WinnerResult> announceNext(int resultId, {String? reason}) async {
    final r = reason?.trim() ?? '';
    return WinnerResult(await _map('POST', '/biddee/admin/winners/$resultId/next', {'reason': r.isEmpty ? null : r}));
  }

  /// ประวัติยกเลิก/คืนผล/ประกาศถัดไปของประมูลนั้น (`GET .../history`)
  static Future<WinnerHistory> history(int resultId) async =>
      WinnerHistory(await _map('GET', '/biddee/admin/winners/$resultId/history', null));

  /// เบอร์เต็มของผู้ชนะ (`POST .../reveal-phone` · เซิร์ฟเวอร์ลง audit) · แสดงแล้วไม่เก็บไว้ในเครื่อง
  static Future<String> revealPhone(int resultId) async =>
      '${(await _map('POST', '/biddee/admin/winners/$resultId/reveal-phone', null))['phone'] ?? ''}';

  static Future<Map<String, dynamic>> _map(String method, String path, Map<String, Object?>? body) async {
    final data = await CmApi.call(method, path, body: body);
    return data is Map ? Map<String, dynamic>.from(data) : <String, dynamic>{};
  }

  /// ประมูลที่ฉันชนะ (แท็บ "ชนะ" ของประมูลของฉัน) จาก `GET /biddee/me/bids` แถวที่ `my.won` = true
  /// แทน `get_all_winners&winner_bidder_id` ของ ERP เดิม · ช่องเดิมของ get_all_winners ให้ `toWinners` ใช้ต่อได้
  /// AS03 ผู้จองทุกคนได้ตามที่จอง: ยอดเป็นยอดจองรวม จำนวนเป็นจำนวนที่จอง
  static Future<List<Map<String, dynamic>>> myWins() async {
    final prefs = await SharedPreferences.getInstance();
    final myId = prefs.getString('id') ?? '';
    final myPhone = prefs.getString('phone_number') ?? '';
    final rows = await AuctionCm.myBids();
    return [
      for (final r in rows.where((r) => r['won'] == true))
        {
          'id': r['quotation_more_information_id'],
          'quotation_more_information_id': r['quotation_more_information_id'],
          'quotation_sequence': r['quotation_more_information_id'],
          'quotation_id': r['quotation_id'],
          'quotation_type_code': r['quotation_type_code'],
          'short_text': r['short_text'],
          'quotation_description': r['description'],
          'quotation_image': r['quotation_image'],
          'quantity': '${r['quantity_requested'] ?? 1}',
          'status': 'announced',
          'winner_bidder_id': myId,
          'winner_bidder_name': myPhone,
          'winning_amount': r['quotation_type_code'] == 'AS03' ? r['total_amount'] : r['bid_amount'],
          'auction_end_date': _local(r['auction_end_date']),
          'auction_end_time': _local(r['auction_end_date']),
          // AS03 ไม่มีแถวผลของฉันเสมอ ใช้เวลาปิดแทน
          'winner_announced_time': _local(r['announced_at'] ?? r['auction_end_date']),
        },
    ];
  }

  /// ผลประมูลหนึ่งรายการ (`GET /biddee/auctions/{id}/result`) แทน `get_winner` เดิม
  /// คืนรูปเดิม `{status, data: {winner_firstname, winner_lastname, winner_phone}}` · ชื่อผู้ชนะถูกปิดบังจากเซิร์ฟเวอร์ · ยังไม่ประกาศ data = null
  static Future<Map<String, dynamic>> result(String auctionId) async =>
      resultToLegacy(await CmApi.call('GET', '/biddee/auctions/$auctionId/result'));

  /// แปลงผลจาก cm-api เป็นรูปเดิมของ `get_winner`
  ///
  /// AS03 (cm-api เปลี่ยน 5 ธ.ค. 2026): ผู้จองทุกคนได้ตามที่จอง winner = การจองของฉัน
  /// `{is_me: true, name, amount (ราคาต่อชิ้น), quantity, total_amount, announced_at}` หรือ null (ไม่ได้จอง)
  /// + `reservations {total_quantity, reserver_count, mine}` → เติมช่อง `my_quantity` `my_total_amount` `unit_price`
  /// `total_reserved_quantity` `reserver_count` (ยอดที่แสดงเป็นยอดรวมของฉัน ไม่ใช่ราคาต่อชิ้น)
  static Map<String, dynamic> resultToLegacy(Object? data) {
    final m = data is Map ? Map<String, dynamic>.from(data) : const <String, dynamic>{};
    final w = m['winner'] is Map ? Map<String, dynamic>.from(m['winner'] as Map) : null;
    final r = m['reservations'] is Map ? Map<String, dynamic>.from(m['reservations'] as Map) : null;
    final mine = r != null && r['mine'] is Map ? Map<String, dynamic>.from(r['mine'] as Map) : null;
    // AS03: มี reservations เสมอ (รูปใหม่) หรือ winner มีจำนวนที่จอง
    final as03 = r != null || (w != null && w.containsKey('quantity'));
    final myQty = w?['quantity'] ?? mine?['quantity'];
    final myTotal = w?['total_amount'] ?? mine?['total_amount'];
    return {
      'status': 'success',
      'data': w == null
          ? null
          : {
              'winner_firstname': w['is_me'] == true ? 'คุณ' : '${w['name'] ?? ''}',
              'winner_lastname': '',
              'winner_phone': '',
              'winning_amount': as03 && myTotal != null ? myTotal : w['amount'],
              'winner_announced_time': _local(w['announced_at']),
              if (as03) ...{
                'quotation_type_code': 'AS03',
                'unit_price': w['amount'],
                'my_quantity': myQty,
                'my_total_amount': myTotal,
                if (r != null) 'total_reserved_quantity': r['total_quantity'],
                if (r != null) 'reserver_count': r['reserver_count'],
              },
            },
    };
  }

  /// แถว cm-api → ช่องเดิม · เวลาเป็นเวลาเครื่อง `yyyy-MM-dd HH:mm:ss` (หน้าจอ parse แบบไม่มีเขตเวลา)
  static Map<String, dynamic> legacyRow(Map<String, dynamic> a) {
    final w = a['winner'] is Map ? Map<String, dynamic>.from(a['winner'] as Map) : null;
    final q = a['quantity'] is Map ? Map<String, dynamic>.from(a['quantity'] as Map) : null;
    final images = a['images'] is List ? (a['images'] as List).map((e) => '$e').toList() : <String>[];
    final ends = _local(a['ends_at']);
    final id = '${a['id'] ?? ''}';
    final row = <String, dynamic>{
      'id': id,
      'quotation_more_information_id': id,
      'quotation_sequence': id,
      'quotation_id': '${a['product_id'] ?? ''}',
      'quotation_type_code': a['type'] ?? '',
      'short_text': a['title'] ?? '',
      'quotation_description': a['description'] ?? '',
      'quotation_image': images, // URL เต็ม
      // AS03 แสดงจำนวนที่จองรวม · AS01/AS02 ชิ้นเดียว
      'quantity': '${q != null ? (q['reserved'] ?? 0) : 1}',
      'item_number': '',
      'auction_end_date': ends,
      'auction_end_time': ends,
      'total_bids': a['bid_count'] ?? 0,
      'number_bidders': a['bidder_count'] ?? 0,
    };
    if (w != null) {
      final name = '${w['name'] ?? ''}'.trim();
      final phone = '${w['phone'] ?? ''}'.trim();
      final status = '${w['status'] ?? 'announced'}';
      row.addAll({
        'status': status == 'cancelled' ? 'cancelled' : 'announced',
        // ผล 1 แถวของ cm-api: ใช้ยกเลิกผล · เลขเอกสาร ERP (null = ERP ยังไม่ออก) · ที่อยู่จัดรูปแบบจากเซิร์ฟเวอร์แล้ว
        'result_id': w['result_id'],
        'result_status': status,
        'erp_po_ref': w['erp_po_ref'] ?? '',
        'cancelled_at': _local(w['cancelled_at']),
        'cancel_reason': w['cancel_reason'] ?? '',
        // ยกเลิกแบบย้อนได้ (cm-api 8 ธ.ค. 2026): ปุ่มที่แสดงตาม actions · เวอร์ชันผล · ผลที่แทน/ถูกแทน
        'result_version': w['version'],
        'replaces_result_id': w['replaces_result_id'],
        'superseded_by_result_id': w['superseded_by_result_id'],
        if (w['actions'] is Map) 'result_actions': Map<String, dynamic>.from(w['actions'] as Map),
        // เบอร์ปิดบัง (cm-api 8 ธ.ค. 2026) · กดดูเบอร์เต็มที่ reveal-phone
        'winner_phone_masked': w['phone_masked'] ?? '',
        'can_reveal_phone': w['can_reveal_phone'] == true,
        'winner_bidder_id': '${w['customer_id'] ?? ''}',
        // ไม่มีชื่อในโปรไฟล์ แสดงเบอร์ (ตั้งแต่ 8 ธ.ค. 2026 เซิร์ฟเวอร์ส่งเบอร์แบบปิดบังมา)
        'winner_bidder_name': name.isNotEmpty ? name : phone,
        'winner_name': name.isNotEmpty ? name : 'ไม่ระบุ',
        'winner_firstname': name,
        'winner_lastname': '',
        'winner_phone': phone,
        'winner_email': w['email'] ?? '',
        'winner_address': w['address'] ?? '',
        'winning_amount': w['amount'] ?? 0,
        'winning_bid_id': w['bid_id'] ?? '',
        'winner_announced_time': _local(w['announced_at']),
      });
    }
    return row;
  }

  static String _local(Object? iso) {
    final d = DateTime.tryParse('${iso ?? ''}');
    return d == null ? '' : DateFormat('yyyy-MM-dd HH:mm:ss').format(d.toLocal());
  }
}

/// ปุ่มที่ทำได้กับผลประมูล 1 แถว (`actions` จากเซิร์ฟเวอร์ · ใช้ซ่อน/แสดงปุ่ม)
class WinnerActions {
  WinnerActions(Map<String, dynamic>? json)
      : canCancel = json?['can_cancel'] == true,
        canRestore = json?['can_restore'] == true,
        canAnnounceNext = json?['can_announce_next'] == true,
        nextDisabledReason = '${json?['next_disabled_reason'] ?? ''}',
        nextCandidate =
            json?['next_candidate'] is Map ? Map<String, dynamic>.from(json!['next_candidate'] as Map) : null,
        known = json != null;

  final bool canCancel;
  final bool canRestore;
  final bool canAnnounceNext;

  /// เหตุผลที่ประกาศผู้เสนอถัดไปไม่ได้ (เช่น AS03) · '' = ไม่มี
  final String nextDisabledReason;

  /// ผู้เสนอถัดไปที่จะได้เป็นผู้ชนะ `{customer_id, bid_id, amount}` · null = ไม่มี
  final Map<String, dynamic>? nextCandidate;

  /// เซิร์ฟเวอร์ส่ง actions มาไหม (รุ่นก่อน 8 ธ.ค. ไม่มี → ใช้สถานะตัดสินปุ่มยกเลิกแบบเดิม)
  final bool known;
}

/// ผลประมูล 1 แถว (คำตอบของ cancel / restore / next และ `history.result`)
class WinnerResult {
  WinnerResult(this.json) : actions = WinnerActions(json['actions'] is Map ? Map<String, dynamic>.from(json['actions'] as Map) : null);

  final Map<String, dynamic> json;
  final WinnerActions actions;

  int? get resultId => _int(json['result_id']);
  int? get auctionId => _int(json['auction_id']);
  String get status => '${json['status'] ?? ''}';
  int get version => _int(json['version']) ?? 0;
  int? get customerId => _int(json['customer_id']);
  double get amount => double.tryParse('${json['amount'] ?? ''}') ?? 0;
  DateTime? get announcedAt => DateTime.tryParse('${json['announced_at'] ?? ''}')?.toLocal();
  DateTime? get cancelledAt => DateTime.tryParse('${json['cancelled_at'] ?? ''}')?.toLocal();
  String get cancelReason => '${json['cancel_reason'] ?? ''}';
  int? get replacesResultId => _int(json['replaces_result_id']);
  int? get supersededByResultId => _int(json['superseded_by_result_id']);

  static const statusLabels = {'announced': 'ประกาศแล้ว', 'cancelled': 'ยกเลิกแล้ว'};
  String get statusLabel => statusLabels[status] ?? status;
}

/// เหตุการณ์ 1 รายการในประวัติผลประมูล
class WinnerEvent {
  WinnerEvent(this.json);

  final Map<String, dynamic> json;

  int? get resultId => _int(json['result_id']);

  /// `cancelled` | `restored` | `next_announced`
  String get event => '${json['event'] ?? ''}';
  int get version => _int(json['version']) ?? 0;
  String get reason => '${json['reason'] ?? ''}';
  DateTime? get createdAt => DateTime.tryParse('${json['created_at'] ?? ''}')?.toLocal();
  Map<String, dynamic> get actor => json['actor'] is Map ? Map<String, dynamic>.from(json['actor'] as Map) : const {};
  Map<String, dynamic> get meta => json['meta'] is Map ? Map<String, dynamic>.from(json['meta'] as Map) : const {};

  /// ชื่อผู้ทำ (แอดมินหลังบ้าน/บัญชีแอดมินในแอป) · ไม่มีชื่อใช้เลขสมาชิก
  String get actorName {
    final name = '${actor['name'] ?? ''}'.trim();
    if (name.isNotEmpty) return name;
    final no = actor['customer_id'];
    return no != null ? 'สมาชิก #$no' : 'ระบบ';
  }

  static const labels = {'cancelled': 'ยกเลิกผล', 'restored': 'คืนผล', 'next_announced': 'ประกาศผู้เสนอถัดไป'};
  String get label => labels[event] ?? event;

  /// สรุปคูปองที่คืน/หักกลับ/ข้าม จาก meta (ไม่มีคืน '')
  String get couponNote {
    int count(String key) => meta[key] is List ? (meta[key] as List).length : (_int(meta[key]) ?? 0);
    final parts = [
      if (count('returned_coupons') > 0) 'คืนคูปอง ${count('returned_coupons')} ใบ',
      if (count('reapplied_coupons') > 0) 'หักคูปองกลับ ${count('reapplied_coupons')} ใบ',
      if (count('skipped_coupons') > 0) 'ข้ามคูปอง ${count('skipped_coupons')} ใบ (ใช้/หมดอายุ/ยกเลิกแล้ว)',
    ];
    return parts.join(' · ');
  }
}

/// ประวัติของประมูล 1 รายการ (`GET /biddee/admin/winners/{result_id}/history`)
class WinnerHistory {
  WinnerHistory(Map<String, dynamic> json)
      : auctionId = _int(json['auction_id']),
        result = json['result'] is Map ? WinnerResult(Map<String, dynamic>.from(json['result'] as Map)) : null,
        results = [
          for (final r in (json['results'] is List ? json['results'] as List : const []))
            if (r is Map) WinnerResult(Map<String, dynamic>.from(r)),
        ],
        events = [
          for (final e in (json['events'] is List ? json['events'] as List : const []))
            if (e is Map) WinnerEvent(Map<String, dynamic>.from(e)),
        ];

  final int? auctionId;
  final WinnerResult? result;
  final List<WinnerResult> results;

  /// ใหม่สุดก่อน
  final List<WinnerEvent> events;
}

int? _int(Object? v) => v is num ? v.toInt() : int.tryParse('${v ?? ''}');
