// L3 วัดความลื่นบนเครื่องจริง (patrol --profile): เก็บเวลาวาดแต่ละเฟรมตอนเลื่อนหน้าแรกและเปิดหน้าประมูล
// ใช้ทางเดิม (ไม่ใส่ CM_API_BASE) ใส่บัญชีทดลอง 0001112345 ลงเครื่องก่อนเปิดแอป ไม่ต้องขอ OTP · อ่านอย่างเดียว
// ผลพิมพ์เป็นบรรทัด PERF {...} ใน log ของเครื่อง (logcat / log ของ simulator)

import 'dart:convert';

import 'package:e_auction/core/token_store.dart';
import 'package:e_auction/main.dart' as app;
import 'package:e_auction/utils/user_data_manager.dart';
import 'package:e_auction/views/first_page/home_screen.dart';
import 'package:e_auction/views/first_page/widget_home_cm/current_auction_card.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:patrol/patrol.dart';

const _wait = Duration(seconds: 25);

/// สรุปเวลาวาด (ms) ของช่วงหนึ่ง
Map<String, Object> _summary(String name, List<FrameTiming> frames) {
  double ms(Duration d) => d.inMicroseconds / 1000;
  List<double> sorted(Iterable<double> v) => v.toList()..sort();
  double pct(List<double> v, double p) => v.isEmpty ? 0 : v[((v.length - 1) * p).round()];
  final build = sorted(frames.map((f) => ms(f.buildDuration)));
  final raster = sorted(frames.map((f) => ms(f.rasterDuration)));
  final total = sorted(frames.map((f) => ms(f.totalSpan)));
  final slow = frames.where((f) => ms(f.buildDuration) > 16.7 || ms(f.rasterDuration) > 16.7).length;
  String r(double v) => v.toStringAsFixed(1);
  return {
    'name': name,
    'mode': kProfileMode ? 'profile' : (kReleaseMode ? 'release' : 'debug'),
    'frames': frames.length,
    'slow_frames': slow,
    'slow_pct': frames.isEmpty ? '0' : (slow * 100 / frames.length).toStringAsFixed(1),
    'build_p50': r(pct(build, .5)), 'build_p90': r(pct(build, .9)), 'build_p99': r(pct(build, .99)),
    'raster_p50': r(pct(raster, .5)), 'raster_p90': r(pct(raster, .9)), 'raster_p99': r(pct(raster, .99)),
    'total_p90': r(pct(total, .9)),
  };
}

void main() {
  patrolTest('L3 บนเครื่อง: วัดเวลาวาดเฟรมหน้าแรกและหน้าประมูล',
      config: const PatrolTesterConfig(settlePolicy: SettlePolicy.trySettle), ($) async {
    final frames = <FrameTiming>[];
    void collect(List<FrameTiming> t) => frames.addAll(t);

    Future<void> measure(String name, Future<void> Function() body) async {
      await $.pump(const Duration(milliseconds: 500));
      frames.clear();
      SchedulerBinding.instance.addTimingsCallback(collect);
      await body();
      await $.pump(const Duration(seconds: 1)); // ให้ระบบส่งเวลาของเฟรมสุดท้ายมาครบ
      SchedulerBinding.instance.removeTimingsCallback(collect);
      // ignore: avoid_print
      print('PERF ${jsonEncode(_summary(name, List.of(frames)))}');
    }

    await TokenStore.instance.clear();
    // ใส่บัญชีทดลอง (แบบเดียวกับที่หน้า login ทางเดิมบันทึก) ให้เปิดแอปแล้วเข้าหน้าแรกเลย
    await UserDataManager.saveUserData({
      'phone_number': '0001112345',
      'token_otp': 'demo_token',
      'id': 'APPLE_TEST_ID',
      'role': 'customer',
      'is_admin': false,
      'name': 'Demo User',
    });
    final testOnError = FlutterError.onError;
    app.main();
    await $.pump(const Duration(seconds: 3));
    FlutterError.onError = testOnError;
    // หลัง login อาจมีหน้า PDPA / หน้าอธิบายการแจ้งเตือนขึ้นก่อน กดผ่านจนเห็นการ์ดประมูล
    final until = DateTime.now().add(_wait);
    while (!$(CurrentAuctionCard).exists && DateTime.now().isBefore(until)) {
      await $.pump(const Duration(milliseconds: 500));
      for (final label in ['ยอมรับ', 'ไว้ทีหลัง']) {
        if ($(label).exists) await $(label).tap();
      }
    }
    expect($(HomeScreen).exists, isTrue);
    await $(CurrentAuctionCard).waitUntilVisible(timeout: _wait);
    await $.pump(const Duration(seconds: 3)); // ให้รูปโหลด

    await measure('หน้าแรก: เลื่อนรายการลง-ขึ้น', () async {
      final list = find.byType(Scrollable).first;
      for (var i = 0; i < 4; i++) {
        await $.tester.fling(list, const Offset(0, -600), 2500);
        await $.pump(const Duration(milliseconds: 900));
      }
      for (var i = 0; i < 4; i++) {
        await $.tester.fling(list, const Offset(0, 600), 2500);
        await $.pump(const Duration(milliseconds: 900));
      }
    });

    await measure('หน้าประมูล: เปิดแล้วนับถอยหลัง 5 วิ', () async {
      await $(CurrentAuctionCard).first.tap();
      for (var i = 0; i < 50; i++) {
        await $.pump(const Duration(milliseconds: 100));
      }
    });
  });
}
