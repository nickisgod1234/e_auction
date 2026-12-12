// flow test ขั้น 6 บนเครื่องจริง (patrol) ทาง cm-api dev: ลงขาย → สินค้าของฉัน → แก้ไข → ยกเลิก · รูปโปรไฟล์ · ที่อยู่ · สิทธิ์แอดมิน
// ต้องรันด้วย --dart-define=CM_API_BASE=... และ --dart-define-from-file=build/pin/demo.env (tool/flow_test.sh 6 device ใส่ให้)
//
// - สร้างสินค้าทดสอบของเราเองบน cm_erp_dev (ชื่อขึ้นต้น [TEST-CLAUDE]) แล้วยกเลิกเองตอนจบ (is_deleted ไม่ลบแถว)
// - รูปสร้างในเครื่อง (PNG 160×160) ไม่ใช้กล้อง/คลังรูปจริง · อัปโหลดรูปโปรไฟล์แล้วลบคืนเสมอ
// - ทุกเส้นอยู่ใน patrolTest เดียว (Android รันในโปรเซสเดิม เรียก main() ซ้ำไม่ได้)
// - FLOWSHOT = จุดจับภาพหน้าจอ หยุดรอ 3 วินาที

import 'dart:io';
import 'dart:ui' as ui;

import 'package:e_auction/core/cm_api.dart';
import 'package:e_auction/core/token_store.dart';
import 'package:e_auction/main.dart' as app;
import 'package:e_auction/services/add_auction_service/add_auction_service.dart';
import 'package:e_auction/services/auth_service/cm_auth_service.dart';
import 'package:e_auction/services/my_products_service.dart';
import 'package:e_auction/services/product_approval_service.dart';
import 'package:e_auction/services/thai_address_service.dart';
import 'package:e_auction/views/first_page/home_screen.dart';
import 'package:e_auction/views/first_page/my_products_page/edit_product_page.dart';
import 'package:e_auction/views/first_page/my_products_page/my_products_page.dart';
import 'package:e_auction/views/first_page/request_otp_page/pin_login_page.dart';
import 'package:e_auction/views/first_page/request_otp_page/pin_widgets.dart';
import 'package:e_auction/views/first_page/setting_page/profile_avatar_card.dart';
import 'package:e_auction/views/first_page/setting_page/setting_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/intl.dart';
import 'package:patrol/patrol.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../test/flows/flow_harness.dart';

const _wait = Duration(seconds: 25);
const _demoPhone = String.fromEnvironment('DEMO_PHONE', defaultValue: '0001112345');
const _demoPin = String.fromEnvironment('DEMO_PIN');

/// รูป PNG สีเรียบขนาด [size] px เขียนลงไฟล์ชั่วคราว
Future<String> _pngFile(String name, {int size = 160}) async {
  final recorder = ui.PictureRecorder();
  ui.Canvas(recorder).drawRect(ui.Rect.fromLTWH(0, 0, size.toDouble(), size.toDouble()),
      ui.Paint()..color = const ui.Color(0xFF3A7BD5));
  final image = await recorder.endRecording().toImage(size, size);
  final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
  final file = File('${Directory.systemTemp.path}/$name.png');
  await file.writeAsBytes(bytes!.buffer.asUint8List());
  return file.path;
}

void main() {
  patrolTest('ขั้น 6 · D6 บนเครื่อง: ลงขาย/แก้/ยกเลิก รูปโปรไฟล์ ที่อยู่ และสิทธิ์แอดมิน ผ่าน cm-api จริง',
      config: const PatrolTesterConfig(settlePolicy: SettlePolicy.trySettle), ($) async {
    Future<void> shot(String name) async {
      // ignore: avoid_print
      print('FLOWSHOT $name');
      await $.pump(const Duration(seconds: 3));
    }

    Future<void> until(bool Function() done, {Duration timeout = _wait}) async {
      final end = DateTime.now().add(timeout);
      while (!done() && DateTime.now().isBefore(end)) {
        await $.pump(const Duration(milliseconds: 400));
      }
    }

    final stamp = DateFormat('MMddHHmmss').format(DateTime.now());
    final title = '[TEST-CLAUDE] D6 $stamp';
    final editedTitle = '[TEST-CLAUDE] D6 แก้ชื่อ $stamp';
    final path = FlowPath(6, 'D6', 'บนเครื่อง: ลงขาย → สินค้าของฉัน → แก้ไข → ยกเลิก ทาง cm-api จริง');

    await path.step('S', 'เปิดแอป login เบอร์ทดสอบ + PIN ผ่าน cm-api จริง → หน้าแรก', () async {
      expect(CmApi.enabled, isTrue, reason: 'ต้องรันด้วย --dart-define=CM_API_BASE');
      expect(_demoPin.length, 6, reason: 'ต้องรันด้วย --dart-define-from-file=build/pin/demo.env');
      await TokenStore.instance.clear();
      final testOnError = FlutterError.onError;
      app.main();
      await $.pump(const Duration(seconds: 3));
      FlutterError.onError = testOnError;
      await $(PinLoginPage).waitUntilVisible(timeout: _wait);
      await $(PhoneTextField).$(TextField).enterText(_demoPhone);
      await $(PinTextField).$(TextField).enterText(_demoPin);
      FocusManager.instance.primaryFocus?.unfocus();
      await $.pump(const Duration(milliseconds: 500));
      await $(LoginButton).tap();
      final end = DateTime.now().add(_wait);
      while (!$(HomeScreen).exists && DateTime.now().isBefore(end)) {
        if ($('ไม่ใช้').exists) await $('ไม่ใช้').tap();
        if ($('นโยบายความเป็นส่วนตัว (PDPA)').exists) await $('ยอมรับ').tap();
        await $.pump(const Duration(milliseconds: 500));
      }
      await $.pump(const Duration(seconds: 1));
      if ($('นโยบายความเป็นส่วนตัว (PDPA)').exists) await $('ยอมรับ').tap();
      if ($('เปิดการแจ้งเตือนไหม').exists) await $('ไว้ทีหลัง').tap();
      expect($(HomeScreen).exists, isTrue);
      // สัญญาหลังแยกขาด: ลงขายต้องกรอกชื่อครบ (ไม่ครบ = 403 PROFILE_INCOMPLETE) · บัญชีทดสอบที่ยังไม่มีชื่อ
      // บันทึกชื่อด้วย service ตัวเดียวกับฟอร์ม complete_profile_dialog (PUT /biddee/me) ก่อนลงขาย
      final prefs = await SharedPreferences.getInstance();
      if (prefs.getBool(CmAuthService.profileCompleteKey) != true) {
        await const CmAuthService().saveName('ทดสอบ', 'อัตโนมัติ');
      }
      expect(prefs.getBool(CmAuthService.profileCompleteKey), isTrue, reason: 'โปรไฟล์ต้องครบก่อนลงขาย');
    });

    await path.step('CPOST', 'ลงขาย AS01 พร้อมรูป → POST /biddee/products สำเร็จ (ผู้ขายจาก token)', () async {
      final image = await _pngFile('d6_product');
      final f = DateFormat('yyyy-MM-dd HH:mm:ss');
      final now = DateTime.now();
      final data = await AddAuctionService.formatAuctionDataForAPI({
        'product_name': title,
        'description': 'สินค้าทดสอบอัตโนมัติ ลบได้',
        'starting_price': 1000,
        'min_increment': 50,
        'start_date': f.format(now.add(const Duration(days: 2))),
        'end_date': f.format(now.add(const Duration(days: 3))),
        'quotation_type_code': 'AS01',
      });
      final r = await AddAuctionService.saveAuction(auctionData: data, imageFiles: [File(image)]);
      expect(r['status'], 'success');
      final mine = await MyProductsService.getMyProducts();
      final created = mine.where((p) => p.description == title).toList();
      expect(created, hasLength(1));
      final prefs = await SharedPreferences.getInstance();
      expect('${created.single.customerId}', prefs.getString('id'), reason: 'ผู้ขายคือบัญชีที่ login (T10)');
    });

    await path.step('MP', 'สินค้าของฉัน: เห็นสินค้าที่เพิ่งลง สถานะรออนุมัติ มีปุ่มแก้ไขและยกเลิกการขาย', () async {
      app.navigatorKey.currentState!.push(MaterialPageRoute(builder: (_) => const MyProductsPage()));
      await $(title).waitUntilVisible(timeout: _wait);
      await shot('d6_my_products');
      final card = find.ancestor(of: find.text(title), matching: find.byType(Card));
      expect(find.descendant(of: card, matching: find.text('แก้ไข')), findsOneWidget);
      expect(find.descendant(of: card, matching: find.text('ยกเลิกการขาย')), findsOneWidget);
    });

    await path.step('ED', 'แก้ไขชื่อ → ยืนยัน → กลับมาเห็นชื่อใหม่ สถานะรออนุมัติ', () async {
      final card = find.ancestor(of: find.text(title), matching: find.byType(Card));
      await $.tester.tap(find.descendant(of: card, matching: find.text('แก้ไข')));
      await $(EditProductPage).waitUntilVisible(timeout: _wait);
      await $(const Key('edit_title')).enterText(editedTitle);
      FocusManager.instance.primaryFocus?.unfocus();
      await shot('d6_edit');
      await $(const Key('edit_save')).scrollTo().tap();
      await $('บันทึก').waitUntilVisible(timeout: _wait);
      await $('บันทึก').tap();
      await until(() => !$(EditProductPage).exists);
      expect($(EditProductPage).exists, isFalse, reason: 'บันทึกไม่สำเร็จ ยังอยู่หน้าแก้ไข');
      await $(editedTitle).waitUntilVisible(timeout: _wait);
      expect($(title).exists, isFalse);
    });

    await path.step('CX', 'ยกเลิกการขาย → ยืนยัน → สินค้าหายจากรายการ', () async {
      final card = find.ancestor(of: find.text(editedTitle), matching: find.byType(Card));
      await $.tester.tap(find.descendant(of: card, matching: find.text('ยกเลิกการขาย')));
      await $('ยืนยันยกเลิก').waitUntilVisible(timeout: _wait);
      await $('ยืนยันยกเลิก').tap();
      await until(() => !$(editedTitle).exists);
      expect($(editedTitle).exists, isFalse);
      final mine = await MyProductsService.getMyProducts();
      expect(mine.where((p) => p.description == editedTitle), isEmpty);
      app.navigatorKey.currentState!.pop();
      await $.pump(const Duration(seconds: 1));
    });

    // กล่องของขั้นอื่นที่ทดสอบในรอบเดียวกัน (รหัสกล่องอยู่ใน flow ขั้นนั้น)
    final av = FlowPath(2, 'D6AV', 'บนเครื่อง: ตั้งค่า → รูปโปรไฟล์ อัปโหลด/ลบ ทาง cm-api จริง');
    final addr = FlowPath(4, 'D6ADDR', 'บนเครื่อง: จังหวัด/อำเภอ/ตำบล จาก cm-api จริง');
    final adm = FlowPath(6, 'D6ADM', 'บนเครื่อง: หน้าอนุมัติใช้สิทธิ์จากเซิร์ฟเวอร์ (B2)');

    await av.step('AV', 'ตั้งค่า: อัปโหลดรูปโปรไฟล์ (เซิร์ฟเวอร์ตัด/ย่อ) เห็นรูปจาก avatar_url แล้วลบคืน', () async {
      final image = await _pngFile('d6_avatar', size: 200);
      ProfileAvatarCard.pickImage = (_) async => image;
      app.navigatorKey.currentState!.push(MaterialPageRoute(builder: (_) => SettingPage()));
      await $(const Key('profile_avatar')).waitUntilVisible(timeout: _wait);
      await $(const Key('profile_avatar')).tap();
      await $('เลือกจากคลังรูป').tap();
      await $('เปลี่ยนรูปโปรไฟล์').waitUntilVisible(timeout: _wait);
      final prefs = await SharedPreferences.getInstance();
      final url = prefs.getString('profile_picture') ?? '';
      expect(url, contains('/biddee/avatars/'));
      await $.pump(const Duration(seconds: 2));
      await shot('d6_avatar');
      await $(const Key('profile_avatar')).tap();
      await $('ลบรูปโปรไฟล์').tap();
      await $('ลบรูป').tap();
      await $('เพิ่มรูปโปรไฟล์').waitUntilVisible(timeout: _wait);
      expect(prefs.getString('profile_picture'), '');
      app.navigatorKey.currentState!.pop();
      await $.pump(const Duration(seconds: 1));
    });

    await addr.step('ADDR', 'จังหวัด/อำเภอ/ตำบล จาก /core/thai-addresses: 77 จังหวัด มีรหัสไปรษณีย์ 5 หลัก', () async {
      ThaiAddressService.resetMemory();
      final tree = await ThaiAddressService.load();
      expect(tree.length, 77);
      final sub = ((tree.first['districts'] as List).first as Map)['sub_districts'] as List;
      expect('${(sub.first as Map)['zip_code']}', matches(RegExp(r'^\d{5}$')));
    });

    await adm.step('CAD', 'หน้าอนุมัติ: สิทธิ์ตามเซิร์ฟเวอร์ (แอดมินเห็นรายการ · ไม่ใช่แอดมินได้ข้อความไม่มีสิทธิ์)', () async {
      final prefs = await SharedPreferences.getInstance();
      final isAdmin = prefs.getBool('is_admin') ?? false;
      final r = await ProductApprovalService.defaultInstance().getPendingProducts(status: '0');
      if (isAdmin) {
        expect(r.status, 'success');
      } else {
        expect(r.status, 'error', reason: 'บัญชีทั่วไปต้องถูกเซิร์ฟเวอร์ปฏิเสธ (B2)');
        expect(r.message, isNotEmpty);
      }
    }, note: 'บัญชีทดสอบไม่ใช่แอดมิน: ตรวจว่าเซิร์ฟเวอร์ปฏิเสธ');
  });
}
