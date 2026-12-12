// flow test ขั้น 5 บนเครื่องจริง (patrol): จอง AS03 จริง 1 ชิ้นผ่านหน้าจอ กับ cm-api ตัว dev
// ใช้ประมูลทดสอบ "[TEST-CLAUDE] จองทดสอบ D5" (cm-api: php artisan biddee:dev-fixtures · 100000 ชิ้น ราคาเหมา 10 จองซ้ำได้หลายรอบ)
// ห้ามรันกับตัวจริง: CM_API_BASE เป็น www.cm-mecustomers.com = ล้มพร้อมเหตุผล (flow_5_device_test.dart ไม่จองจริงเพราะเคยรันกับตัวจริง)
// ต้องรันด้วย --dart-define=CM_API_BASE=... และ --dart-define-from-file=build/pin/demo.env (tool/dev_device_tests.sh d5b)

import 'package:e_auction/core/cm_api.dart';
import 'package:e_auction/core/token_store.dart';
import 'package:e_auction/main.dart' as app;
import 'package:e_auction/services/auction_cm.dart';
import 'package:e_auction/services/push_router.dart';
import 'package:e_auction/views/first_page/auction_page/quantity_reduction_auction_detail_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:patrol/patrol.dart';

import '../test/flows/flow_harness.dart';
import 'support/test_login.dart';

const _wait = Duration(seconds: 20);
const _title = '[TEST-CLAUDE] จองทดสอบ D5';

/// รอจนเจอ [finder] (pump ทีละน้อย เพราะหน้า AS03 มีตัวนับเวลา ไม่ settle)
Future<bool> _waitFor(PatrolIntegrationTester $, Finder finder, Duration timeout) async {
  final end = DateTime.now().add(timeout);
  while (finder.evaluate().isEmpty && DateTime.now().isBefore(end)) {
    await $.pump(const Duration(milliseconds: 300));
  }
  return finder.evaluate().isNotEmpty;
}

void main() {
  patrolTest('ขั้น 5 · D5B บนเครื่อง: จอง AS03 จริง 1 ชิ้นกับตัว dev',
      config: const PatrolTesterConfig(settlePolicy: SettlePolicy.trySettle), ($) async {
    final path = FlowPath(5, 'D5B', 'บนเครื่อง: จอง AS03 จริง 1 ชิ้น (ตัว dev)');
    var id = '';
    var total = 0;
    var reservedBefore = 0;

    await path.step('A', 'login บัญชีทดสอบผ่าน cm-api ตัว dev (ตัวจริง = หยุด)', () async {
      expect(CmApi.enabled, isTrue, reason: 'ต้องรันด้วย --dart-define=CM_API_BASE');
      expect(CmApi.baseUrl.contains('www.cm-mecustomers.com'), isFalse,
          reason: 'd5b จองจริง ห้ามรันกับตัวจริง (www.cm-mecustomers.com) ใช้ tool/dev_device_tests.sh d5b');
      await TokenStore.instance.clear();
      final testOnError = FlutterError.onError;
      app.main();
      await $.pump(const Duration(seconds: 3));
      FlutterError.onError = testOnError;
      await loginTestAccount($, timeout: _wait);
    });

    await path.step('O', 'หาประมูลทดสอบจาก cm-api แล้วเปิดหน้าประมูลลดจำนวนผ่านทางเปิดของแอป', () async {
      final rows = await CmApi.call('GET', '/biddee/auctions?state=live&type=AS03&q=${Uri.encodeQueryComponent(_title)}');
      final match = (rows is List ? rows : const []).whereType<Map>().where((r) => r['title'] == _title).toList();
      expect(match, isNotEmpty, reason: 'ไม่พบ "$_title" ที่เปิดอยู่ · รัน php artisan biddee:dev-fixtures บน cm-api ก่อน');
      id = '${match.first['id']}';
      final before = await AuctionCm.detail(id);
      total = (before['max_quantity_available'] as num).toInt();
      reservedBefore = (before['current_quantity_sold'] as num).toInt();
      expect(total - reservedBefore, greaterThan(0), reason: 'ประมูลทดสอบจองหมดแล้ว รัน biddee:dev-fixtures ใหม่');
      // ทางเดียวกับแตะแจ้งเตือน "จองครบแล้ว" (reservation_result → หน้าประมูล)
      await PushRouter.open({'type': 'reservation_result', 'auction_id': id});
      await $(QuantityReductionAuctionDetailPage).waitUntilVisible(timeout: _wait);
    });

    await path.step('R', 'แสดงจำนวนที่เหลือจากเซิร์ฟเวอร์', () async {
      final remaining = find.textContaining('เหลือ ${total - reservedBefore} จาก $total');
      expect(await _waitFor($, remaining, _wait), isTrue, reason: 'ต้องเห็น "เหลือ ${total - reservedBefore} จาก $total รายการ"');
    });

    await path.step('BK', 'กดเข้าร่วมการจอง ใส่จำนวน 1 กดจองเลย รอนับถอยหลัง 15 วิ แล้วจองสำเร็จ', () async {
      await $(RegExp('เข้าร่วมการจอง|จองเพิ่ม')).tap();
      final dialogOpened = await _waitFor($, find.text('จองเลย'), _wait);
      if (!dialogOpened && find.textContaining('กรอกชื่อก่อน').evaluate().isNotEmpty) {
        fail('บัญชีทดสอบบน dev ยังกรอกโปรไฟล์ไม่ครบ จองไม่ได้ (เข้าแอปกรอกชื่อ/ที่อยู่ก่อน)');
      }
      expect(dialogOpened, isTrue, reason: 'ต้องเปิดหน้าต่างจอง');
      await $(AlertDialog).$(TextField).enterText('1');
      FocusManager.instance.primaryFocus?.unfocus();
      await $.pump(const Duration(milliseconds: 500));
      await $('จองเลย').tap();
      final ok = find.textContaining('จองสินค้าสำเร็จ');
      final failed = find.textContaining('จองไม่สำเร็จ');
      final end = DateTime.now().add(const Duration(seconds: 45));
      while (ok.evaluate().isEmpty && failed.evaluate().isEmpty && DateTime.now().isBefore(end)) {
        await $.pump(const Duration(milliseconds: 300));
      }
      if (failed.evaluate().isNotEmpty) {
        fail((failed.evaluate().first.widget as Text).data ?? 'จองไม่สำเร็จ');
      }
      expect(ok, findsWidgets, reason: 'ต้องเห็นข้อความ จองสินค้าสำเร็จ ภายใน 45 วิ (นับถอยหลัง 15 วิ)');
    });

    await path.step('V', 'เซิร์ฟเวอร์นับการจองเพิ่ม 1 · หน้าจอบอกยอดเหลือใหม่และปุ่มจองเพิ่ม', () async {
      final after = await AuctionCm.detail(id);
      final reservedAfter = (after['current_quantity_sold'] as num).toInt();
      expect(reservedAfter, greaterThanOrEqualTo(reservedBefore + 1), reason: 'quantity_reserved ต้องเพิ่มอย่างน้อย 1');
      final remaining = find.textContaining('เหลือ ${total - reservedAfter} จาก $total');
      expect(await _waitFor($, remaining, _wait), isTrue, reason: 'หน้าจอต้องบอก "เหลือ ${total - reservedAfter} จาก $total"');
      expect(await _waitFor($, find.textContaining('จองเพิ่ม (จองแล้ว'), _wait), isTrue,
          reason: 'ปุ่มต้องเปลี่ยนเป็น จองเพิ่ม (จองแล้ว N รายการ)');
    });
  });
}
