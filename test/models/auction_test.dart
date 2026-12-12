// T5: model ประมูล · ข้อมูลจาก ERP และ cm-api ต้องได้ค่าเดียวกัน · toMap() ต้องได้ค่าเดิมทุกช่อง
import 'package:e_auction/core/server_clock.dart';
import 'package:e_auction/models/auction.dart';
import 'package:e_auction/services/auction_cm.dart';
import 'package:e_auction/services/product_service.dart';
import 'package:flutter_test/flutter_test.dart';

/// แถวดิบจาก ERP (list_quotation_type_auction_price) ตัวเลขมาเป็นข้อความ
Map<String, dynamic> _erpRow() => {
      'quotation_id': '600',
      'quotation_more_information_id': '410',
      'quotation_type_code': 'AS01',
      'quotation_type_description': '',
      'short_text': 'นาฬิกา',
      'description': 'สภาพดี',
      'purchase_message': 'สภาพดี',
      'item_note': 'ส่งฟรี',
      'auction_start_date': '2026-11-22T10:00:00+07:00',
      'auction_end_date': '2026-11-23T10:00:00+07:00',
      'quotation_image': '["https://cm.test/u/a.jpg"]',
      'star_price': '900',
      'current_price': '1000',
      'minimum_increase': '50',
      'number_bidders': 2,
      'quantity': '1',
      'current_quantity_sold': 0,
      'max_quantity_available': 0,
    };

/// ประมูลเดียวกันจาก cm-api (/biddee/auctions)
Map<String, dynamic> _cmAuction() => {
      'id': 410, 'product_id': 600, 'type': 'AS01', 'title': 'นาฬิกา', 'description': 'สภาพดี', 'notes': 'ส่งฟรี',
      'images': ['https://cm.test/u/a.jpg'], 'state': 'live',
      'starts_at': '2026-11-22T10:00:00+07:00', 'ends_at': '2026-11-23T10:00:00+07:00',
      'start_price': 900, 'current_price': 1000, 'step': 50, 'bid_count': 2, 'bidder_count': 2,
      'quantity': null, 'seller_customer_id': 17,
    };

void main() {
  final svc = ProductService(baseUrl: 'http://erp.test');
  final during = DateTime.parse('2026-11-22T12:00:00+07:00');

  tearDown(() => ServerClock.offset = Duration.zero);

  test('ERP: ตัวเลขที่มาเป็นข้อความแปลงเป็น int ได้ถูก', () {
    final a = svc.toAuction(_erpRow());
    expect(a.id, '410');
    expect(a.title, 'นาฬิกา');
    expect(a.type, AuctionType.priceUp);
    expect(a.currentPrice, 1000);
    expect(a.startingPrice, 900);
    expect(a.minimumIncrease, 50);
    expect(a.bidCount, 2);
    expect(a.images, ['https://cm.test/u/a.jpg']);
    expect(a.image, 'https://cm.test/u/a.jpg');
    expect(a.statusAt(during), AuctionStatus.live);
  });

  test('ERP กับ cm-api ได้ค่าเดียวกันทุกช่องที่หน้าจอใช้', () {
    final erp = svc.toAuction(_erpRow());
    final cm = svc.toAuction(AuctionCm.quotation(_cmAuction()));
    String dump(Auction a) => [
          a.id, a.title, a.description, a.itemNote, a.typeCode, a.currentPrice, a.startingPrice,
          a.minimumIncrease, a.bidCount, a.images, a.startAt, a.endAt, a.statusAt(during), a.quantity,
        ].join('|');
    expect(dump(cm), dump(erp));
  });

  test('toMap() ได้ Map เดิมทุกช่อง หน้าที่ยังไม่ย้ายใช้ต่อได้', () {
    final map = svc.convertToAppFormat(_erpRow());
    final a = Auction.fromApp(map);
    expect(a.toMap(), map);
    // แก้ Map ที่ได้คืนไม่กระทบ model
    a.toMap()['title'] = 'อื่น';
    expect(a.title, 'นาฬิกา');
  });

  test('ประเภท AS01 AS02 AS03 และรหัสแปลกเป็น unknown', () {
    expect(AuctionType.fromCode('AS01'), AuctionType.priceUp);
    expect(AuctionType.fromCode('as02'), AuctionType.priceDown);
    expect(AuctionType.fromCode(' AS03 '), AuctionType.quantity);
    expect(AuctionType.fromCode('X'), AuctionType.unknown);
    expect(AuctionType.fromCode(null), AuctionType.unknown);
  });

  test('สถานะตามเวลา: ยังไม่เริ่ม / กำลังประมูล / ปิดแล้ว / ไม่รู้เวลา', () {
    final a = svc.toAuction(_erpRow());
    expect(a.statusAt(DateTime.parse('2026-11-22T09:00:00+07:00')), AuctionStatus.upcoming);
    expect(a.statusAt(during), AuctionStatus.live);
    expect(a.statusAt(DateTime.parse('2026-11-23T11:00:00+07:00')), AuctionStatus.ended);
    expect(Auction.fromApp({'id': '1'}).status, AuctionStatus.unknown);
  });

  test('สถานะใช้เวลาเซิร์ฟเวอร์ ไม่ใช่นาฬิกาเครื่อง', () {
    final a = Auction.fromApp({
      'id': '1',
      'auction_start_date': DateTime.now().subtract(const Duration(hours: 1)).toIso8601String(),
      'auction_end_date': DateTime.now().add(const Duration(hours: 1)).toIso8601String(),
    });
    expect(a.status, AuctionStatus.live);
    ServerClock.offset = const Duration(hours: 2); // นาฬิกาเครื่องช้าไป 2 ชม.
    expect(a.status, AuctionStatus.ended);
  });

  test('เวลาที่เหลือ: ปิดแล้วเป็นศูนย์ ไม่ติดลบ', () {
    final a = svc.toAuction(_erpRow());
    expect(a.remainingAt(during), const Duration(hours: 22));
    expect(a.remainingAt(DateTime.parse('2026-11-24T00:00:00+07:00')), Duration.zero);
  });

  test('AS03: จำนวนที่จองได้ไม่ติดลบ', () {
    final a = svc.toAuction(AuctionCm.quotation({
      ..._cmAuction(),
      'type': 'AS03',
      'quantity': {'total': 10, 'reserved': 7},
    }));
    expect(a.type, AuctionType.quantity);
    expect(a.quantityMax, 10);
    expect(a.quantitySold, 7);
    expect(a.quantityLeft, 3);
    expect(Auction.fromApp({'max_quantity_available': 2, 'current_quantity_sold': 5}).quantityLeft, 0);
  });

  test('ไม่มีรูป ได้รูปแทน · ข้อมูลว่างไม่พัง', () {
    final a = Auction.fromApp(const {});
    expect(a.id, '');
    expect(a.currentPrice, 0);
    expect(a.image, 'assets/images/noimage.jpg');
    expect(a.images, ['assets/images/noimage.jpg']);
    expect(a.currency, 'THB');
    expect(a.remainingAt(), Duration.zero);
  });

  test('id เดียวกันถือเป็นรายการเดียวกัน', () {
    expect(Auction.fromApp({'id': '9', 'title': 'ก'}), Auction.fromApp({'id': '9', 'title': 'ข'}));
    expect(Auction.fromApp({'id': ''}) == Auction.fromApp({'id': ''}), isFalse);
  });

  test('หน้าแรกใช้: เลยเวลาปิด และ AS03 จองครบ', () {
    final a = svc.toAuction(_erpRow());
    expect(a.hasEndedAt(during), isFalse);
    expect(a.hasEndedAt(DateTime.parse('2026-11-23T10:00:01+07:00')), isTrue);
    expect(Auction.fromApp(const {}).hasEndedAt(), isFalse);
    expect(Auction.fromApp({'max_quantity_available': 5, 'current_quantity_sold': 5}).isQuantityFull, isTrue);
    expect(Auction.fromApp({'max_quantity_available': 5, 'current_quantity_sold': 4}).isQuantityFull, isFalse);
    expect(Auction.fromApp({'max_quantity_available': 0, 'current_quantity_sold': 0}).isQuantityFull, isFalse);
  });

  test('หน้ารายละเอียดใช้: รหัส API · ชื่อจาก short_text · คะแนนผู้ขาย', () {
    expect(Auction.fromApp({'id': '7', 'quotation_more_information_id': '410'}).infoId, '410');
    expect(Auction.fromApp({'id': '7'}).infoId, '7');
    expect(Auction.fromApp({'short_text': 'พัดลม'}).title, 'พัดลม');
    expect(Auction.fromApp({'title': 'ทีวี', 'short_text': 'พัดลม'}).title, 'ทีวี');
    expect(Auction.fromApp({'sellerRating': '4.8'}).sellerRating, '4.8');
    expect(Auction.fromApp({'quotation_type_code': 'AS02'}).type, AuctionType.priceDown);
  });

  test('การ์ดหน้าแรกนับจำนวนครั้งที่เสนอราคา (totalBids) ไม่มีข้อมูลใช้จำนวนผู้ประมูลแบบเดิม', () {
    expect(Auction.fromApp({'id': '1', 'bidCount': 1, 'totalBids': 6}).totalBids, 6);
    expect(Auction.fromApp({'id': '1', 'bidCount': 2}).totalBids, 2);
  });
}
