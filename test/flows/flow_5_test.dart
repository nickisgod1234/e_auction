// flow test ขั้น 5: ประมูลลดจำนวน AS03 (ราคาเดียว จองตามจำนวน)
// รหัสกล่องตรงกับ flow ขั้น 5 ในแผนภาพ
// ERP ปลอม: รายการ (GET) · ประวัติผู้จอง (action=bid_history) · จอง (POST action=place_bid)

import 'dart:convert';

import 'package:e_auction/core/api_client.dart';
import 'package:e_auction/core/server_clock.dart';
import 'package:e_auction/core/token_store.dart';
import 'package:e_auction/main.dart';
import 'package:e_auction/views/first_page/auction_page/quantity_reduction_auction_detail_page.dart';
import 'package:e_auction/views/first_page/home_screen.dart';
import 'package:e_auction/views/first_page/widget_home_cm/current_auction_card.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fakes.dart';
import 'flow_harness.dart';

const _list = 'list_quotation_type_auction_price_controller.php';

String _at(Duration d) => DateTime.now().add(d).toIso8601String().substring(0, 19);

class _Erp {
  _Erp({int sold = 1, int max = 10}) {
    item = {
      'quotation_id': '201',
      'quotation_more_information_id': '201',
      'quotation_type_code': 'AS03',
      'short_text': 'กาแฟทดสอบ',
      'status': '1',
      'auction_start_date': _at(const Duration(hours: -1)),
      'auction_end_date': _at(const Duration(hours: 5)),
      'quotation_image': '',
      'current_price': 500,
      'star_price': 500,
      'quantity': max,
      'current_quantity_sold': sold,
      'max_quantity_available': max,
    };
  }

  late Map<String, Object> item;
  Object bookReply = 'auto';
  final calls = <String>[];
  final posts = <Map<String, dynamic>>[];

  int get listCalls => calls.where((c) => c.startsWith('GET') && c.contains(_list) && !c.contains('action=')).length;

  http.Client client() => MockClient((req) async {
        final url = req.url.toString();
        calls.add('${req.method} $url');
        Object body;
        if (url.contains('action=place_bid')) {
          posts.add(Map<String, dynamic>.from(jsonDecode(req.body) as Map));
          final q = (posts.last['quantity_requested'] as num).toInt();
          body = bookReply == 'auto'
              ? {
                  'status': 'success',
                  'data': {
                    'auction': {...item, 'current_quantity_sold': (item['current_quantity_sold'] as int) + q},
                  },
                }
              : bookReply;
        } else if (url.contains('action=bid_history')) {
          body = [];
        } else if (url.contains(_list) && url.contains('id=')) {
          body = item;
        } else if (url.contains(_list)) {
          body = [item];
        } else {
          body = [];
        }
        return http.Response.bytes(utf8.encode(jsonEncode(body)), 200,
            headers: {'content-type': 'application/json; charset=utf-8'});
      });

  Future<T> run<T>(Future<T> Function() body) => http.runWithClient(body, client);
}

Future<Map<String, dynamic>> _cardData(WidgetTester tester, _Erp erp) async {
  tester.view.physicalSize = const Size(1290, 2796);
  tester.view.devicePixelRatio = 3;
  addTearDown(tester.view.reset);
  ApiClient.instance = ApiClient(client: erp.client());
  await erp.run(() async {
    await tester.pumpWidget(MaterialApp(navigatorKey: navigatorKey, home: const HomeScreen()));
  });
  await settle(tester);
  return tester.widget<CurrentAuctionCard>(find.byType(CurrentAuctionCard).first).auction.toMap();
}

Future<void> _openDetail(WidgetTester tester, _Erp erp, Map<String, dynamic> data) async {
  await erp.run(() async {
    navigatorKey.currentState!
        .push(MaterialPageRoute(builder: (_) => QuantityReductionAuctionDetailPage(auctionData: data)));
    await settle(tester);
  });
}

Future<void> _tap(WidgetTester tester, _Erp erp, Finder f) async {
  await erp.run(() async {
    await tester.ensureVisible(f);
    await tester.pump();
    await tester.tap(f);
    await settle(tester);
  });
}

/// เปิดหน้าต่างจอง กรอกจำนวน แล้วกด จองเลย
Future<void> _book(WidgetTester tester, _Erp erp, String qty) async {
  if (find.byType(AlertDialog).evaluate().isEmpty) {
    await _tap(tester, erp, find.textContaining('เข้าร่วมการจอง'));
  }
  await tester.enterText(find.descendant(of: find.byType(AlertDialog), matching: find.byType(TextField)), qty);
  await tester.pump();
  await _tap(tester, erp, find.text('จองเลย'));
}

/// รอให้นับถอยหลังครบแล้วส่งคำขอจอง แล้วรอผลอีกนิด (ข้อความแจ้งอยู่บนจอ 4 วิ ต้องตรวจก่อนหาย)
Future<void> _waitForPost(WidgetTester tester, _Erp erp) async {
  await erp.run(() async {
    for (var i = 0; i < 20 && erp.posts.isEmpty; i++) {
      await tester.pump(const Duration(seconds: 1));
    }
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
  });
}

Future<void> _close(WidgetTester tester) async {
  await tester.pumpWidget(const SizedBox());
  await tester.pump(const Duration(seconds: 20));
}

void Function(FlutterErrorDetails)? _ignoreOverflow() {
  final original = FlutterError.onError;
  FlutterError.onError = (details) {
    if (details.exceptionAsString().contains('overflowed')) return;
    original?.call(details);
  };
  return original;
}

void main() {
  setUp(() {
    PackageInfo.setMockInitialValues(
      appName: 'e_auction',
      packageName: 'com.cloudmate.th.e_auction',
      version: '1.1.1',
      buildNumber: '24',
      buildSignature: '',
    );
    useFakePermission(AuthorizationStatus.authorized);
    TokenStore.instance = MemoryTokenStore();
  });

  tearDown(() {
    ApiClient.instance = ApiClient();
    ServerClock.offset = Duration.zero;
  });

  flowTest(5, 'P0', 'จอง 3 ชิ้น: กรอกผิด → กรอกใหม่ → นับถอยหลัง → ส่ง → สำเร็จ', (tester, path) async {
    final original = _ignoreOverflow();
    seedLoggedInUser({'id': '4321'});
    final erp = _Erp();
    final data = await _cardData(tester, erp);

    await path.step('A', 'แตะการ์ด AS03 เปิดหน้าประมูลลดจำนวน', () async {
      await _openDetail(tester, erp, data);
      expect(find.byType(QuantityReductionAuctionDetailPage), findsOneWidget);
    });
    await path.step('L', 'โหลดข้อมูลล่าสุดและประวัติผู้จอง', () async {
      expect(erp.calls.any((c) => c.contains('action=bid_history')), isTrue);
    });
    await path.step('R', 'แสดงจำนวนที่เหลือ', () async {
      expect(find.textContaining('เหลือ 9'), findsWidgets);
    });
    await path.step('E', 'ยังเปิดอยู่ ปุ่มจองกดได้', () async {
      expect(find.textContaining('เข้าร่วมการจอง'), findsOneWidget);
    });
    await path.step('BT', 'กดปุ่มเข้าร่วมการจอง เปิดหน้าต่างกรอกจำนวน', () async {
      await _tap(tester, erp, find.textContaining('เข้าร่วมการจอง'));
      expect(find.text('จองเลย'), findsOneWidget);
    });
    await path.step('Q', 'กรอกจำนวน', () async {
      expect(find.descendant(of: find.byType(AlertDialog), matching: find.byType(TextField)), findsOneWidget);
    });
    await path.step('QE', 'จำนวนเกินที่เหลือ → แจ้งผิด ยังไม่ส่ง', () async {
      await _book(tester, erp, '50');
      expect(find.textContaining('จำนวนที่จองเกินกว่าที่มี'), findsWidgets);
      expect(erp.posts, isEmpty);
      await tester.pump(const Duration(seconds: 5));
    });
    await path.step('CD', 'กรอก 3 → เริ่มนับถอยหลัง กดยกเลิกได้', () async {
      await _book(tester, erp, '3');
      expect(find.textContaining('ยกเลิกได้ใน'), findsOneWidget);
      expect(erp.posts, isEmpty);
    });
    await path.step('POST', 'ครบเวลา → ส่ง place_bid พร้อมจำนวนและผู้จอง', () async {
      await _waitForPost(tester, erp);
      expect(erp.posts, hasLength(1));
      expect(erp.posts.single['quantity_requested'], 3);
      expect(erp.posts.single['bidder_id'], 4321);
    });
    await path.step('OK', 'แจ้งจองสำเร็จ และยอดที่เหลืออัปเดต', () async {
      expect(find.textContaining('จองสินค้าสำเร็จ'), findsWidgets);
    });
    await _close(tester);
    FlutterError.onError = original;
  });

  flowTest(5, 'P1', 'กดยกเลิกระหว่างนับถอยหลัง → ไม่ส่ง', (tester, path) async {
    final original = _ignoreOverflow();
    seedLoggedInUser({'id': '4321'});
    final erp = _Erp();
    final data = await _cardData(tester, erp);
    await _openDetail(tester, erp, data);
    await _book(tester, erp, '2');

    await path.step('CD', 'กด ยกเลิกการจอง ระหว่างนับ → กลับไปหน้าเดิม ไม่ส่ง', () async {
      await _tap(tester, erp, find.text('ยกเลิกการจอง'));
      await tester.pump(const Duration(seconds: 17));
      expect(erp.posts, isEmpty);
      expect(find.textContaining('เข้าร่วมการจอง'), findsOneWidget);
    });
    await _close(tester);
    FlutterError.onError = original;
  });

  flowTest(5, 'P2', 'ออกจากหน้าระหว่างนับถอยหลัง → ต้องถามก่อน ไม่ให้การจองหายเงียบ', (tester, path) async {
    final original = _ignoreOverflow();
    seedLoggedInUser({'id': '4321'});
    final erp = _Erp();
    final data = await _cardData(tester, erp);
    await _openDetail(tester, erp, data);
    await _book(tester, erp, '2');

    await path.step('LOST', 'กดย้อนกลับระหว่างนับ → ถามว่าจะจองเลยหรือยกเลิก', () async {
      await erp.run(() async {
        await tester.binding.handlePopRoute();
        await settle(tester);
      });
      expect(find.textContaining('ยังจองไม่เสร็จ'), findsOneWidget, reason: 'ออกจากหน้าได้เลย การจองหายเงียบ');
      await _tap(tester, erp, find.text('จองเลย').last);
      expect(erp.posts, hasLength(1), reason: 'เลือกจองเลยต้องส่งทันที');
    });
    await _close(tester);
    FlutterError.onError = original;
  });

  flowTest(5, 'P3', 'ขายครบแล้ว → ปุ่มสิ้นสุด กดไม่ได้', (tester, path) async {
    final original = _ignoreOverflow();
    seedLoggedInUser({'id': '4321'});
    final erp = _Erp(sold: 10, max: 10);
    final data = await _cardData(tester, erp);
    await _openDetail(tester, erp, data);

    await path.step('END', 'ขายครบ: ป้าย/ปุ่ม สิ้นสุดการประมูล และเปิดหน้าต่างจองไม่ได้', () async {
      expect(find.text('สิ้นสุดการประมูล'), findsWidgets);
      expect(find.textContaining('เข้าร่วมการจอง'), findsNothing);
    });
    await _close(tester);
    FlutterError.onError = original;
  });

  flowTest(5, 'P4', 'เซิร์ฟเวอร์ไม่รับการจอง → แสดงเหตุผลอ่านง่าย', (tester, path) async {
    final original = _ignoreOverflow();
    seedLoggedInUser({'id': '4321'});
    final erp = _Erp()..bookReply = {'status': 'error', 'message': 'สินค้าเหลือไม่พอ'};
    final data = await _cardData(tester, erp);
    await _openDetail(tester, erp, data);
    await _book(tester, erp, '2');
    await _waitForPost(tester, erp);

    await path.step('NG', 'แสดง "จองไม่สำเร็จ: สินค้าเหลือไม่พอ" ไม่มีข้อความโปรแกรม (Exception)', () async {
      expect(find.textContaining('สินค้าเหลือไม่พอ'), findsWidgets);
      expect(find.textContaining('Exception'), findsNothing, reason: 'แสดงข้อความดิบของโปรแกรม');
    });
    await _close(tester);
    FlutterError.onError = original;
  });

  flowTest(5, 'P5', 'ยังไม่ login → ให้เข้าสู่ระบบก่อน ไม่เปิดหน้าต่างจอง', (tester, path) async {
    final original = _ignoreOverflow();
    SharedPreferences.setMockInitialValues({'userConsent': true});
    final erp = _Erp();
    final data = await _cardData(tester, erp);
    await _openDetail(tester, erp, data);

    await path.step('BT', 'กดเข้าร่วมการจองตอนยังไม่ login → แจ้งให้เข้าสู่ระบบ', () async {
      await _tap(tester, erp, find.textContaining('เข้าร่วมการจอง'));
      expect(find.textContaining('เข้าสู่ระบบ'), findsWidgets, reason: 'ไม่เช็คว่า login แล้ว');
      expect(find.text('จองเลย'), findsNothing);
    });
    await _close(tester);
    FlutterError.onError = original;
  });

  flowTest(5, 'P6', 'เปิดหน้าค้างไว้ → จำนวนที่เหลืออัปเดตเอง', (tester, path) async {
    final original = _ignoreOverflow();
    seedLoggedInUser({'id': '4321'});
    final erp = _Erp();
    final data = await _cardData(tester, erp);
    await _openDetail(tester, erp, data);
    final before = erp.listCalls;
    erp.item['current_quantity_sold'] = 6; // คนอื่นจองไประหว่างนั้น

    await path.step('R', 'ผ่านไป 15 วิ ดึงข้อมูลใหม่เอง แสดง เหลือ 4', () async {
      await erp.run(() async {
        for (var i = 0; i < 16; i++) {
          await tester.pump(const Duration(seconds: 1));
        }
        await settle(tester);
      });
      expect(erp.listCalls, greaterThan(before), reason: 'ไม่ดึงซ้ำเอง');
      expect(find.textContaining('เหลือ 4'), findsWidgets);
    });
    await _close(tester);
    FlutterError.onError = original;
  });

  flowTest(5, 'P7', 'ปุ่มแชร์ → คัดลอกข้อความ (ชื่อ ราคาชิ้นละ จำนวนที่เหลือ) แบบเดียวกับ AS01/AS02', (tester, path) async {
    final original = _ignoreOverflow();
    seedLoggedInUser({'id': '4321'});
    String? copied;
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
      if (call.method == 'Clipboard.setData') copied = (call.arguments as Map)['text'] as String?;
      return null;
    });
    addTearDown(() => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, null));
    final erp = _Erp(sold: 3, max: 10);
    final data = await _cardData(tester, erp);
    await _openDetail(tester, erp, data);

    await path.step('SH', 'แตะแชร์ → คลิปบอร์ดมีชื่อ ราคา เหลือ 7 จาก 10 และทางเข้าแอป · มีข้อความบอกว่าคัดลอกแล้ว (เดิมกดแล้วไม่เกิดอะไร)', () async {
      await _tap(tester, erp, find.byTooltip('แชร์'));
      expect(copied, isNotNull);
      expect(copied, contains('กาแฟทดสอบ'));
      expect(copied, contains('500'));
      expect(copied, contains('เหลือ 7 จาก 10 รายการ'));
      expect(copied, contains('BidDee'));
      expect(find.text('คัดลอกข้อความแชร์แล้ว นำไปวางในแชทได้เลย'), findsOneWidget);
    });
    await _close(tester);
    FlutterError.onError = original;
  });
}
