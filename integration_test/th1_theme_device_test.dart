// TH1 ธีมหน้าตาแอปบนเครื่องจริง (patrol): เปลี่ยนธีมจากหน้าตั้งค่าด้วยการแตะครบ 4 แบบ
// ต้องรันด้วย --dart-define=CM_API_BASE=<cm-api ตัว dev> และ --dart-define-from-file=build/pin/demo.env
// (tool/dev_device_tests.sh th1 ใส่ให้) · ไม่เสนอราคา ไม่เขียนข้อมูลบนเซิร์ฟเวอร์
//
// - หลัง app.main() ทุกการเปลี่ยนหน้ามาจากการแตะบนจอ (แบบ J1)
// - แต่ละธีม: เลือกในหน้า "ธีมของแอป" → จับภาพหน้าเลือกธีม · หน้าตั้งค่า · หน้าแรก · หน้ารายละเอียดประมูล
// - FLOWSHOT th1_<ธีม>_<หน้า> (tool/flowshot_hook.sh จับภาพ) · ท้ายสุดกลับไปใช้ค่าเริ่มต้นของระบบ
// - ขั้น SRV ถามธีมเริ่มต้นจาก cm-api (GET อ่านอย่างเดียว) · endpoint ยังไม่ขึ้นบนเซิร์ฟเวอร์ = ข้ามพร้อมบอกเหตุผล

import 'package:e_auction/core/cm_api.dart';
import 'package:e_auction/core/token_store.dart';
import 'package:e_auction/main.dart' as app;
import 'package:e_auction/services/app_theme_service.dart';
import 'package:e_auction/theme/app_theme.dart';
import 'package:e_auction/theme/theme_controller.dart';
import 'package:e_auction/views/first_page/add_auction_page/add_auction_page.dart';
import 'package:e_auction/views/first_page/auction_page/auction_detail_view_page.dart';
import 'package:e_auction/views/first_page/auction_page/my_auctions_page.dart';
import 'package:e_auction/views/first_page/chat_page/chat_page.dart';
import 'package:e_auction/views/first_page/coupon_page/my_coupons_page.dart';
import 'package:e_auction/views/first_page/my_products_page/my_products_page.dart';
import 'package:e_auction/views/first_page/service_page/service_products_page.dart';
import 'package:e_auction/views/first_page/home_screen.dart';
import 'package:e_auction/views/first_page/setting_page/setting_page.dart';
import 'package:e_auction/views/first_page/setting_page/theme_picker_page.dart';
import 'package:e_auction/views/first_page/widget_home_cm/current_auction_card.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:patrol/patrol.dart';

import '../test/flows/flow_harness.dart';
import 'support/test_login.dart';

const _wait = Duration(seconds: 25);

void main() {
  patrolTest('ขั้น 4 · TH1 บนเครื่อง: เปลี่ยนธีม 4 แบบจากหน้าตั้งค่า',
      config: const PatrolTesterConfig(settlePolicy: SettlePolicy.trySettle), ($) async {
    final path = FlowPath(4, 'TH1', 'บนเครื่อง: เปลี่ยนธีม 4 แบบจากหน้าตั้งค่า แล้วดูหน้าแรก/รายละเอียด/ตั้งค่า');
    final failures = <String>[];

    Future<void> shot(String name) async {
      // ignore: avoid_print
      print('FLOWSHOT th1_$name');
      await $.pump(const Duration(seconds: 3));
    }

    Future<void> until(bool Function() done, {Duration timeout = _wait}) async {
      final end = DateTime.now().add(timeout);
      while (!done() && DateTime.now().isBefore(end)) {
        await $.pump(const Duration(milliseconds: 400));
      }
    }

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

    Future<void> recover() async {
      for (var i = 0; i < 6 && !$(HomeScreen).visible; i++) {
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

    /// จากหน้าแรก: แถบล่าง "ตั้งค่า" → เลื่อนถึงเมนู "ธีมของแอป" → แตะ → หน้าเลือกธีม
    Future<void> openPicker() async {
      if (!$(SettingPage).visible) await tapNav('ตั้งค่า');
      await $(SettingPage).waitUntilVisible(timeout: _wait);
      await $(const ValueKey('setting_theme_menu')).scrollTo().tap();
      await $(ThemePickerPage).waitUntilVisible(timeout: _wait);
    }

    Color scaffoldBg() => Theme.of($.tester.element(find.byType(Scaffold).last)).scaffoldBackgroundColor;

    // ── เปิดแอปและ login ──
    await path.step('A', 'เปิดแอป → login บัญชีทดสอบ → หน้าแรก', () async {
      expect(CmApi.enabled, isTrue, reason: 'ต้องรันด้วย --dart-define=CM_API_BASE');
      await TokenStore.instance.clear();
      final testOnError = FlutterError.onError;
      app.main();
      await $.pump(const Duration(seconds: 3));
      FlutterError.onError = testOnError;
      await waitLoginScreen($, timeout: _wait);
      await loginTestAccount($, timeout: _wait);
      await until(() => $(CurrentAuctionCard).exists);
    });

    // ── ธีมเริ่มต้นจากเซิร์ฟเวอร์ (อ่านอย่างเดียว) ──
    final serverDefault = await AppThemeService.fetchDefault();
    await soft(
      'SRV',
      'ถามธีมเริ่มต้นจาก cm-api (GET /core/app-config) · ผู้ใช้ยังไม่เลือก = แอปใช้ธีมนั้น',
      () async {
        if (serverDefault == null) return; // endpoint ยังไม่ขึ้นบนเซิร์ฟเวอร์
        await until(() => ThemeController.instance.systemDefault == serverDefault, timeout: const Duration(seconds: 10));
        expect(ThemeController.instance.systemDefault, serverDefault);
      },
      note: serverDefault == null
          ? 'ข้าม: เซิร์ฟเวอร์ยังไม่มี /core/app-config (ยังไม่ได้ดึงโค้ด cm-api branch dev ลงเครื่อง) แอปใช้ "แบบปัจจุบัน" ตามที่ออกแบบ'
          : 'เซิร์ฟเวอร์ตอบ ${serverDefault.key}',
    );

    // ── แต่ละธีม ──
    for (final id in AppThemeId.values) {
      final k = id.key;
      await soft(k.toUpperCase(), 'แตะ "${id.label}" ในหน้าธีมของแอป → ทั้งแอปเปลี่ยนสีทันที · ดูหน้าตั้งค่า หน้าแรก หน้ารายละเอียด',
          () async {
        await openPicker();
        await $(ValueKey('theme_option_$k')).scrollTo().tap();
        await $.pump(const Duration(seconds: 1));
        expect(ThemeController.instance.effective, id);
        expect(scaffoldBg(), BidPalette.of(id).bg, reason: 'พื้นหน้าต้องเป็นสีของ ${id.label}');
        await shot('${k}_picker');
        await tapBack();
        await $(SettingPage).waitUntilVisible(timeout: _wait);
        await shot('${k}_settings');
        // ตั้งค่าเป็นแท็บในหน้าแรก กลับด้วยแถบล่าง
        await tapNav('หน้าแรก');
        await until(onHomeTab);
        await until(() => $(CurrentAuctionCard).exists);
        expect($(CurrentAuctionCard).exists, isTrue, reason: 'หน้าแรกต้องมีการ์ดประมูล');
        await shot('${k}_home');
        await $(CurrentAuctionCard).first.tap();
        await $(AuctionDetailViewPage).waitUntilVisible(timeout: _wait);
        await until(() => find.byIcon(Icons.timer).evaluate().isNotEmpty, timeout: const Duration(seconds: 10));
        await shot('${k}_detail');
        await tapBack();
        await until(onHomeTab);
        // ไล่ดูหน้าที่เปิดจากแถบล่างทุกธีม (ธีมมืดเสี่ยงตัวหนังสือมืดบนพื้นมืด ธีมสว่างเสี่ยงสีกลืนแถบหัว)
        {
          for (final (label, page, name) in [
            ('ของฉัน', MyProductsPage, 'myproducts'),
            ('บริการ', ServiceProductsPage, 'service'),
            ('ลงขาย', AddAuctionPage, 'add'),
            // แชทดูในธีมฟ้า (ค่าเริ่มต้น) และราตรีทอง (มืด) พอ · ทุกธีมจะเปิดห้องแชทบ่อยเกินจำเป็น
            if (id == AppThemeId.current || id == AppThemeId.noir) ('แชท', ChatPage, 'chat'),
          ]) {
            await tapNav(label);
            await $(page).waitUntilVisible(timeout: _wait);
            // รอโหลดเสร็จ (ไม่มีวงโหลดบนจอ สูงสุด 15 วินาที) ภาพจะได้เห็นเนื้อหาจริง ไม่ใช่วงโหลด
            await until(() => find.byType(CircularProgressIndicator).evaluate().isEmpty, timeout: const Duration(seconds: 15));
            await $.pump(const Duration(seconds: 2));
            await shot('${k}_$name');
            if (page == ServiceProductsPage) {
              // แตะงานย่อย ล้างแอร์ → หน้าหมวด (หัวข้อเป็นงานที่แตะ · ไม่มีช่างมีปุ่มประกาศจ้าง) · ย้อนกลับครั้งแรกกลับหน้ารวมหมวด
              await $('ล้างแอร์').scrollTo().tap();
              await $.pump(const Duration(seconds: 2));
              expect(find.text('หมวดช่างแอร์'), findsOneWidget, reason: 'หน้าหมวดต้องบอกหมวดของงานที่แตะ');
              await shot('${k}_service_category');
              await tapBack();
              expect($(ServiceProductsPage).visible, isTrue, reason: 'ย้อนกลับจากหน้าหมวดต้องอยู่หน้าบริการ');
            }
            if (page == MyProductsPage) {
              await $.tester.tap(find.byTooltip('ประวัติการประมูล'));
              await $(MyAuctionsPage).waitUntilVisible(timeout: _wait);
              await $.pump(const Duration(seconds: 2));
              await shot('${k}_myauctions');
              await tapBack();
            }
            // ทุกเมนูเป็นแท็บในหน้าแรก (แถบล่างยังอยู่) กลับด้วยแถบล่าง
            await tapNav('หน้าแรก');
            await until(onHomeTab);
          }
        }
        if (id == AppThemeId.noir && find.byTooltip('คูปองของฉัน').evaluate().isNotEmpty) {
          await $.tester.tap(find.byTooltip('คูปองของฉัน'));
          await $(MyCouponsPage).waitUntilVisible(timeout: _wait);
          await $.pump(const Duration(seconds: 2));
          await shot('${k}_coupons');
          await tapBack();
          await until(onHomeTab);
        }
      });
    }

    // ── กลับไปใช้ค่าเริ่มต้นของระบบ (ไม่ทิ้งค่าไว้ในเครื่องทดสอบ) ──
    await soft('SYS', 'แตะ "ใช้ค่าเริ่มต้นของระบบ" → กลับไปใช้ธีมที่ผู้ดูแลตั้ง', () async {
      await openPicker();
      await $(const ValueKey('theme_option_system')).scrollTo().tap();
      await $.pump(const Duration(seconds: 1));
      expect(ThemeController.instance.userChoice, isNull);
      expect(ThemeController.instance.effective, serverDefault ?? AppThemeId.current);
      await shot('system');
      await tapBack(); // หน้าเลือกธีม → แท็บตั้งค่า
      await tapNav('หน้าแรก');
    });

    expect(failures, isEmpty, reason: failures.join('\n'));
  });
}
