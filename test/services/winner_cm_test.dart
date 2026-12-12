import 'package:e_auction/models/winner.dart';
import 'package:e_auction/services/winner_cm.dart';
import 'package:e_auction/services/winner_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/intl.dart';

void main() {
  final ends = DateTime.utc(2026, 11, 29, 3);
  final local = DateFormat('yyyy-MM-dd HH:mm:ss').format(ends.toLocal());

  test('แถวผู้ชนะจาก cm-api → ช่องเดิม เวลาเป็นเวลาเครื่อง', () {
    final row = WinnerCm.legacyRow({
      'id': 416, 'product_id': 564, 'type': 'AS01', 'title': 'นาฬิกา', 'images': ['http://x/a.jpg'],
      'ends_at': ends.toIso8601String(), 'bid_count': 4, 'bidder_count': 1, 'quantity': null,
      'winner': {'customer_id': 1794, 'name': null, 'phone': '0812223333', 'amount': 1300, 'bid_id': 9, 'announced_at': ends.toIso8601String()},
    });
    expect(row['quotation_more_information_id'], '416');
    expect(row['quotation_id'], '564');
    expect(row['quantity'], '1');
    expect(row['auction_end_date'], local);
    expect(row['winner_announced_time'], local);
    // ไม่มีชื่อในโปรไฟล์: การ์ดแสดงเบอร์ ป๊อปอัปบอกไม่ระบุชื่อ
    expect(row['winner_bidder_name'], '0812223333');
    expect(row['winner_name'], 'ไม่ระบุ');

    final app = WinnerService.convertWinnersToAppFormat([row]).single;
    expect(app['winnerPhone'], '0812223333');
    expect(app['finalPrice'], 1300);
    expect(app['winnerName'], 'ไม่ระบุ');
  });

  test('ยกเลิกแบบย้อนได้: แถวมี version/actions/ผลที่แทน → ช่องของหน้าแอดมิน · WinnerActions/WinnerHistory อ่านได้', () {
    final row = WinnerCm.legacyRow({
      'id': 7, 'type': 'AS01', 'title': 'x',
      'winner': {
        'customer_id': 1, 'result_id': 31, 'status': 'cancelled', 'version': 2, 'replaces_result_id': 30,
        'superseded_by_result_id': null, 'phone': '******5678', 'phone_masked': '******5678', 'can_reveal_phone': true,
        'actions': {'can_cancel': false, 'can_restore': true, 'can_announce_next': true, 'next_candidate': {'customer_id': 2, 'amount': '1200.00'}},
      },
    });
    final app = WinnerService.convertWinnersToAppFormat([row]).single;
    expect(app['resultVersion'], 2);
    expect(app['replacesResultId'], 30);
    expect(app['supersededByResultId'], isNull);
    expect(app['winnerPhoneMasked'], '******5678');
    expect(app['canRevealPhone'], isTrue);
    final actions = WinnerActions(Map<String, dynamic>.from(app['resultActions'] as Map));
    expect(actions.known, isTrue);
    expect(actions.canRestore, isTrue);
    expect(actions.canCancel, isFalse);
    expect(actions.nextCandidate!['customer_id'], 2);
    expect(WinnerActions(null).known, isFalse);

    final h = WinnerHistory({
      'auction_id': 7,
      'result': {'result_id': 31, 'status': 'cancelled', 'version': 2, 'amount': '1300.00', 'actions': {'can_restore': true}},
      'results': [{'result_id': 31}],
      'events': [
        {'event': 'restored', 'version': 3, 'actor': {'type': 'account', 'customer_id': 4152, 'name': null}, 'meta': {'reapplied_coupons': [1], 'skipped_coupons': [{'redemption_id': 2, 'reason': 'used'}]}},
        {'event': 'cancelled', 'version': 2, 'actor': {'type': 'admin', 'name': 'หลังบ้าน'}, 'reason': 'ติดต่อไม่ได้', 'meta': {}},
      ],
    });
    expect(h.result!.amount, 1300);
    expect(h.result!.statusLabel, 'ยกเลิกแล้ว');
    expect(h.result!.actions.canRestore, isTrue);
    expect(h.events.first.label, 'คืนผล');
    expect(h.events.first.actorName, 'สมาชิก #4152');
    expect(h.events.first.couponNote, 'หักคูปองกลับ 1 ใบ · ข้ามคูปอง 1 ใบ (ใช้/หมดอายุ/ยกเลิกแล้ว)');
    expect(h.events.last.actorName, 'หลังบ้าน');
  });

  test('ประมูลรอปิด (winner null) ไม่มีช่องผู้ชนะ · AS03 จำนวนเป็นยอดจองรวม', () {
    final row = WinnerCm.legacyRow({'id': 418, 'product_id': 566, 'type': 'AS03', 'title': 'x', 'quantity': {'total': 10, 'reserved': 5, 'remaining': 5}, 'winner': null});
    expect(row.containsKey('status'), isFalse);
    expect(row['quantity'], '5');
  });

  test('ทางเดิม: แถวจาก get_all_winners ไม่มี winner_name → ไม่เติม winnerName (หน้าแอดมินแสดงเหมือนเดิม)', () {
    final app = WinnerService.convertWinnersToAppFormat([
      {'quotation_more_information_id': 1, 'winner_bidder_name': '0800000000', 'winning_amount': '100', 'status': 'announced'},
    ]).single;
    expect(app.containsKey('winnerName'), isFalse);
    expect(app['winnerBidderName'], '0800000000');
  });

  group('ผลประมูล /auctions/{id}/result (AS03 รูปใหม่ 5 ธ.ค. 2026)', () {
    test('AS03 ฉันจอง: ชื่อ "คุณ" ยอดรวมของฉัน จำนวน ราคาต่อชิ้น และยอดจองทั้งรอบ', () {
      final r = WinnerCm.resultToLegacy({
        'auction_id': 9, 'state': 'ended', 'announced': true,
        'winner': {'is_me': true, 'name': 'xxx-xxx-1234', 'amount': 50, 'quantity': 3, 'total_amount': 150, 'announced_at': ends.toIso8601String()},
        'reservations': {'total_quantity': 10, 'reserver_count': 4, 'mine': {'quantity': 3, 'total_amount': 150}},
      });
      final d = r['data'] as Map<String, dynamic>;
      expect(d['winner_firstname'], 'คุณ');
      expect(d['winning_amount'], 150);
      expect(d['quotation_type_code'], 'AS03');
      expect(d['unit_price'], 50);
      expect(d['my_quantity'], 3);
      expect(d['my_total_amount'], 150);
      expect(d['total_reserved_quantity'], 10);
      expect(d['reserver_count'], 4);
      expect(d['winner_announced_time'], local);
    });

    test('AS03 ไม่ได้จอง (winner null) → data null ไม่เห็นชื่อผู้จองรายแรก', () {
      final r = WinnerCm.resultToLegacy({
        'auction_id': 9, 'announced': true, 'winner': null,
        'reservations': {'total_quantity': 10, 'reserver_count': 4, 'mine': null},
      });
      expect(r['status'], 'success');
      expect(r['data'], isNull);
    });

    test('AS01 รูปเดิมไม่เติมช่อง AS03', () {
      final d = WinnerCm.resultToLegacy({
        'announced': true, 'winner': {'is_me': false, 'name': 'xxx-xxx-1234', 'amount': 1300, 'announced_at': ends.toIso8601String()},
      })['data'] as Map<String, dynamic>;
      expect(d['winner_firstname'], 'xxx-xxx-1234');
      expect(d['winning_amount'], 1300);
      expect(d.containsKey('my_quantity'), isFalse);
    });

    test('applyResult: AS03 เติมยอดรวมเป็นราคาที่แสดง · ชื่อที่กรอกในฟอร์มมาก่อน', () {
      final result = WinnerCm.resultToLegacy({
        'winner': {'is_me': true, 'amount': 50, 'quantity': 3, 'total_amount': 150, 'announced_at': ends.toIso8601String()},
        'reservations': {'total_quantity': 10, 'reserver_count': 4, 'mine': {'quantity': 3, 'total_amount': 150}},
      });
      final out = WinnerService.applyResult({'title': 'x', 'finalPrice': 50, 'quotation_type_code': 'AS03'}, result,
          savedName: {'winner_firstname': 'สมชาย', 'winner_lastname': 'ใจดี', 'winner_phone': '0811111111'});
      expect(out['winner_firstname'], 'สมชาย');
      expect(out['finalPrice'], 150);
      final w = Winner.fromApp(out);
      expect(w.isAs03, isTrue);
      expect(w.myQuantity, 3);
      expect(w.myTotalAmount, 150);
      expect(w.totalReservedQuantity, 10);
    });

    test('applyResult ทางเดิม (get_winner ของ ERP) ใช้ชื่อจากผล ข้อมูลอื่นคงเดิม', () {
      final out = WinnerService.applyResult({'title': 'x', 'finalPrice': 100}, {
        'status': 'success',
        'data': {'winner_firstname': 'ก', 'winner_lastname': 'ข', 'winner_phone': '0800000000'},
      });
      expect(out['winner_firstname'], 'ก');
      expect(out['winner_phone'], '0800000000');
      expect(out['finalPrice'], 100);
      expect(Winner.fromApp(out).isAs03, isFalse);
    });

    test('แท็บชนะ AS03: จำนวนที่จองไปที่ reservedQuantity → myQuantity', () {
      final app = WinnerService.convertWinnersToAppFormat([
        {'quotation_more_information_id': 9, 'quotation_type_code': 'AS03', 'quantity': '3', 'winning_amount': 150},
      ]).single;
      expect(app['quotationTypeCode'], 'AS03');
      expect(Winner.fromApp(app).myQuantity, 3);
    });
  });
}
