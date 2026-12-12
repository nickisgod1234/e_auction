// flow test ขั้น 3: หน้าแรก (PDPA → โหลดรายการประมูล → แยกแท็บ → การ์ด → ไปขั้นถัดไป)
// รหัสกล่องตรงกับ flow ขั้น 3 ในแผนภาพ: A P D OUT L F G S4 S5 NAV
// backend ปลอมตอบแทน ERP (รายการประมูล) · ไม่มีคำขอไหนออกเซิร์ฟเวอร์จริง

import 'package:e_auction/core/api_client.dart';
import 'package:e_auction/core/cm_api.dart';
import 'package:e_auction/core/server_clock.dart';
import 'package:e_auction/core/token_store.dart';
import 'dart:io' show HttpDate;
import 'package:e_auction/main.dart';
import 'package:e_auction/views/first_page/auction_page/auction_detail_view_page.dart';
import 'package:e_auction/views/first_page/home_screen.dart';
import 'package:e_auction/views/first_page/auction_page/quantity_reduction_auction_detail_page.dart';
import 'package:e_auction/views/first_page/request_otp_page/request_otp_login.dart';
import 'package:e_auction/views/first_page/service_page/service_products_page.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/material.dart';
import 'package:e_auction/views/first_page/my_products_page/my_products_page.dart';
import 'package:e_auction/views/first_page/add_auction_page/add_auction_page.dart';
import 'package:e_auction/views/first_page/chat_page/chat_page.dart';
import 'package:e_auction/views/first_page/setting_page/setting_page.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fakes.dart';
import 'flow_harness.dart';

const _list = 'list_quotation_type_auction_price_controller.php';
const _pdpaTitle = 'นโยบายความเป็นส่วนตัว (PDPA)';

String _at(Duration d) => DateTime.now().add(d).toIso8601String().substring(0, 19);

Map<String, Object> _quotation(String id, String type, String title, Duration start, Duration end) => {
      'quotation_id': id,
      'quotation_type_code': type,
      'short_text': title,
      'status': '1',
      'auction_start_date': _at(start),
      'auction_end_date': _at(end),
      'quotation_image': '',
      'current_price': 1000,
      'star_price': 900,
      'minimum_increase': 50,
      'quantity': 10,
    };

/// ประมูล 3 รายการ: AS01 กำลังประมูล · AS03 กำลังประมูล · AS02 กำลังจะมาถึง
/// และ 1 รายการที่ไม่ใช่ประมูล (ต้องไม่ขึ้น)
final _auctions = [
  _quotation('101', 'AS01', 'นาฬิกาทดสอบ', const Duration(hours: -1), const Duration(hours: 5)),
  _quotation('103', 'AS03', 'กาแฟทดสอบ', const Duration(hours: -1), const Duration(hours: 5)),
  _quotation('102', 'AS02', 'พัดลมทดสอบ', const Duration(hours: 2), const Duration(hours: 8)),
  _quotation('900', 'PO01', 'ไม่ใช่ประมูล', const Duration(hours: -1), const Duration(hours: 5)),
];

FakeBackend _backend() {
  final backend = FakeBackend()..routes[_list] = _auctions;
  ApiClient.instance = ApiClient(client: backend.client());
  return backend;
}

Future<void> _openHome(WidgetTester tester, FakeBackend backend) async {
  // จอขนาดมือถือ (430 x 932) หน้ารายละเอียดออกแบบมาสำหรับจอนี้
  tester.view.physicalSize = const Size(1290, 2796);
  tester.view.devicePixelRatio = 3;
  addTearDown(tester.view.reset);
  await backend.run(() async {
    await tester.pumpWidget(MaterialApp(navigatorKey: navigatorKey, home: const HomeScreen()));
  });
  await settle(tester);
}

int _listCalls(FakeBackend b) => b.calls.where((c) => c.contains(_list)).length;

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
    CmApi.baseUrl = const String.fromEnvironment('CM_API_BASE');
    ApiClient.instance = ApiClient();
    ServerClock.offset = Duration.zero;
  });

  flowTest(3, 'P0', 'ยังไม่ยอมรับ PDPA → ไม่ยอมรับ → ออกจากระบบ กลับหน้า login', (tester, path) async {
    seedLoggedInUser({'userConsent': false});
    final backend = _backend();

    await path.step('A', 'login สำเร็จแล้วเข้าหน้าแรก', () async {
      await _openHome(tester, backend);
      expect(find.byType(HomeScreen), findsOneWidget);
    });
    await path.step('P', 'ยังไม่เคยยอมรับ PDPA', () async {
      expect(find.text(_pdpaTitle), findsOneWidget);
    });
    await path.step('D', 'ป๊อปอัป PDPA มีปุ่ม ยอมรับ / ไม่ยอมรับ', () async {
      expect(find.text('ยอมรับ'), findsOneWidget);
      expect(find.text('ไม่ยอมรับ'), findsOneWidget);
    });
    await path.step('OUT', 'กดไม่ยอมรับ → ออกจากระบบจริง กลับหน้า login', () async {
      await backend.run(() async {
        await tester.tap(find.text('ไม่ยอมรับ'));
        await settle(tester);
      });
      expect(find.byType(RequestOtpLoginPage), findsOneWidget);
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getString('id'), isNull);
      // ต้องไม่มีอะไรเหลือให้เปิดแอปครั้งหน้าแล้วเข้าได้เอง
      expect(prefs.getString('token_otp'), isNull, reason: 'ยังมี token_otp ค้าง เปิดแอปใหม่จะเข้าได้เลย');
      expect(prefs.getString('phone_number'), isNull);
    });
  });

  flowTest(3, 'P1', 'ยังไม่ยอมรับ PDPA → ยอมรับ → โหลดรายการ', (tester, path) async {
    seedLoggedInUser({'userConsent': false});
    final backend = _backend();

    await path.step('A', 'เข้าหน้าแรก', () async {
      await _openHome(tester, backend);
    });
    await path.step('D', 'กดยอมรับ ป๊อปอัปปิด บันทึกว่ายอมรับแล้ว', () async {
      await backend.run(() async {
        await tester.tap(find.text('ยอมรับ'));
        await settle(tester);
      });
      expect(find.text(_pdpaTitle), findsNothing);
      expect((await SharedPreferences.getInstance()).getBool('userConsent'), isTrue);
    });
    await path.step('L', 'โหลดรายการประมูลแล้ว', () async {
      expect(_listCalls(backend), greaterThan(0));
      expect(find.text('นาฬิกาทดสอบ'), findsOneWidget);
    });
  });

  flowTest(3, 'P2', 'เคยยอมรับแล้ว → โหลดรายการครั้งเดียว → แยกแท็บ → ค้นหา', (tester, path) async {
    seedLoggedInUser();
    final backend = _backend();

    await path.step('P', 'เคยยอมรับแล้ว ไม่มีป๊อปอัป PDPA', () async {
      await _openHome(tester, backend);
      expect(find.text(_pdpaTitle), findsNothing);
    });
    await path.step('L', 'โหลดรายการประมูลทั้งหมดครั้งเดียว (ไม่ดึงซ้ำทีละแท็บ)', () async {
      expect(_listCalls(backend), 1, reason: 'ดึงรายการก้อนใหญ่ซ้ำ ${_listCalls(backend)} รอบ');
    });
    await path.step('F', 'แยกแท็บตามเวลา: กำลังประมูล / กำลังจะมาถึง · ไม่เอารายการที่ไม่ใช่ประมูล', () async {
      expect(find.text('นาฬิกาทดสอบ'), findsOneWidget);
      expect(find.text('กาแฟทดสอบ'), findsOneWidget);
      expect(find.text('พัดลมทดสอบ'), findsNothing);
      expect(find.text('ไม่ใช่ประมูล'), findsNothing);
      await tester.tap(find.text('กำลังจะมาถึง'));
      await settle(tester);
      expect(find.text('พัดลมทดสอบ'), findsOneWidget);
      expect(find.text('นาฬิกาทดสอบ'), findsNothing);
      await tester.tap(find.text('กำลังประมูล'));
      await settle(tester);
    });
    await path.step('G', 'การ์ด 2 คอลัมน์ ค้นหาชื่อได้', () async {
      final grid = tester.widget<GridView>(find.byType(GridView));
      final delegate = grid.gridDelegate as SliverGridDelegateWithFixedCrossAxisCount;
      expect(delegate.crossAxisCount, 2);
      await tester.tap(find.byIcon(Icons.search).first);
      await settle(tester);
      await tester.enterText(find.byType(TextField).first, 'กาแฟ');
      await settle(tester);
      expect(find.text('กาแฟทดสอบ'), findsOneWidget);
      expect(find.text('นาฬิกาทดสอบ'), findsNothing);
    });
  });

  flowTest(3, 'P3', 'แตะการ์ด AS01 → ขั้น 4 · แตะการ์ด AS03 → ขั้น 5', (tester, path) async {
    seedLoggedInUser();
    final backend = _backend();
    // หน้ารายละเอียด (ขั้น 4/5) ล้นจอเมื่อใช้ฟอนต์ทดสอบที่กว้างกว่าฟอนต์จริง ข้ามเฉพาะ error ล้นจอ
    // ตรวจหน้าตาจริงในขั้น 4/5 บนเครื่อง
    final original = FlutterError.onError;
    FlutterError.onError = (details) {
      if (details.exceptionAsString().contains('overflowed')) return;
      original?.call(details);
    };
    await _openHome(tester, backend);

    await path.step('G', 'เห็นการ์ดประมูล', () async {
      expect(find.text('นาฬิกาทดสอบ'), findsOneWidget);
    });
    await path.step('S4', 'แตะการ์ด AS01 → หน้ารายละเอียดประมูลราคา', () async {
      await backend.run(() async {
        await tester.ensureVisible(find.text('นาฬิกาทดสอบ'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('นาฬิกาทดสอบ'));
        await settle(tester);
      });
      expect(find.byType(AuctionDetailViewPage), findsOneWidget);
      navigatorKey.currentState!.pop();
      await settle(tester);
    });
    await path.step('S5', 'แตะการ์ด AS03 → หน้ารายละเอียดประมูลลดจำนวน', () async {
      await backend.run(() async {
        await tester.ensureVisible(find.text('กาแฟทดสอบ'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('กาแฟทดสอบ'));
        await settle(tester);
      });
      expect(find.byType(QuantityReductionAuctionDetailPage), findsOneWidget);
      navigatorKey.currentState!.pop();
      await settle(tester);
    });
    FlutterError.onError = original;
  });

  flowTest(3, 'P4', 'แถบเมนูล่างพาไปขั้นอื่น', (tester, path) async {
    seedLoggedInUser();
    final backend = _backend();
    // ฟอร์มลงขายล้นจอเมื่อใช้ฟอนต์ทดสอบที่กว้างกว่าฟอนต์จริง ข้ามเฉพาะ error ล้นจอ
    final original = FlutterError.onError;
    FlutterError.onError = (details) {
      if (details.exceptionAsString().contains('overflowed')) return;
      original?.call(details);
    };
    addTearDown(() => FlutterError.onError = original);
    await _openHome(tester, backend);

    Finder nav(String label) => find.descendant(of: find.byType(BottomNavigationBar), matching: find.text(label));
    int currentTab() => tester.widget<BottomNavigationBar>(find.byType(BottomNavigationBar)).currentIndex;
    Future<void> tapNav(String label) => backend.run(() async {
          await tester.tap(nav(label));
          await settle(tester);
        });

    await path.step('NAV', 'มีเมนูครบ 6 เมนู · แตะ ลงขาย บริการ ของฉัน แชท ตั้งค่า ทีละเมนู → เนื้อหาเปลี่ยนในหน้าแรก แถบล่างอยู่ตลอด ไม่มีปุ่มย้อนกลับ ไม่เปิดหน้าใหม่ · แตะ หน้าแรก กลับรายการประมูล', () async {
      for (final label in ['หน้าแรก', 'ลงขาย', 'บริการ', 'ของฉัน', 'แชท', 'ตั้งค่า']) {
        expect(nav(label), findsOneWidget, reason: 'ไม่เจอเมนู $label');
      }
      final tabs = <(String, Type, int)>[
        ('ลงขาย', AddAuctionPage, 1),
        ('บริการ', ServiceProductsPage, 2),
        ('ของฉัน', MyProductsPage, 3),
        ('แชท', ChatPage, 4),
        ('ตั้งค่า', SettingPage, 5),
      ];
      for (final (label, page, index) in tabs) {
        await tapNav(label);
        expect(find.byType(page), findsOneWidget, reason: 'แตะ $label ต้องเห็น $page');
        expect(find.byType(HomeScreen), findsOneWidget, reason: '$label ต้องอยู่ในหน้าแรก');
        expect(find.byType(BottomNavigationBar), findsOneWidget, reason: 'แตะ $label แล้วแถบล่างต้องยังอยู่');
        expect(currentTab(), index, reason: 'แถบล่างต้องไฮไลต์ $label');
        expect(find.byType(BackButton), findsNothing, reason: '$label เป็นแท็บ ไม่มีปุ่มย้อนกลับ');
        expect(navigatorKey.currentState!.canPop(), isFalse, reason: '$label ต้องไม่เปิดหน้าใหม่ซ้อน');
        // แท็บอื่นไม่ค้างอยู่บนจอ (หน้าแรกซ่อนรายการประมูล)
        expect(find.text('กำลังจะมาถึง'), findsNothing, reason: 'แท็บ $label ต้องไม่เห็นรายการประมูลหน้าแรก');
      }
      await tapNav('หน้าแรก');
      expect(currentTab(), 0);
      expect(find.byType(SettingPage), findsNothing);
      expect(find.text('กำลังประมูล'), findsWidgets);
    });
    await path.step('NAV', 'ปุ่มย้อนกลับของระบบตอนอยู่แท็บอื่น → กลับแท็บหน้าแรก ไม่ปิดแอป', () async {
      await tapNav('บริการ');
      await backend.run(() async {
        await tester.binding.handlePopRoute();
        await settle(tester);
      });
      expect(currentTab(), 0);
      expect(find.byType(ServiceProductsPage), findsNothing);
      expect(find.byType(HomeScreen), findsOneWidget);
    });
    await path.step('NAV', 'แท็บ ของฉัน โหลดรายการใหม่ทุกครั้งที่กลับมา (เดิมลงขายแล้วกลับมาไม่เห็นสินค้าใหม่) · ฟอร์มลงขายที่กรอกค้างไว้ไม่หายตอนสลับแท็บ', () async {
      int myCalls() => backend.calls.where((c) => c.contains('flutter_quotation_approval_controller.php')).length;
      await tapNav('ของฉัน');
      final first = myCalls();
      expect(first, greaterThan(0));
      await tapNav('ลงขาย');
      final name = find.descendant(of: find.byType(AddAuctionPage), matching: find.byType(TextFormField)).first;
      await tester.enterText(name, 'ฟอร์มค้างไว้');
      await tester.pump();
      // คีย์บอร์ดขึ้น (สูง 300): ฟอร์มหดเหลือเหนือคีย์บอร์ด แถบล่างอยู่ใต้คีย์บอร์ด ไม่บังช่องกรอก/ปุ่มส่ง
      tester.view.viewInsets = const FakeViewPadding(bottom: 900);
      await tester.pump();
      final screenH = tester.view.physicalSize.height / tester.view.devicePixelRatio;
      expect(tester.getRect(find.byType(AddAuctionPage)).bottom, lessThanOrEqualTo(screenH - 300 + 0.5),
          reason: 'ฟอร์มลงขายต้องอยู่เหนือคีย์บอร์ดทั้งหมด');
      final submit = find.widgetWithText(ElevatedButton, 'กรุณาเลือกรูปภาพก่อน');
      await tester.scrollUntilVisible(submit, 300,
          scrollable: find.descendant(of: find.byType(AddAuctionPage), matching: find.byType(Scrollable)).first);
      expect(tester.getRect(submit).bottom, lessThanOrEqualTo(screenH - 300 + 0.5), reason: 'เลื่อนถึงปุ่มส่งได้เหนือคีย์บอร์ด');
      tester.view.resetViewInsets();
      await tester.pump();
      await tapNav('ของฉัน');
      expect(myCalls(), greaterThan(first), reason: 'กลับมาแท็บของฉันต้องโหลดใหม่');
      await tapNav('ลงขาย');
      expect(find.text('ฟอร์มค้างไว้'), findsOneWidget, reason: 'ข้อมูลที่กรอกต้องยังอยู่');
      await tapNav('หน้าแรก');
    });
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 35));
  });

  flowTest(3, 'P5', 'นาฬิกาเครื่องเร็วไป 3 ชั่วโมง → ยังแยกแท็บตามเวลาเซิร์ฟเวอร์', (tester, path) async {
    seedLoggedInUser();
    final backend = _backend();
    // เซิร์ฟเวอร์ช้ากว่าเครื่อง 3 ชั่วโมง: ประมูลที่เครื่องคิดว่าเริ่มแล้ว (เริ่ม 1 ชม. ก่อน) ที่จริงยังไม่เริ่ม
    backend.routes[_list] = FakeReply(200, _auctions,
        headers: {'date': HttpDate.format(DateTime.now().toUtc().subtract(const Duration(hours: 3)))});
    await _openHome(tester, backend);

    await path.step('F', 'แยกแท็บด้วยเวลาเซิร์ฟเวอร์ (header Date) ไม่ใช่นาฬิกาเครื่อง', () async {
      expect(ServerClock.offset.inMinutes, closeTo(-180, 1));
      expect(find.text('นาฬิกาทดสอบ'), findsNothing, reason: 'ยังไม่เริ่มตามเวลาเซิร์ฟเวอร์');
      await tester.tap(find.text('กำลังจะมาถึง'));
      await settle(tester);
      expect(find.text('นาฬิกาทดสอบ'), findsOneWidget);
      expect(find.text('พัดลมทดสอบ'), findsOneWidget);
    });
  });

  // ── ทาง cm-api: PDPA เก็บบนเซิร์ฟเวอร์ ──
  /// รายการประมูลแบบ cm-api (ทาง cm-api หน้าแรกอ่านจาก /biddee/auctions แล้ว ไม่ใช่ ERP)
  void serveCmAuctions(FakeBackend backend) {
    String iso(Duration d) => DateTime.now().add(d).toUtc().toIso8601String();
    backend.routes['state=live'] = {
      'ok': true,
      'data': [
        {'id': 101, 'product_id': 1, 'type': 'AS01', 'title': 'นาฬิกาทดสอบ', 'images': [], 'state': 'live',
         'starts_at': iso(const Duration(hours: -1)), 'ends_at': iso(const Duration(hours: 5)),
         'start_price': 900, 'current_price': 1000, 'step': 50, 'bidder_count': 0, 'quantity': null},
      ],
    };
    backend.routes['state=upcoming'] = {'ok': true, 'data': []};
  }

  Map<String, Object?> consents({required bool needs}) => {
        'ok': true,
        'data': [
          for (final doc in ['privacy_policy', 'terms', 'marketing'])
            {
              'document': doc,
              'current_version': doc == 'terms' ? '1.1' : '1.0',
              'accepted': !needs,
              'needs_action': needs,
              // ข้อตกลงรุ่น 1.1 (8 ธ.ค. 2026) มีข้อความสรุปเรื่องรับข่าวสาร
              if (doc == 'terms') 'summary': 'สมาชิกรับข่าวสารเป็นค่าเริ่มต้น ปิดได้ที่ ตั้งค่า',
            },
        ],
      };

  flowTest(3, 'P6', 'cm-api: เซิร์ฟเวอร์บอกยังไม่ยอมรับ → ป๊อปอัป → ยอมรับ → บันทึกบนเซิร์ฟเวอร์', (tester, path) async {
    CmApi.baseUrl = 'http://cm.test/api/v1';
    seedLoggedInUser({'token_otp': 'cm-api'}); // ค่าในเครื่องบอกว่าเคยยอมรับ แต่เซิร์ฟเวอร์เป็นตัวตัดสิน
    (TokenStore.instance as MemoryTokenStore).token = 'T';
    final backend = _backend()..routes['/core/consents'] = consents(needs: true);
    serveCmAuctions(backend);

    await path.step('P', 'ถามเซิร์ฟเวอร์ GET /core/consents ว่ายอมรับรุ่นล่าสุดหรือยัง', () async {
      await _openHome(tester, backend);
      expect(backend.calls.any((c) => c.startsWith('GET') && c.contains('/core/consents')), isTrue);
      expect(find.text(_pdpaTitle), findsOneWidget);
      expect(find.text('สมาชิกรับข่าวสารเป็นค่าเริ่มต้น ปิดได้ที่ ตั้งค่า'), findsOneWidget,
          reason: 'แสดงข้อความสรุปของรุ่นที่ต้องยอมรับใหม่จากเซิร์ฟเวอร์');
    });
    await path.step('D', 'กดยอมรับ', () async {
      await backend.run(() async {
        await tester.tap(find.text('ยอมรับ'));
        await settle(tester);
      });
      expect(find.text(_pdpaTitle), findsNothing);
    });
    await path.step('SAVE', 'ส่ง POST /core/consents ทั้ง privacy_policy และ terms', () async {
      final posts = backend.calls.where((c) => c.startsWith('POST') && c.contains('/core/consents'));
      expect(posts.length, 2);
    });
    await path.step('L', 'แล้วโหลดรายการประมูล', () async {
      expect(find.text('นาฬิกาทดสอบ'), findsOneWidget);
    });
  });

  flowTest(3, 'P7', 'cm-api: ยอมรับไว้แล้วจากเครื่องอื่น → ไม่ถามซ้ำ', (tester, path) async {
    CmApi.baseUrl = 'http://cm.test/api/v1';
    seedLoggedInUser({'token_otp': 'cm-api', 'userConsent': false}); // เครื่องใหม่ ในเครื่องยังไม่มีค่า
    (TokenStore.instance as MemoryTokenStore).token = 'T';
    final backend = _backend()..routes['/core/consents'] = consents(needs: false);
    serveCmAuctions(backend);

    await path.step('P', 'เซิร์ฟเวอร์บอกยอมรับแล้ว ไม่มีป๊อปอัป', () async {
      await _openHome(tester, backend);
      expect(find.text(_pdpaTitle), findsNothing);
      expect((await SharedPreferences.getInstance()).getBool('userConsent'), isTrue);
    });
    await path.step('L', 'โหลดรายการจาก cm-api ครั้งเดียว (live + upcoming แบ่งหน้าบนเซิร์ฟเวอร์) ไม่โหลดทั้งก้อนจาก ERP', () async {
      expect(backend.calls.where((c) => c.contains('/biddee/auctions')).length, 2);
      expect(_listCalls(backend), 0);
      expect(find.text('นาฬิกาทดสอบ'), findsOneWidget);
    });
  });

  flowTest(3, 'P8', 'cm-api: login ผ่าน OTP แล้วเข้าหน้าแรก → ป๊อปอัป PDPA ขึ้น', (tester, path) async {
    CmApi.baseUrl = 'http://cm.test/api/v1';
    SharedPreferences.setMockInitialValues({});
    final backend = _backend()
      ..routes['/core/consents'] = consents(needs: true)
      ..routes['/core/auth/otp/request'] = {'ok': true, 'data': {'ref': 'R1', 'resend_in': 60, 'length': 5}}
      ..routes['/core/auth/otp/verify'] = {
        'ok': true,
        'data': {
          'token': 'T-new',
          'is_new': false,
          'account': {'id': 7, 'customer_id': 4321, 'phone': '0812345678', 'display_name': 'ทดสอบ', 'is_admin': false},
        },
      };
    tester.view.physicalSize = const Size(1290, 2796);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    await backend.run(() async {
      await tester.pumpWidget(MaterialApp(navigatorKey: navigatorKey, home: RequestOtpLoginPage()));
    });
    await settle(tester);
    await backend.run(() async {
      await tester.tap(find.text('ล็อกอินด้วยเบอร์โทร'));
      await settle(tester);
      await tester.enterText(find.byType(TextField).first, '0812345678');
      await tester.tap(find.text('ตกลง'));
      await settle(tester);
      final boxes = find.descendant(of: find.byType(Dialog), matching: find.byType(TextField));
      for (var i = 0; i < 5; i++) {
        await tester.enterText(boxes.at(i), '1');
        await tester.pump();
      }
      await tester.tap(find.text('ยืนยันรหัส'));
      await settle(tester, const Duration(seconds: 4));
    });

    await path.step('A', 'login สำเร็จ เข้าหน้าแรก', () async {
      expect(find.byType(HomeScreen), findsOneWidget);
    });
    await path.step('D', 'ป๊อปอัป PDPA ขึ้นบนหน้าแรก', () async {
      expect(find.text(_pdpaTitle), findsOneWidget);
    });
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 61));
  });
}
