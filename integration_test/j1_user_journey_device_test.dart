// J1 เส้นทางผู้ใช้บนเครื่องจริง (patrol): ไล่ทั้งแอปแบบผู้ใช้จริงล้วนๆ ตามลำดับหน้าจอ
// ต้องรันด้วย --dart-define=CM_API_BASE=<cm-api ตัว dev> และ --dart-define-from-file=build/pin/demo.env
// (tool/dev_device_tests.sh j1 ใส่ให้) · ห้ามรันกับตัวจริง เพราะขั้น BID เสนอราคาจริง
//
// กติกาของ test นี้ (2 ธ.ค. 2026):
// - หลัง app.main() ไม่ใช้ navigatorKey.push/pop และไม่เรียก service/CmApi แทนผู้ใช้ (ตรวจ CmApi.enabled ได้อย่างเดียว)
// - ทุกการเปลี่ยนหน้ามาจากการแตะปุ่ม/แท็บ/เมนูบนจอ · พิมพ์ด้วย enterText ลงช่องบนจอ · เลื่อนด้วยการลากหรือ scrollUntilVisible
// - ข้อมูลบน dev จาก biddee:dev-fixtures: ประมูลเปิด "[TEST-CLAUDE] ประมูลทดสอบ T13" (เริ่ม 1000 ขั้น 100)
//   บัญชีทดสอบมีราคาเสนออยู่ · "[TEST-CLAUDE] ประมูลที่ชนะ T13" ประกาศให้บัญชีทดสอบชนะ · คูปอง TESTCLAUDE8
// - ขั้นที่ตก (ยกเว้น login) บันทึกเป็นกล่องแดงแล้วกดย้อนกลับบนจอจนถึงหน้าแรกเพื่อทำขั้นต่อไป · ท้ายสุด test ตกถ้ามีขั้นใดตก
// - FLOWSHOT = จุดจับภาพหน้าจอ (tool/flowshot_hook.sh ดู log แล้วจับภาพ) หยุดรอ 3 วินาที

import 'package:e_auction/core/cm_api.dart';
import 'package:e_auction/core/token_store.dart';
import 'package:e_auction/main.dart' as app;
import 'package:e_auction/views/first_page/add_auction_page/add_auction_page.dart';
import 'package:e_auction/views/first_page/auction_page/auction_detail_view_page.dart';
import 'package:e_auction/views/first_page/auction_page/my_auctions_page.dart';
import 'package:e_auction/views/first_page/chat_page/chat_page.dart';
import 'package:e_auction/views/first_page/coupon_page/my_coupons_page.dart';
import 'package:e_auction/views/first_page/home_screen.dart';
import 'package:e_auction/views/first_page/my_products_page/my_products_page.dart';
import 'package:e_auction/views/first_page/notification_page/notification_inbox_page.dart';
import 'package:e_auction/views/first_page/request_otp_page/pin_login_page.dart';
import 'package:e_auction/views/first_page/service_page/service_products_page.dart';
import 'package:e_auction/views/first_page/setting_page/setting_page.dart';
import 'package:e_auction/views/first_page/widget_home_cm/current_auction_card.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:patrol/patrol.dart';

import '../test/flows/flow_harness.dart';
import 'support/test_login.dart';

const _wait = Duration(seconds: 25);
const _openTitle = '[TEST-CLAUDE] ประมูลทดสอบ T13';
const _wonTitle = '[TEST-CLAUDE] ประมูลที่ชนะ T13';
final _errorText = RegExp('เชื่อมต่อ.*ไม่ได้|ตอบช้า|ผิดพลาด|ไม่สำเร็จ');

/// ตัวเลขในข้อความราคา เช่น "฿1,200" → 1200
int? _money(String? s) {
  final digits = (s ?? '').replaceAll(RegExp(r'[^0-9]'), '');
  return digits.isEmpty ? null : int.parse(digits);
}

void main() {
  patrolTest('ขั้น 4 · J1 บนเครื่อง: เส้นทางผู้ใช้ทั้งแอปแบบผู้ใช้จริง',
      config: const PatrolTesterConfig(settlePolicy: SettlePolicy.trySettle), ($) async {
    final path = FlowPath(4, 'J1', 'บนเครื่อง: เส้นทางผู้ใช้ทั้งแอป (แตะ/พิมพ์/เลื่อนบนจอเท่านั้น)');
    final failures = <String>[];

    Future<void> shot(String name) async {
      // ignore: avoid_print
      print('FLOWSHOT j1_$name');
      await $.pump(const Duration(seconds: 3));
    }

    Future<void> until(bool Function() done, {Duration timeout = _wait}) async {
      final end = DateTime.now().add(timeout);
      while (!done() && DateTime.now().isBefore(end)) {
        await $.pump(const Duration(milliseconds: 400));
      }
    }

    /// ปุ่มย้อนกลับบนแถบหัวของหน้าบนสุด (แต่ละหน้าใช้ไอคอนต่างกัน)
    Finder backButton() {
      for (final f in [
        find.byType(BackButton),
        find.widgetWithIcon(IconButton, Icons.arrow_back_ios),
        find.widgetWithIcon(IconButton, Icons.arrow_back),
        find.widgetWithIcon(IconButton, Icons.arrow_back_ios_new),
      ]) {
        if (f.evaluate().isNotEmpty) return f.first;
      }
      return find.byType(BackButton);
    }

    Future<void> tapBack() async {
      await $.tester.tap(backButton());
      await $.pump(const Duration(seconds: 1));
    }

    /// แตะเมนูแถบล่างของหน้าแรก
    Future<void> tapNav(String label) async {
      final item = find.descendant(of: find.byType(BottomNavigationBar), matching: find.text(label));
      expect(item, findsOneWidget, reason: 'แถบล่างต้องมีเมนู $label');
      await $.tester.tap(item);
      await $.pump(const Duration(seconds: 1));
      // ทุกเมนูเป็นแท็บในหน้าแรก: แตะแล้วแถบล่างต้องยังอยู่ และไม่มีปุ่มย้อนกลับบนหัว
      expect(find.byType(BottomNavigationBar), findsOneWidget, reason: 'แตะ $label แล้วแถบล่างต้องยังอยู่');
    }

    /// อยู่แท็บหน้าแรก (รายการประมูล) · HomeScreen อยู่บนจอตลอดไม่ว่าอยู่แท็บไหน จึงดูจากแถบล่าง
    bool onHomeTab() {
      final bar = find.byType(BottomNavigationBar);
      return $(HomeScreen).visible && bar.evaluate().isNotEmpty && $.tester.widget<BottomNavigationBar>(bar).currentIndex == 0;
    }

    /// ขั้นที่ตกแล้วไปต่อได้: ปิดป๊อปอัปและกดย้อนกลับบนจอจนถึงหน้าแรก
    Future<void> recover() async {
      for (var i = 0; i < 6 && !$(HomeScreen).visible; i++) {
        for (final label in ['ตกลง', 'ยกเลิก', 'ไว้ทีหลัง']) {
          if (find.widgetWithText(Dialog, label).evaluate().isNotEmpty) {
            await $.tester.tap(find.text(label).last);
            await $.pump(const Duration(seconds: 1));
          }
        }
        if (backButton().evaluate().isEmpty) break;
        await tapBack();
      }
      // ค้างอยู่แท็บอื่นของหน้าแรก → แตะ หน้าแรก บนแถบล่าง
      if ($(HomeScreen).visible && !onHomeTab()) await tapNav('หน้าแรก');
    }

    Future<void> soft(String node, String expect, Future<void> Function() check, {String? note}) async {
      try {
        await path.step(node, expect, check, note: note);
      } catch (e) {
        failures.add('$node: ${'$e'.split('\n').first}');
        await shot('${node.toLowerCase()}_fail');
        await recover();
      }
    }

    /// ราคาปัจจุบันบนหน้ารายละเอียด (ข้อความถัดจากป้าย "ราคาปัจจุบัน" ในกล่องราคา real-time)
    int? priceOnScreen() {
      for (final label in find.text('ราคาปัจจุบัน').evaluate()) {
        final col = find.ancestor(of: find.byWidget(label.widget), matching: find.byType(Column)).first;
        final texts = find
            .descendant(of: col, matching: find.byType(Text))
            .evaluate()
            .map((e) => (e.widget as Text).data)
            .toList();
        final i = texts.indexOf('ราคาปัจจุบัน');
        if (i >= 0 && i + 1 < texts.length && (texts[i + 1] ?? '').startsWith('฿')) return _money(texts[i + 1]);
      }
      return null;
    }

    // ── เปิดแอปและ login (ตกที่นี่ = หยุดทั้งเส้นทาง) ──
    await path.step('A', 'เปิดแอป → หน้าเบอร์ + PIN · กรอกบัญชีทดสอบบนจอ กดเข้าสู่ระบบ → หน้าแรก', () async {
      expect(CmApi.enabled, isTrue, reason: 'ต้องรันด้วย --dart-define=CM_API_BASE');
      expect(CmApi.baseUrl.contains('www.cm-mecustomers.com'), isFalse, reason: 'ห้ามรัน J1 กับตัวจริง (เสนอราคาจริง)');
      await TokenStore.instance.clear();
      final testOnError = FlutterError.onError;
      app.main();
      await $.pump(const Duration(seconds: 3));
      FlutterError.onError = testOnError;
      await waitLoginScreen($, timeout: _wait);
      await shot('login');
      await loginTestAccount($, timeout: _wait);
    });

    await soft('HOME', 'หน้าแรก: แท็บ กำลังประมูล มีการ์ดประมูล · ลากเลื่อนลงแล้วขึ้นได้', () async {
      await until(() => $(CurrentAuctionCard).exists || $(_errorText).exists);
      expect($(CurrentAuctionCard).exists, isTrue, reason: 'หน้าแรกต้องมีการ์ดประมูล');
      await shot('home');
      final scroll = find.descendant(of: find.byType(HomeScreen), matching: find.byType(SingleChildScrollView)).first;
      await $.tester.fling(scroll, const Offset(0, -800), 1500);
      await $.pump(const Duration(seconds: 1));
      await shot('home_scrolled');
      await $.tester.fling(scroll, const Offset(0, 1600), 1500);
      await $.pump(const Duration(seconds: 1));
    });

    await soft('SRCH', 'แตะไอคอนค้นหา พิมพ์ชื่อประมูลทดสอบ → การ์ด $_openTitle · แตะการ์ด → หน้ารายละเอียด', () async {
      await $.tester.tap(find.widgetWithIcon(IconButton, Icons.search));
      await $.pump(const Duration(milliseconds: 600));
      await $(TextField).enterText('ประมูลทดสอบ T13');
      FocusManager.instance.primaryFocus?.unfocus();
      await $.pump(const Duration(seconds: 1));
      final card = find.ancestor(of: find.text(_openTitle), matching: find.byType(CurrentAuctionCard));
      await until(() => card.evaluate().isNotEmpty);
      expect(card, findsWidgets, reason: 'ค้นหาแล้วต้องเจอการ์ด $_openTitle');
      await shot('search');
      await $(card.first).tap();
      await $(AuctionDetailViewPage).waitUntilVisible(timeout: _wait);
    });

    int? before;
    await soft('DET', 'หน้ารายละเอียด: ราคาปัจจุบันเป็นตัวเลข ≥ 1,000 และมีเวลาที่เหลือ (นับถอยหลัง)', () async {
      expect($(AuctionDetailViewPage).exists, isTrue, reason: 'ยังไม่อยู่หน้ารายละเอียด');
      await until(() => (priceOnScreen() ?? 0) > 0 && find.byIcon(Icons.timer).evaluate().isNotEmpty);
      before = priceOnScreen();
      expect(before, isNotNull, reason: 'ต้องเห็นราคาปัจจุบัน');
      expect(before!, greaterThanOrEqualTo(1000), reason: 'ราคาเริ่ม 1,000');
      expect(find.byIcon(Icons.timer), findsWidgets, reason: 'ต้องเห็นเวลาที่เหลือ');
      await shot('detail');
    });

    await soft('BID', 'กด ลงประมูล → ยอมรับข้อตกลง → กรอกราคาขั้นต่ำในป๊อปอัป → ยืนยัน → ยืนยันการประมูล → ลงประมูลสำเร็จ และราคาปัจจุบันเปลี่ยนเป็นราคาที่เสนอ', () async {
      expect($(AuctionDetailViewPage).exists, isTrue, reason: 'ยังไม่อยู่หน้ารายละเอียด');
      await $('ลงประมูล').scrollTo().tap();
      await until(() => $('ยอมรับและดำเนินการต่อ').exists || $(Dialog).$(TextField).exists, timeout: const Duration(seconds: 10));
      if ($('ยอมรับและดำเนินการต่อ').exists) await $('ยอมรับและดำเนินการต่อ').tap();
      final field = $(Dialog).$(TextField);
      await field.waitUntilVisible(timeout: _wait);
      final minText = find.descendant(of: find.byType(Dialog), matching: find.textContaining(RegExp(r'^ขั้นต่ำ: ฿')));
      expect(minText, findsOneWidget, reason: 'ป๊อปอัปต้องบอกราคาขั้นต่ำ');
      final amount = _money((minText.evaluate().first.widget as Text).data)!;
      await shot('bid_dialog');
      await field.enterText('$amount');
      await $(Dialog).$('ยืนยัน').tap();
      await $(ElevatedButton).$('ยืนยันการประมูล').waitUntilVisible(timeout: _wait);
      await shot('bid_confirm');
      await $(ElevatedButton).$('ยืนยันการประมูล').tap();
      await until(() => $(RegExp('ลงประมูลสำเร็จ')).exists || $(RegExp('ประมูลไม่สำเร็จ')).exists);
      expect($(RegExp('ลงประมูลสำเร็จ')).exists, isTrue, reason: 'ต้องขึ้น ลงประมูลสำเร็จ');
      await shot('bid_ok');
      await $(Dialog).$('ตกลง').tap();
      // เสนอราคาครั้งแรกหลังติดตั้ง: แอปถามเปิดแจ้งเตือน (ต้องขึ้นหลังปิดป๊อปอัปสำเร็จ ไม่ซ้อนทับ)
      await until(() => $('เปิดการแจ้งเตือนไหม').exists, timeout: const Duration(seconds: 4));
      if ($('เปิดการแจ้งเตือนไหม').exists) {
        await shot('bid_notify_prompt');
        await $('ไว้ทีหลัง').tap();
      }
      await until(() => priceOnScreen() == amount);
      expect(priceOnScreen(), amount, reason: 'ราคาปัจจุบันต้องเปลี่ยนจาก $before เป็น $amount');
      await shot('bid_price');
    });

    await soft('BACK', 'แตะย้อนกลับ → หน้าแรก · แตะปิดการค้นหา', () async {
      if ($(AuctionDetailViewPage).exists) await tapBack();
      await until(() => $(HomeScreen).visible);
      expect($(HomeScreen).visible, isTrue);
      if (find.widgetWithIcon(IconButton, Icons.close).evaluate().isNotEmpty) {
        await $.tester.tap(find.widgetWithIcon(IconButton, Icons.close));
        await $.pump(const Duration(seconds: 1));
      }
    });

    // ── แถบล่างแตะครั้งแรกหลังปิดคีย์บอร์ด (รายงานไล่ใช้แอป 2 ธ.ค.: แตะแถบล่างหลังปิดคีย์บอร์ดครั้งแรกไม่ติด) ──
    // คีย์บอร์ดของระบบเป็นหน้าต่างแยกที่ซ้อนอยู่บนแอป หลังสั่งปิดยังเลื่อนลงอยู่ราว 0.2 วินาที
    // การแตะในช่วงนั้นจึงลงที่คีย์บอร์ดของระบบ ไม่ถึงแอป (ระบบเป็นแบบนี้ แก้ในแอปไม่ได้) จึงรอ 0.3 วินาทีก่อนแตะ
    // ส่วนที่แอปต้องรับผิดชอบคือ ปุ่มบนแถบล่างต้องอยู่ที่เดิมตอนคีย์บอร์ดปิด (เดิมแถบล่างขยับใต้นิ้ว · แก้ใน 590ca1d)
    // test นี้แตะด้วยระบบของเครื่อง ($.native.tapAt) ไม่ใช่ $.tester.tap ซึ่งส่งการแตะตรงเข้า Flutter ข้ามหน้าต่างคีย์บอร์ด
    // ถ้าแตะผ่าน Flutter เรื่องนี้จะผ่านเสมอแม้แอปมีปัญหา
    await soft('KBNAV', 'พิมพ์ในช่องค้นหา → ปิดคีย์บอร์ด → รอ 0.3 วินาที → แตะ บริการ บนแถบล่างครั้งเดียว (แตะด้วยระบบของเครื่อง) → เปลี่ยนไปแท็บบริการทันที', () async {
      expect(onHomeTab(), isTrue, reason: 'ต้องเริ่มจากแท็บหน้าแรก');
      await $.tester.tap(find.widgetWithIcon(IconButton, Icons.search));
      await $.pump(const Duration(milliseconds: 600));
      final field = find.descendant(of: find.byType(AppBar), matching: find.byType(TextField));
      await $.tester.tap(field);
      await $.tester.enterText(field, 'ประมูล');
      await $.pump(const Duration(seconds: 1));
      // ปิดคีย์บอร์ดแบบเดียวกับผู้ใช้แตะออกนอกช่อง (ถอนโฟกัส → แอปสั่งระบบซ่อนคีย์บอร์ด)
      FocusManager.instance.primaryFocus?.unfocus();
      await $.pump(const Duration(milliseconds: 300));
      // ตำแหน่งปุ่ม บริการ บนจอ (สัดส่วน 0–1 ของจอ ตามที่ระบบของเครื่องใช้)
      final item = find.descendant(of: find.byType(BottomNavigationBar), matching: find.text('บริการ'));
      final center = $.tester.getCenter(item);
      final screen = $.tester.view.physicalSize / $.tester.view.devicePixelRatio;
      await $.native.tapAt(Offset(center.dx / screen.width, center.dy / screen.height));
      await until(() => $(ServiceProductsPage).exists, timeout: const Duration(seconds: 5));
      expect($(ServiceProductsPage).exists, isTrue, reason: 'แตะครั้งเดียวหลังปิดคีย์บอร์ด 0.3 วินาที ต้องเปลี่ยนแท็บ');
      expect($.tester.widget<BottomNavigationBar>(find.byType(BottomNavigationBar)).currentIndex, 2,
          reason: 'แถบล่างต้องไฮไลต์ บริการ');
      await shot('kb_nav');
      await tapNav('หน้าแรก'); // แตะหน้าแรก = ล้างการค้นหา
      await until(onHomeTab);
      expect(onHomeTab(), isTrue);
    });

    await soft('MY', 'แถบล่าง สินค้าของฉัน → ไอคอน ประวัติการประมูล → ประมูลของฉัน แท็บกำลังประมูลมี $_openTitle สถานะ กำลังชนะ', () async {
      await tapNav('ของฉัน');
      await $(MyProductsPage).waitUntilVisible(timeout: _wait);
      await $.tester.tap(find.byTooltip('ประวัติการประมูล'));
      await $(MyAuctionsPage).waitUntilVisible(timeout: _wait);
      final title = find.textContaining(_openTitle);
      await until(() => title.evaluate().isNotEmpty);
      if (title.evaluate().isEmpty) {
        await $(title).scrollTo();
      }
      expect(title, findsWidgets, reason: 'แท็บกำลังประมูลต้องมี $_openTitle');
      final row = find.ancestor(of: title.first, matching: find.byType(Card));
      final status = row.evaluate().isNotEmpty
          ? find.descendant(of: row.first, matching: find.text('กำลังชนะ'))
          : find.text('กำลังชนะ');
      expect(status, findsWidgets, reason: 'เพิ่งเสนอราคาสูงสุด ต้องเห็น กำลังชนะ');
      await shot('my_active');
    });

    await soft('WIN', 'แตะแท็บ ชนะ → เห็น $_wonTitle', () async {
      expect($(MyAuctionsPage).exists, isTrue, reason: 'ยังไม่อยู่หน้าประมูลของฉัน');
      await $.tester.tap(find.textContaining('ชนะ\n'));
      await $.pump(const Duration(seconds: 1));
      final won = find.textContaining(_wonTitle);
      await until(() => won.evaluate().isNotEmpty);
      expect(won, findsWidgets, reason: 'บัญชีทดสอบชนะ $_wonTitle บน dev');
      await shot('my_won');
      await tapBack(); // ประมูลของฉัน → สินค้าของฉัน
      await tapNav('หน้าแรก'); // สินค้าของฉันเป็นแท็บในหน้าแรก กลับด้วยแถบล่าง
      expect(onHomeTab(), isTrue);
    });

    await soft('CHAT', 'แถบล่าง แชท → แท็บแชทในหน้าแรก (แถบล่างยังอยู่ ไม่มีปุ่มย้อนกลับ) เปิดห้องโหลดได้ไม่มีข้อความผิดพลาด → แตะ หน้าแรก', () async {
      await tapNav('แชท');
      await $(ChatPage).waitUntilVisible(timeout: _wait);
      await $.pump(const Duration(seconds: 4));
      expect($(_errorText).exists, isFalse);
      expect(find.byType(BackButton), findsNothing, reason: 'แชทเป็นแท็บ ไม่มีปุ่มย้อนกลับ');
      await shot('chat');
      await tapNav('หน้าแรก');
      expect(onHomeTab(), isTrue);
    });

    await soft('NOTI', 'แจ้งเตือน: แตะกระดิ่งบนหน้าแรก → หน้าการแจ้งเตือน (รายการ/ว่าง) → ย้อนกลับ', () async {
      expect(onHomeTab(), isTrue);
      await $.tester.tap(find.byKey(const ValueKey('notification-bell')));
      await $(NotificationInboxPage).waitUntilVisible(timeout: _wait);
      await until(() => $('ยังไม่มีการแจ้งเตือน').exists || find.byWidgetPredicate((w) => w is ListTile && '${w.key}'.contains('inbox-')).evaluate().isNotEmpty);
      expect($('ลองใหม่').exists, isFalse, reason: 'หน้าการแจ้งเตือนโหลดไม่ได้');
      await tapBack();
      expect($(HomeScreen).visible, isTrue);
    }, note: 'อ่านอย่างเดียว ไม่แตะรายการ (กล่องแจ้งเตือนเพิ่ม 5 ธ.ค. 2026 · เดิมตรวจว่าไม่มีกระดิ่ง)');

    await soft('COUP', 'แตะไอคอน คูปองของฉัน → หน้าคูปองโหลดได้ (แท็บ ใช้ได้/ใช้แล้ว) → ย้อนกลับ', () async {
      await $.tester.tap(find.byTooltip('คูปองของฉัน'));
      await $(MyCouponsPage).waitUntilVisible(timeout: _wait);
      await until(() => $(RegExp(r'^ใช้ได้ \(\d+\)$')).exists || $('โหลดคูปองไม่สำเร็จ').exists);
      expect($('โหลดคูปองไม่สำเร็จ').exists, isFalse);
      expect($(RegExp(r'^ใช้ได้ \(\d+\)$')).exists, isTrue);
      await shot('coupons');
      await tapBack();
      expect($(HomeScreen).visible, isTrue);
    });

    await soft('TECH', 'แถบล่าง บริการ → แท็บหาช่างในหน้าแรก (แถบล่างยังอยู่) เปิดได้ไม่มีข้อความผิดพลาด → แตะ หน้าแรก', () async {
      await tapNav('บริการ');
      await $(ServiceProductsPage).waitUntilVisible(timeout: _wait);
      await $.pump(const Duration(seconds: 3));
      expect($(_errorText).exists, isFalse);
      expect(find.byType(BackButton), findsNothing, reason: 'บริการเป็นแท็บ ไม่มีปุ่มย้อนกลับ');
      await shot('service');
      await tapNav('หน้าแรก');
      expect(onHomeTab(), isTrue);
    });

    await soft('SELL', 'แถบล่าง ลงขาย → แท็บฟอร์มลงขายในหน้าแรก (แถบล่างยังอยู่) กรอกชื่อและรายละเอียด → แตะ หน้าแรก โดยไม่ส่ง', () async {
      await tapNav('ลงขาย');
      await $(AddAuctionPage).waitUntilVisible(timeout: _wait);
      await $.pump(const Duration(seconds: 2));
      final fields = find.descendant(of: find.byType(AddAuctionPage), matching: find.byType(TextFormField));
      expect(fields, findsWidgets, reason: 'ฟอร์มต้องมีช่องกรอก');
      final form = find.descendant(of: find.byType(AddAuctionPage), matching: find.byType(Scrollable)).first;
      // ช่องที่อยู่ใต้ป้าย (ป้ายเป็น RichText มีดอกจันสีแดง)
      Finder fieldUnder(String label) => find
          .descendant(
              of: find.ancestor(of: find.textContaining(label, findRichText: true).first, matching: find.byType(Column)).first,
              matching: find.byType(TextFormField))
          .first;
      Future<void> typeInto(String label, String text) async {
        final f = fieldUnder(label);
        await $.tester.scrollUntilVisible(f, 250, scrollable: form);
        await $.tester.tap(f);
        await $.tester.enterText(f, text);
        await $.pump(const Duration(milliseconds: 500));
      }

      await typeInto('ชื่อสินค้า', '[TEST-CLAUDE] ไม่ส่งจริง J1');
      await typeInto('รายละเอียดสินค้า', 'test เส้นทางผู้ใช้ กรอกแล้วยกเลิก');
      FocusManager.instance.primaryFocus?.unfocus();
      await $.pump(const Duration(seconds: 1));
      expect(find.text('[TEST-CLAUDE] ไม่ส่งจริง J1'), findsOneWidget);
      expect(find.byType(BackButton), findsNothing, reason: 'ลงขายเป็นแท็บ ไม่มีปุ่มย้อนกลับ');
      await shot('sell_form');
      await tapNav('หน้าแรก');
      await until(onHomeTab, timeout: const Duration(seconds: 5));
      expect(onHomeTab(), isTrue, reason: 'แตะ หน้าแรก ต้องกลับรายการประมูล');
    });

    await soft('PROF', 'แถบล่าง ตั้งค่า → แท็บตั้งค่าบัญชีในหน้าแรก (แถบล่างยังอยู่) มีการ์ดรูปโปรไฟล์และเมนูออกจากระบบ', () async {
      await tapNav('ตั้งค่า');
      await $(SettingPage).waitUntilVisible(timeout: _wait);
      expect(find.byType(BackButton), findsNothing, reason: 'ตั้งค่าเป็นแท็บ ไม่มีปุ่มย้อนกลับ');
      await until(() => $('ออกจากระบบ').exists);
      expect($('ตั้งค่าบัญชี').exists, isTrue);
      await shot('settings');
    });

    await soft('OUT', 'เลื่อนหา ออกจากระบบ แล้วแตะ → กลับหน้าเบอร์ + PIN', () async {
      expect($(SettingPage).exists, isTrue, reason: 'ยังไม่อยู่หน้าตั้งค่า');
      await $('ออกจากระบบ').scrollTo().tap();
      await $(PinLoginPage).waitUntilVisible(timeout: _wait);
      await shot('logged_out');
    });

    expect(failures, isEmpty, reason: 'ขั้นที่ตก: ${failures.join(' · ')}');
  });
}
