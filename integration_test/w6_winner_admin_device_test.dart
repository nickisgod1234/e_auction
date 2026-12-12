// หน้าตรวจสอบผู้ชนะของแอดมินบนเครื่องจริง (patrol) ทาง cm-api dev: อ่านจาก GET /biddee/admin/winners · อ่านอย่างเดียว
// ต้องรันด้วย --dart-define=CM_API_BASE=... และ --dart-define-from-file=build/pin/demo.env
// (DEVICE_TEST=integration_test/w6_winner_admin_device_test.dart tool/flow_test.sh 6 device)
//
// บัญชีทดสอบ (ผู้ขายของประมูล [TEST-CLAUDE] 416/417/418) ไม่ใช่แอดมินบนเซิร์ฟเวอร์ → ตรวจว่าเซิร์ฟเวอร์ปฏิเสธ
// และหน้าจอบอกข้อความไทย ไม่ถอยไปอ่าน ERP เดิม · ถ้ารันด้วยบัญชีแอดมิน ตรวจว่าเห็นผู้ชนะของ 416/417/418

import 'package:e_auction/core/app_error.dart';
import 'package:e_auction/core/cm_api.dart';
import 'package:e_auction/core/token_store.dart';
import 'package:e_auction/main.dart' as app;
import 'package:e_auction/services/winner_service.dart';
import 'package:e_auction/views/first_page/admin_dashboard/winner_management_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:patrol/patrol.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../test/flows/flow_harness.dart';
import 'support/test_login.dart';

const _wait = Duration(seconds: 20);

void main() {
  patrolTest('ขั้น 6 · D6WIN บนเครื่อง: หน้าตรวจสอบผู้ชนะอ่านจาก cm-api',
      config: const PatrolTesterConfig(settlePolicy: SettlePolicy.trySettle), ($) async {
    final path = FlowPath(6, 'D6WIN', 'บนเครื่อง: หน้าตรวจสอบผู้ชนะอ่านจาก /biddee/admin/winners (สิทธิ์ตามเซิร์ฟเวอร์)');
    var isAdmin = false;

    await path.step('ADMQ', 'login บัญชีทดสอบผ่าน cm-api จริง · สิทธิ์แอดมินมาจากเซิร์ฟเวอร์', () async {
      expect(CmApi.enabled, isTrue, reason: 'ต้องรันด้วย --dart-define=CM_API_BASE');
      await TokenStore.instance.clear();
      final testOnError = FlutterError.onError;
      app.main();
      await $.pump(const Duration(seconds: 3));
      FlutterError.onError = testOnError;
      await loginTestAccount($, timeout: _wait);
      isAdmin = (await SharedPreferences.getInstance()).getBool('is_admin') ?? false;
    });

    await path.step('CWIN', 'ผู้ชนะ: แอดมินเห็นผู้ชนะ 416/417/418 · ไม่ใช่แอดมินเซิร์ฟเวอร์ปฏิเสธ (403) หน้าจอบอกข้อความไทย รายการว่าง', () async {
      if (isAdmin) {
        final r = await WinnerService.getAllWinners();
        final ids = (r['data'] as List).map((e) => '${(e as Map)['quotation_more_information_id']}').toSet();
        expect(ids, containsAll(['416', '417', '418']));
      } else {
        Object? error;
        try {
          await WinnerService.getAllWinners();
        } catch (e) {
          error = e;
        }
        expect(error, isA<AppError>(), reason: 'บัญชีทั่วไปต้องถูกเซิร์ฟเวอร์ปฏิเสธ ไม่ใช่ได้รายการจาก ERP เดิม');
        expect(AppError.from(error!).message, contains('ผู้ดูแลระบบ'));
      }

      app.navigatorKey.currentState!.push(MaterialPageRoute(builder: (_) => const WinnerManagementPage()));
      await $('ตรวจสอบผู้ชนะ').waitUntilVisible(timeout: _wait);
      final done = isAdmin ? find.textContaining('ผู้ชนะ:') : find.textContaining('ผู้ดูแลระบบ');
      final end = DateTime.now().add(_wait);
      while (done.evaluate().isEmpty && DateTime.now().isBefore(end)) {
        await $.pump(const Duration(milliseconds: 400));
      }
      expect(done, findsWidgets);
      if (!isAdmin) expect(find.text('ประกาศแล้ว (0)'), findsOneWidget);
      // ignore: avoid_print
      print('FLOWSHOT d6_winners');
      await $.pump(const Duration(seconds: 3));
      app.navigatorKey.currentState!.pop();
      await $.pump(const Duration(seconds: 1));
    }, note: 'บัญชีทดสอบไม่ใช่แอดมิน: ตรวจทางถูกปฏิเสธ · ข้อมูลจริงของ 416/417/418 ตรวจด้วย controller บน cm-api dev');
  });
}
