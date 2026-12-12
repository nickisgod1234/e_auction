// flow test ขั้น 4: ประมูลราคา AS01 (ราคาขึ้น) / AS02 (ราคาลง)
// รหัสกล่องตรงกับ flow ขั้น 4 ในแผนภาพ: A D B X W DIS IN C E CF POST OK NG MY WIN
// ERP ปลอม: GET ?id= ตอบรายละเอียดล่าสุด · POST ?id= คือ placeBid · ไม่มีคำขอไหนออกเซิร์ฟเวอร์จริง

import 'dart:convert';

import 'package:e_auction/core/api_client.dart';
import 'package:e_auction/core/cm_api.dart';
import 'package:e_auction/core/server_clock.dart';
import 'package:e_auction/core/token_store.dart';
import 'package:e_auction/main.dart';
import 'package:e_auction/views/first_page/auction_page/auction_detail_view_page.dart';
import 'package:e_auction/views/first_page/auction_page/my_auctions_page.dart';
import 'package:e_auction/services/winner_service.dart';
import 'package:e_auction/services/auth_service/auth_service.dart';
import 'package:e_auction/services/thai_address_service.dart';
import 'package:e_auction/views/first_page/widgets/my_auctions_dialogs.dart';
import 'package:e_auction/views/first_page/home_screen.dart';
import 'package:e_auction/views/first_page/widget_home_cm/current_auction_card.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fakes.dart';
import 'flow_harness.dart';

const _list = 'list_quotation_type_auction_price_controller.php';

String _at(Duration d) => DateTime.now().add(d).toIso8601String().substring(0, 19);

/// ERP ปลอมของหน้าประมูล
class _Erp {
  _Erp({String type = 'AS01', Duration end = const Duration(hours: 5)}) {
    item = {
      'quotation_id': '101',
      'quotation_more_information_id': '101',
      'quotation_type_code': type,
      'short_text': 'นาฬิกาทดสอบ',
      'status': '1',
      'auction_start_date': _at(const Duration(hours: -1)),
      'auction_end_date': _at(end),
      'quotation_image': '',
      'current_price': 1000,
      'star_price': 900,
      'minimum_increase': 50,
      'quantity': 1,
      'number_bidders': 0,
      'bid_history': <Object>[],
    };
  }

  late Map<String, Object> item;
  Object bidReply = {
    'status': 'success',
    'data': {'calculation': ''},
  };
  final calls = <String>[];
  final posts = <Map<String, dynamic>>[];

  http.Client client() => MockClient((req) async {
        final url = req.url.toString();
        calls.add('${req.method} $url');
        const headers = {'content-type': 'application/json; charset=utf-8'};
        if (url.contains(_list) && url.contains('id=')) {
          if (req.method == 'POST') {
            posts.add(Map<String, dynamic>.from(jsonDecode(req.body) as Map));
            return http.Response(jsonEncode(bidReply), 200, headers: headers);
          }
          return http.Response(jsonEncode(item), 200, headers: headers);
        }
        if (url.contains(_list)) return http.Response(jsonEncode([item]), 200, headers: headers);
        return http.Response('[]', 200, headers: headers);
      });

  Future<T> run<T>(Future<T> Function() body) => http.runWithClient(body, client);
}

/// เปิดหน้าแรก แล้วเอาข้อมูลการ์ดที่หน้าแรกส่งให้หน้ารายละเอียด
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

/// เปิดหน้ารายละเอียดประมูลด้วยข้อมูลการ์ด
Future<void> _openDetail(WidgetTester tester, _Erp erp, Map<String, dynamic> data) async {
  await erp.run(() async {
    navigatorKey.currentState!.push(MaterialPageRoute(builder: (_) => AuctionDetailViewPage(auctionData: data)));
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

Future<void> _enterBid(WidgetTester tester, _Erp erp, String amount) async {
  final field = find.descendant(of: find.byType(Dialog), matching: find.byType(TextField));
  await tester.enterText(field.first, amount);
  await tester.pump();
  await _tap(tester, erp, find.descendant(of: find.byType(Dialog), matching: find.text('ยืนยัน')));
}

/// ปิดหน้าให้ตัวดึงราคาทุก 3 วิหยุด ก่อนจบ test
Future<void> _close(WidgetTester tester) async {
  await tester.pumpWidget(const SizedBox());
  await tester.pump(const Duration(seconds: 5));
}

/// error ล้นจอจากฟอนต์ทดสอบ (กว้างกว่าฟอนต์จริง) ไม่นับ · หน้าตาจริงตรวจบนเครื่อง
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

  flowTest(4, 'P0', 'AS01: ข้อตกลง → กรอกราคาผิด → กรอกใหม่ → ยืนยัน → ส่ง → สำเร็จ', (tester, path) async {
    final original = _ignoreOverflow();
    seedLoggedInUser({'id': '4321'});
    final erp = _Erp();
    final data = await _cardData(tester, erp);

    await path.step('A', 'แตะการ์ดประมูล เปิดหน้ารายละเอียด', () async {
      await _openDetail(tester, erp, data);
      expect(find.byType(AuctionDetailViewPage), findsOneWidget);
    });
    await path.step('D', 'หน้ารายละเอียดโหลดข้อมูลล่าสุดของประมูลนี้', () async {
      expect(erp.calls.any((c) => c.startsWith('GET') && c.contains('id=101')), isTrue);
    });
    await path.step('B', 'กดปุ่ม ลงประมูล: login แล้วและยังเปิดอยู่ ผ่านการตรวจ', () async {
      await _tap(tester, erp, find.text('ลงประมูล'));
    });
    await path.step('DIS', 'ยังไม่เคยติ๊ก ไม่ต้องแสดงอีก → ขึ้นข้อตกลงก่อนประมูล', () async {
      expect(find.text('ยอมรับและดำเนินการต่อ'), findsOneWidget);
      await _tap(tester, erp, find.text('ยอมรับและดำเนินการต่อ'));
    });
    await path.step('IN', 'ช่องกรอกราคาขึ้น', () async {
      expect(find.descendant(of: find.byType(Dialog), matching: find.byType(TextField)), findsWidgets);
    });
    await path.step('C', 'ตรวจราคาในแอป: ต่ำกว่าราคาปัจจุบัน + ขั้นต่ำ ไม่ผ่าน', () async {
      await _enterBid(tester, erp, '1000');
      expect(erp.posts, isEmpty);
    });
    await path.step('E', 'แจ้งราคาผิด ให้กรอกใหม่', () async {
      expect(find.textContaining('ราคาต้องมากกว่าหรือเท่ากับ'), findsWidgets);
      await tester.pump(const Duration(seconds: 5)); // รอ snackbar หาย
    });
    await path.step('CF', 'กรอกราคาที่ถูกต้อง → หน้ายืนยันราคา', () async {
      await _enterBid(tester, erp, '1100');
      expect(find.text('ยืนยันการประมูล'), findsWidgets); // หัวป๊อปอัป AS01 + ปุ่ม
    });
    await path.step('POST', 'กดยืนยัน → ส่ง placeBid พร้อมราคาและผู้ประมูล', () async {
      await _tap(tester, erp, find.widgetWithText(ElevatedButton, 'ยืนยันการประมูล'));
      expect(erp.posts, hasLength(1));
      expect(erp.posts.single['bid_amount'].toString(), '1100');
      expect(erp.posts.single['bidder_id'].toString(), '4321');
    });
    await path.step('OK', 'ข้อความ ลงประมูลสำเร็จ ขึ้นบนจอ แล้วดึงราคาใหม่', () async {
      expect(find.textContaining('ลงประมูลสำเร็จ'), findsWidgets,
          reason: 'ผู้ใช้ไม่เห็นอะไรบนจอ (เดิมพิมพ์ลง log อย่างเดียว)');
    });
    await _close(tester);
    FlutterError.onError = original;
  });

  flowTest(4, 'P1', 'เซิร์ฟเวอร์ไม่รับราคา → แจ้งผิดพลาด', (tester, path) async {
    final original = _ignoreOverflow();
    seedLoggedInUser({'id': '4321', 'hide_bid_disclaimer': true});
    final erp = _Erp()..bidReply = {'status': 'error', 'message': 'ราคาต่ำกว่าปัจจุบัน'};
    final data = await _cardData(tester, erp);
    await _openDetail(tester, erp, data);
    await _tap(tester, erp, find.text('ลงประมูล'));
    if (find.text('ยอมรับและดำเนินการต่อ').evaluate().isNotEmpty) {
      await _tap(tester, erp, find.text('ยอมรับและดำเนินการต่อ'));
    }
    await _enterBid(tester, erp, '1100');
    await _tap(tester, erp, find.widgetWithText(ElevatedButton, 'ยืนยันการประมูล'));

    await path.step('NG', 'แจ้งว่าประมูลไม่สำเร็จ', () async {
      expect(erp.posts, hasLength(1));
      expect(find.textContaining('ไม่สำเร็จ').evaluate().isNotEmpty || find.textContaining('ผิดพลาด').evaluate().isNotEmpty,
          isTrue);
    });
    await _close(tester);
    FlutterError.onError = original;
  });

  flowTest(4, 'P2', 'ประมูลหมดเวลาแล้ว → กดลงประมูลไม่ได้', (tester, path) async {
    final original = _ignoreOverflow();
    seedLoggedInUser({'id': '4321'});
    final erp = _Erp();
    final data = await _cardData(tester, erp);
    // หมดเวลาระหว่างที่ผู้ใช้เปิดหน้าอยู่
    erp.item['auction_end_date'] = _at(const Duration(minutes: -1));
    final ended = {...data, 'auction_end_date': erp.item['auction_end_date'], 'end_date': erp.item['auction_end_date']};
    await _openDetail(tester, erp, ended);

    await path.step('X', 'หมดเวลาแล้ว: ปุ่มเปลี่ยนเป็น ปิดประมูลแล้ว และไม่เปิดช่องกรอกราคา', () async {
      expect(find.text('ปิดประมูลแล้ว'), findsWidgets, reason: 'ปุ่มยังเป็น ลงประมูล แม้หมดเวลา');
      await _tap(tester, erp, find.text('ปิดประมูลแล้ว').first);
      expect(find.text('ยอมรับและดำเนินการต่อ'), findsNothing);
      expect(erp.posts, isEmpty);
    });
    await _close(tester);
    FlutterError.onError = original;
  });

  flowTest(4, 'P3', 'ยังไม่ login → ให้เข้าสู่ระบบก่อน ไม่ส่งราคา', (tester, path) async {
    final original = _ignoreOverflow();
    SharedPreferences.setMockInitialValues({'userConsent': true});
    final erp = _Erp();
    final data = await _cardData(tester, erp);
    await _openDetail(tester, erp, data);

    await path.step('X', 'กดลงประมูลตอนยังไม่ login → แจ้งให้เข้าสู่ระบบ ไม่เปิดช่องกรอกราคา', () async {
      await _tap(tester, erp, find.text('ลงประมูล'));
      expect(find.textContaining('เข้าสู่ระบบ'), findsWidgets, reason: 'ไม่เช็คว่า login แล้ว');
      expect(find.text('ยอมรับและดำเนินการต่อ'), findsNothing);
      expect(erp.posts, isEmpty);
    });
    await _close(tester);
    FlutterError.onError = original;
  });

  flowTest(4, 'P4', 'เคยติ๊ก ไม่ต้องแสดงอีก → ครั้งต่อไปไปที่ช่องกรอกราคาเลย', (tester, path) async {
    final original = _ignoreOverflow();
    seedLoggedInUser({'id': '4321'});
    final erp = _Erp();
    final data = await _cardData(tester, erp);
    await _openDetail(tester, erp, data);
    await _tap(tester, erp, find.text('ลงประมูล'));
    await erp.run(() async {
      await tester.tap(find.descendant(of: find.byType(AlertDialog), matching: find.byType(Checkbox)));
      await tester.pump();
    });
    await _tap(tester, erp, find.text('ยอมรับและดำเนินการต่อ'));
    await _tap(tester, erp, find.descendant(of: find.byType(Dialog), matching: find.text('ยกเลิก')));

    await path.step('W', 'กดลงประมูลครั้งที่ 2 ไม่มีข้อตกลง ไปที่ช่องกรอกราคาเลย', () async {
      await _tap(tester, erp, find.text('ลงประมูล'));
      expect(find.text('ยอมรับและดำเนินการต่อ'), findsNothing);
      expect(find.descendant(of: find.byType(Dialog), matching: find.byType(TextField)), findsWidgets);
    });
    await _close(tester);
    FlutterError.onError = original;
  });

  flowTest(4, 'P5', 'AS02 ราคาลง: ราคาต้องต่ำกว่าปัจจุบัน − ขั้นต่ำ', (tester, path) async {
    final original = _ignoreOverflow();
    seedLoggedInUser({'id': '4321'});
    final erp = _Erp(type: 'AS02');
    final data = await _cardData(tester, erp);
    await _openDetail(tester, erp, data);
    await _tap(tester, erp, find.text('เสนอราคา'));
    if (find.text('ยอมรับและดำเนินการต่อ').evaluate().isNotEmpty) {
      await _tap(tester, erp, find.text('ยอมรับและดำเนินการต่อ'));
    }

    await path.step('C', 'AS02 กรอกสูงกว่า ราคาปัจจุบัน − ขั้นต่ำ ไม่ผ่าน', () async {
      final field = find.descendant(of: find.byType(Dialog), matching: find.byType(TextField));
      await tester.enterText(field.first, '990');
      await _tap(tester, erp, find.descendant(of: find.byType(Dialog), matching: find.text('เสนอราคา')));
      expect(find.textContaining('ราคาต้องน้อยกว่าหรือเท่ากับ'), findsWidgets);
      expect(erp.posts, isEmpty);
    });
    await _close(tester);
    FlutterError.onError = original;
  });

  flowTest(4, 'P6', 'ประมูลแล้ว → สินค้าของฉัน: ประวัติ / ชนะ → กรอกที่อยู่จัดส่ง', (tester, path) async {
    final original = _ignoreOverflow();
    seedLoggedInUser({'id': '4321'});
    final backend = FakeBackend()
      ..routes['action=user_bid_history'] = [
        // ประมูลเดียวกันเสนอ 2 ครั้ง ต้องเหลือแถวเดียวที่ราคาสูงสุดของฉัน
        {'quotation_id': '101', 'quotation_more_information_id': '101', 'short_text': 'นาฬิกาทดสอบ', 'bid_amount': '1100', 'current_price': '1200', 'auction_end_date': _at(const Duration(hours: 5))},
        {'quotation_id': '101', 'quotation_more_information_id': '101', 'short_text': 'นาฬิกาทดสอบ', 'bid_amount': '1200', 'current_price': '1200', 'auction_end_date': _at(const Duration(hours: 5))},
        // ประมูลที่จบแล้ว ไม่อยู่ในแท็บกำลังประมูล
        {'quotation_id': '102', 'quotation_more_information_id': '102', 'short_text': 'กล้องจบแล้ว', 'bid_amount': '500', 'current_price': '500', 'auction_end_date': _at(const Duration(hours: -2))},
      ]
      ..routes['action=get_all_winners'] = [
        {'quotation_id': '102', 'quotation_more_information_id': '102', 'short_text': 'กล้องจบแล้ว', 'winning_amount': '500', 'winner_bidder_id': '4321', 'auction_end_time': _at(const Duration(hours: -2)), 'winner_announced_time': _at(const Duration(hours: -1))},
      ];
    ApiClient.instance = ApiClient(client: backend.client());

    await path.step('MY', 'ประวัติ: แท็บกำลังประมูล 1 รายการ (ราคาสูงสุดของฉัน) · แท็บชนะ 1 รายการ', () async {
      tester.view.physicalSize = const Size(1290, 2796);
      tester.view.devicePixelRatio = 3;
      addTearDown(tester.view.reset);
      await http.runWithClient(() async {
        await tester.pumpWidget(const MaterialApp(home: MyAuctionsPage()));
        await settle(tester);
      }, backend.client);
      expect(backend.calls.any((c) => c.contains('user_bid_history') && c.contains('bidder_id=4321')), isTrue);
      expect(backend.calls.any((c) => c.contains('get_all_winners') && c.contains('winner_bidder_id=4321')), isTrue);
      expect(find.text('กำลังประมูล\n1'), findsOneWidget);
      expect(find.text('ชนะ\n1'), findsOneWidget);
      expect(find.text('นาฬิกาทดสอบ'), findsOneWidget);
      expect(find.textContaining('1,200'), findsWidgets);
      expect(find.text('กล้องจบแล้ว'), findsNothing, reason: 'ประมูลที่จบแล้วต้องไม่อยู่ในแท็บกำลังประมูล');
      // T13: ราคาของฉันเท่าราคานำ → กำลังชนะ (เดิมขึ้น กำลังประมูล ทุกแถว)
      expect(find.text('กำลังชนะ'), findsOneWidget);
      // แท็บชนะ
      await http.runWithClient(() async {
        await tester.tap(find.text('ชนะ\n1'));
        await settle(tester);
      }, backend.client);
      expect(find.text('กล้องจบแล้ว'), findsOneWidget);
    });
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 5));
    FlutterError.onError = original;

    await path.step('WIN', 'ชนะแล้วกรอกที่อยู่: ทาง cm-api PUT /biddee/me ด้วย token ไม่ส่ง customer_id', () async {
      CmApi.baseUrl = 'http://cm.test/api/v1';
      addTearDown(() => CmApi.baseUrl = const String.fromEnvironment('CM_API_BASE'));
      TokenStore.instance = MemoryTokenStore('T');
      String? method;
      Map<String, dynamic>? sent;
      ApiClient.instance = ApiClient(client: MockClient((req) async {
        method = req.method;
        expect(req.url.path, '/api/v1/biddee/me');
        expect(req.headers['Authorization'], 'Bearer T');
        sent = jsonDecode(req.body) as Map<String, dynamic>;
        return http.Response.bytes(
            utf8.encode(jsonEncode({
              'ok': true,
              'data': {
                'customer_id': 4321, 'phone': '0812345678', 'first_name': 'สมชาย', 'last_name': 'ใจดี',
                'address': {'address_line': '99/1', 'postal_code': '10260', 'soi': 'สุขุมวิท 101'},
              }
            })),
            200,
            headers: {'content-type': 'application/json; charset=utf-8'});
      }));
      final info = WinnerService.createWinnerInfo(
        customerId: '999999', fullname: 'สมชาย ใจดี', email: '', phone: '081-234-5678', addr: '99/1',
        provinceId: '1', districtId: '2', subDistrictId: '3', sub: 'สุขุมวิท 101', taxNumber: '',
        village: '', road: '', postalCode: '10260', country: 'Thailand',
      );
      final result = await WinnerService.saveWinnerInfo(info);
      // ช่องซอยของฟอร์ม (sub) → soi ของ cm-api · คำตอบ address.soi กลับมาเป็น sub
      expect(sent!['soi'], 'สุขุมวิท 101');
      expect(result['data']['sub'], 'สุขุมวิท 101');
      expect(method, 'PUT');
      expect(result['success'], isTrue);
      expect(sent!['first_name'], 'สมชาย');
      expect(sent!['last_name'], 'ใจดี');
      expect(sent!['address_line'], '99/1');
      expect(sent!['postal_code'], '10260');
      expect(sent!['province_id'], 1);
      expect(sent!.containsKey('customer_id'), isFalse, reason: 'ตัวตนมาจาก token');
    });
  });

  flowTest(4, 'P7', 'ชนะแล้วเลือกจังหวัด → อำเภอ → ตำบล จาก cm-api (เก็บในเครื่อง)', (tester, path) async {
    CmApi.baseUrl = 'http://cm.test/api/v1';
    addTearDown(() => CmApi.baseUrl = const String.fromEnvironment('CM_API_BASE'));
    ThaiAddressService.resetMemory();
    addTearDown(ThaiAddressService.resetMemory);
    final calls = <http.Request>[];
    ApiClient.instance = ApiClient(client: MockClient((req) async {
      calls.add(req);
      return http.Response.bytes(
          utf8.encode(jsonEncode({
            'ok': true,
            'data': [
              {
                'id': 10, 'name_th': 'กรุงเทพมหานคร', 'name_en': 'Bangkok',
                'districts': [
                  {
                    'id': 1001, 'name_th': 'พระนคร', 'name_en': 'Phra Nakhon',
                    'sub_districts': [
                      {'id': 100101, 'name_th': 'พระบรมมหาราชวัง', 'name_en': 'Phra Borom', 'zip_code': '10200'},
                    ],
                  },
                ],
              },
            ],
          })),
          200,
          headers: {'content-type': 'application/json; charset=utf-8', 'etag': '"v1"'});
    }));
    final controllers = {
      for (final k in ['provinceId', 'districtId', 'subDistrictId', 'zipCode', 'postalCode']) k: TextEditingController(),
    };
    // รหัสจังหวัดเก่าที่ไม่มีในรายการ ต้องไม่ทำ dropdown พัง (เดิมใส่ {} แล้ว assert)
    controllers['provinceId']!.text = '999';

    await path.step('ADDR', 'โหลดต้นไม้ที่อยู่จาก GET /core/thai-addresses (ไม่แนบ token) · เลือกครบ 3 ชั้นได้รหัสไปรษณีย์', () async {
      await tester.pumpWidget(MaterialApp(
          home: Scaffold(
              body: SingleChildScrollView(
                  child: CascadeAddressDropdowns(
                      controllers: controllers, authService: AuthService(baseUrl: 'http://legacy.test'))))));
      // ช่องทางของ path_provider ตอบแบบ async จริง ต้องปล่อยเวลาจริงให้โหลดเสร็จ
      for (var i = 0; i < 20 && calls.isEmpty; i++) {
        await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
        await tester.pump();
      }
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
      await tester.pumpAndSettle();
      expect(calls.single.url.path, '/api/v1/core/thai-addresses');
      expect(calls.single.headers.containsKey('Authorization'), isFalse);
      await tester.tap(find.text('เลือกจังหวัด'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('กรุงเทพมหานคร').last);
      await tester.pumpAndSettle();
      await tester.tap(find.text('เลือกอำเภอ/เขต'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('พระนคร').last);
      await tester.pumpAndSettle();
      await tester.tap(find.text('เลือกตำบล/แขวง'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('พระบรมมหาราชวัง').last);
      await tester.pumpAndSettle();
      expect(controllers['provinceId']!.text, '10');
      expect(controllers['subDistrictId']!.text, '100101');
      expect(controllers['postalCode']!.text, '10200');
    });
  });

  flowTest(4, 'P8', 'ฟอร์มที่อยู่ผู้ชนะมีช่องซอย (ไม่บังคับ) ผูกกับช่อง sub ที่ส่งเป็น soi ของ cm-api', (tester, path) async {
    CmApi.baseUrl = 'http://cm.test/api/v1';
    addTearDown(() => CmApi.baseUrl = const String.fromEnvironment('CM_API_BASE'));
    ThaiAddressService.resetMemory();
    addTearDown(ThaiAddressService.resetMemory);
    SharedPreferences.setMockInitialValues({'winner_sub': 'สุขุมวิท 101'});
    ApiClient.instance = ApiClient(client: MockClient((req) async => http.Response.bytes(
        utf8.encode(jsonEncode({'ok': true, 'data': []})), 200,
        headers: {'content-type': 'application/json; charset=utf-8'})));
    final controllers = {
      for (final k in ['firstname', 'lastname', 'phone', 'address', 'taxNumber', 'email', 'provinceId', 'districtId',
        'subDistrictId', 'sub', 'zipCode', 'village', 'road', 'postalCode', 'country'])
        k: TextEditingController(),
    };
    await path.step('SOI', 'เปิดฟอร์ม → มีช่อง "ซอย" แสดงค่าที่เคยกรอก · แก้แล้วค่าอยู่ใน controllers[sub]', () async {
      await tester.pumpWidget(MaterialApp(
          home: Scaffold(
              body: Builder(
                  builder: (context) => TextButton(
                      onPressed: () => AuctionDialogs.showWinnerInfoDialog(
                          context, const {'title': 'x', 'auctionId': 'A1', 'finalPrice': 1500.0, 'myBid': 1500.0}, controllers, () async {}, () => true, (_) {}),
                      child: const Text('เปิดฟอร์ม'))))));
      await tester.tap(find.text('เปิดฟอร์ม'));
      for (var i = 0; i < 10; i++) {
        await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 30)));
        await tester.pump();
      }
      final soi = find.byKey(const ValueKey('winner_soi_field'));
      expect(soi, findsOneWidget);
      expect(find.text('สุขุมวิท 101'), findsOneWidget);
      await tester.enterText(find.descendant(of: soi, matching: find.byType(TextFormField)), 'ลาดพร้าว 1');
      expect(controllers['sub']!.text, 'ลาดพร้าว 1');
    });
  });
}
