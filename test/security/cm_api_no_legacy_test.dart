// กันถอยหลัง (แยกขาด 30 พ.ย. 2026): เมื่อแอปใช้ cm-api ต้องไม่เรียก ERP / HR-API เดิมเลย
// - LegacyGuard หยุดคำขอไปโดเมนเดิมที่ไม่ใช่ cm-api (รูปยังโหลดได้) · ทางเดิมไม่มีผล
// - ไล่เรียก service ทุกตัวที่หน้าจอใช้บนทาง cm-api แล้วตรวจว่าทุกคำขอไปที่ cm-api เท่านั้น
import 'dart:convert';
import 'dart:io';

import 'package:e_auction/core/api_client.dart';
import 'package:e_auction/core/app_error.dart';
import 'package:e_auction/core/app_log.dart';
import 'package:e_auction/core/cm_api.dart';
import 'package:e_auction/core/legacy_guard.dart';
import 'package:e_auction/core/token_store.dart';
import 'package:e_auction/noti_ios/noti_ios.dart';
import 'package:e_auction/services/add_auction_service/add_auction_service.dart';
import 'package:e_auction/services/bid_service.dart';
import 'package:e_auction/services/chat_service.dart';
import 'package:e_auction/services/chat_unread_service.dart';
import 'package:e_auction/services/coupon_service.dart';
import 'package:e_auction/services/customer_stats_service.dart';
import 'package:e_auction/services/my_products_service.dart';
import 'package:e_auction/services/product_approval_service.dart';
import 'package:e_auction/services/product_service.dart';
import 'package:e_auction/services/profile_service.dart';
import 'package:e_auction/services/seller_phone_resolver.dart';
import 'package:e_auction/services/service_job_store.dart';
import 'package:e_auction/services/technician_contact_store.dart';
import 'package:e_auction/services/technician_profile_store.dart';
import 'package:e_auction/services/user_bid_history_service.dart';
import 'package:e_auction/services/winner_service.dart';
import 'package:e_auction/views/config/config_prod.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _base = 'https://www.cm-mecustomers.com/cm-api/api/v1';

/// ประมูลตัวอย่างรูปแบบ cm-api
Map<String, dynamic> _auction(int id, {String type = 'AS01', String state = 'ended'}) => {
      'id': id,
      'product_id': id + 1000,
      'type': type,
      'title': 'สินค้า $id',
      'description': 'รายละเอียด',
      'images': ['$_base/biddee/images/auctions/a.jpg'],
      'state': state,
      'starts_at': '2026-11-01T10:00:00+07:00',
      'ends_at': '2026-11-02T10:00:00+07:00',
      'start_price': 100,
      'current_price': 150,
      'step': 10,
      'bid_count': 2,
      'bidder_count': 2,
      'seller_customer_id': 1794,
    };

/// คำตอบของ cm-api ตาม path (ที่ไม่รู้จักตอบรายการว่าง)
Object? _data(String path) {
  final p = path.replaceFirst('/cm-api/api/v1', '');
  if (p == '/biddee/me/bids') {
    return [
      {
        ..._auction(7),
        'my': {'bid_count': 2, 'best_bid': 150, 'reserved_quantity': 1, 'total_amount': 150, 'last_bid_at': '2026-11-02T09:00:00+07:00', 'is_leading': true, 'rank': 1, 'won': true, 'announced_at': '2026-11-02T10:01:00+07:00'},
      },
      {
        ..._auction(8, state: 'live'),
        'my': {'bid_count': 1, 'best_bid': 120, 'reserved_quantity': 1, 'total_amount': 120, 'last_bid_at': '2026-11-02T09:00:00+07:00', 'is_leading': false, 'rank': 3, 'won': false, 'announced_at': null},
      },
    ];
  }
  if (RegExp(r'^/biddee/auctions/\d+$').hasMatch(p)) return _auction(7);
  if (RegExp(r'^/biddee/auctions/\d+/result$').hasMatch(p)) {
    return {'auction_id': 7, 'state': 'ended', 'announced': true, 'winner': {'is_me': false, 'name': 'xxx-xxx-1234', 'amount': 150, 'announced_at': '2026-11-02T10:01:00+07:00'}};
  }
  if (p == '/biddee/admin/customer-stats') {
    return {'total': 3, 'today': 1, 'this_week': 1, 'this_month': 2, 'daily': [], 'recent': [], 'last_updated': '2026-11-30T10:00:00+07:00'};
  }
  if (p == '/biddee/me') return {'customer_id': 1794, 'phone': '0811111111', 'avatar_url': null};
  if (p == '/biddee/me/technician') return null;
  if (p == '/biddee/support/sessions') return {'id': 5};
  if (p == '/biddee/support/unread') return {'unread_count': 0};
  if (p == '/biddee/coupons' || p.startsWith('/biddee/coupons?')) return [];
  return [];
}

void main() {
  final calls = <Uri>[];
  final blocked = <String>[];
  final originalReporter = AppLog.errorReporter;

  setUp(() async {
    calls.clear();
    blocked.clear();
    SharedPreferences.setMockInitialValues({'id': '1794', 'phone_number': '0811111111', 'is_logged_in': true});
    CmApi.baseUrl = _base;
    TokenStore.instance = MemoryTokenStore('tok-1');
    AppLog.errorReporter = (error, stack, reason) {
      if (reason.contains('ระบบเดิม')) blocked.add(reason);
    };
    ApiClient.instance = ApiClient(
        client: MockClient((req) async {
      calls.add(req.url);
      return http.Response(jsonEncode({'ok': true, 'data': _data(req.url.path)}), 200,
          headers: {'content-type': 'application/json; charset=utf-8'});
    }));
  });

  tearDown(() {
    CmApi.baseUrl = const String.fromEnvironment('CM_API_BASE');
    ApiClient.instance = ApiClient();
    AppLog.errorReporter = originalReporter;
  });

  group('LegacyGuard', () {
    test('ทาง cm-api หยุดคำขอไป ERP / HR-API เดิม แต่ cm-api บนโดเมนเดียวกันและรูปผ่านได้', () {
      expect(LegacyGuard.blocks(Uri.parse('${Config.erpBaseUrl}/modules/sales/controllers/x.php?action=get_all_winners')), isTrue);
      expect(LegacyGuard.blocks(Uri.parse('${Config.apiUrlotpsever}api/chat/customer_stats.php')), isTrue);
      expect(LegacyGuard.blocks(Uri.parse('https://cm-mecustomers.com/cm-erp-prd/modules/x.php')), isTrue);
      expect(LegacyGuard.blocks(Uri.parse('$_base/biddee/me/bids')), isFalse);
      expect(LegacyGuard.blocks(Uri.parse('https://cm-mecustomers.com/erp-cloudmate/modules/sales/uploads/quotation/a.JPG')), isFalse);
      expect(LegacyGuard.blocks(Uri.parse('https://example.com/x.php')), isFalse);
    });

    test('ทางเดิม (ไม่มี CM_API_BASE) ไม่หยุดอะไร', () {
      CmApi.baseUrl = '';
      expect(LegacyGuard.blocks(Uri.parse('${Config.erpBaseUrl}/modules/sales/controllers/x.php')), isFalse);
    });

    test('คำขอที่ถูกหยุดโยน AppError ไม่ออกจากเครื่อง และรายงาน error', () async {
      await expectLater(ApiClient.instance.getJson('${Config.erpBaseUrl}/modules/sales/controllers/x.php'), throwsA(isA<AppError>()));
      expect(calls, isEmpty);
      expect(blocked, hasLength(1));
    });

    test('ทางเดิมยังเรียก ERP ได้ตามปกติ', () async {
      CmApi.baseUrl = '';
      await ApiClient.instance.getJson('${Config.erpBaseUrl}/modules/sales/controllers/x.php');
      expect(calls.single.host, 'www.cm-mecustomers.com');
      expect(blocked, isEmpty);
    });
  });

  test('ทุก service ที่หน้าจอใช้ ทาง cm-api เรียกเฉพาะ cm-api ไม่ย้อนไประบบเดิม', () async {
    final steps = <String, Future<Object?> Function()>{
      // ประมูล
      'รายการประมูล': () => ProductService(baseUrl: Config.apiUrlAuction).getAllQuotations(),
      'ประมูล AS03': () => ProductService(baseUrl: Config.apiUrlAuction).getAllAuctionProducts(),
      'รายละเอียดประมูล': () => ProductService(baseUrl: Config.apiUrlAuction).getAuctionProductById('7'),
      'ราคาล่าสุด': () => const BidService().latest('7'),
      // ประมูลของฉัน
      'กำลังประมูล': () => UserBidHistoryService.getUserBidHistory('1794'),
      'อันดับ': () => UserBidHistoryService.getUserBidRanking('8'),
      'แท็บชนะ': () => WinnerService.getWinnersByUserId('1794'),
      'ผลประมูล (การ์ดชนะ)': () => WinnerService.getWinnerByAuctionId('7'),
      'กรอกข้อมูลผู้ชนะ': () => WinnerService.saveWinnerInfo({'customer_id': '1794', 'firstname': 'ก', 'lastname': 'ข', 'phone': '0811111111', 'addr': 'x', 'province_id': '1', 'district_id': '1', 'sub_district_id': '1', 'postal_code': '10000'}),
      // ลงขาย / สินค้าของฉัน
      'ประเภทประมูล': () => AddAuctionService.loadQuotationTypes(),
      'ลงขายซ้ำ': () => AddAuctionService.getUserPreviousAuctions(),
      'สินค้าของฉัน': () => MyProductsService.getMyProducts(),
      // แอดมิน
      'อนุมัติสินค้า': () => ProductApprovalService().getPendingProducts(),
      'ผู้ชนะ (แอดมิน)': () => WinnerService.getAllWinners(),
      'รอปิด (แอดมิน)': () => WinnerService.getEndedAuctionsWithoutWinner(),
      'ประกาศผล (แอดมิน)': () => WinnerService.triggerAnnounceWinner('7', '1794'),
      'สถิติผู้ใช้ (แอดมิน)': () => CustomerStatsService().getCustomerStats(),
      'แชทแอดมิน': () => ChatService.getAllSessions(),
      'เบอร์ผู้ขาย': () => SellerPhoneResolver().resolveMissing(const []),
      // แชท / คูปอง / โปรไฟล์
      'ห้องแชท': () => ChatService.createOrGetSession(customerId: 1794),
      'ข้อความแชท': () => ChatService.getMessages(sessionId: 5, customerId: 1794),
      'ยังไม่อ่าน': () => ChatUnreadService.getUnreadCount(),
      'คูปอง': () => CouponService.list(),
      'รูปโปรไฟล์': () => ProfileService.profilePictureUrl(),
      // ช่าง
      'รายชื่อช่าง': () => TechnicianProfileStore.loadAll(),
      'ประวัติช่างของฉัน': () => TechnicianProfileStore.loadByOwner('1794'),
      'รีวิวช่าง': () => TechnicianContactStore.reviewsFor('1794'),
      'ห้องคุยช่าง': () => TechnicianContactStore.threadsForTechnician('1794'),
      'งานจ้าง': () => ServiceJobStore.loadJobs(),
      // เบื้องหลัง
      'ประกาศผู้ชนะตามเวลา': () => announceWinnersAtScheduledTime(FlutterLocalNotificationsPlugin()),
      'ประกาศผู้ชนะเบื้องหลัง': () => triggerWinnerAnnouncementInBackground(),
      'แจ้งประมูลหมดเวลา': () => checkAndNotifyExpiredAuctions(FlutterLocalNotificationsPlugin()),
    };

    final errors = <String>[];
    for (final entry in steps.entries) {
      try {
        await entry.value();
      } catch (e) {
        // ข้อมูลตัวอย่างอาจไม่ครบทุกช่อง สนใจเฉพาะว่าคำขอไปที่ไหน · แต่ถ้าเป็นเพราะ guard หยุด ต้องล้ม
        errors.add('${entry.key}: $e');
      }
    }

    final legacy = calls.where((u) => !u.toString().startsWith(_base)).toList();
    expect(legacy, isEmpty, reason: 'คำขอที่ไม่ใช่ cm-api');
    expect(blocked, isEmpty, reason: 'ถูก LegacyGuard หยุด (ยังเรียกระบบเดิม) · error: $errors');
    expect(calls, isNotEmpty);
  });

  test('ตัวที่ย้ายรอบนี้ได้ข้อมูลจาก cm-api ถูกช่อง', () async {
    final wins = await WinnerService.getWinnersByUserId('1794');
    expect(wins['status'], 'success');
    final list = wins['data'] as List;
    expect(list, hasLength(1));
    expect(list.single['quotation_more_information_id'], '7');
    expect(list.single['winning_amount'], 150);
    expect(WinnerService.toWinners(list).single.id, '7');

    await UserBidHistoryService.getUserBidHistory('1794');
    expect(await UserBidHistoryService.getUserBidRanking('8'), [
      {'bidder_id': '1794', 'rank': '3'}
    ]);

    final result = await WinnerService.getWinnerByAuctionId('7');
    expect(result['data']['winner_firstname'], 'xxx-xxx-1234');

    final types = await AddAuctionService.loadQuotationTypes();
    expect(types.map((t) => t['code']), ['AS01', 'AS02', 'AS03']);

    final stats = await CustomerStatsService().getCustomerStats();
    expect(stats.data!.total, 3);
    expect(calls.map((u) => u.path.replaceFirst('/cm-api/api/v1', '')),
        containsAll(['/biddee/me/bids', '/biddee/auctions/7/result', '/biddee/admin/customer-stats']));
  });

  test('ไม่มีการเรียก http.get/post ตรงแบบขึ้นบรรทัดใหม่ (http\\n.post) นอก lib/core ที่หลุด guard', () {
    final bad = [
      for (final f in Directory('lib').listSync(recursive: true).whereType<File>())
        if (f.path.endsWith('.dart') &&
            !f.path.replaceAll('\\', '/').startsWith('lib/core/') &&
            RegExp(r'\bhttp\s*\.\s*(get|post|put|delete|patch)\s*\(').hasMatch(f.readAsStringSync()))
          f.path
    ];
    expect(bad, isEmpty);
  });
}
