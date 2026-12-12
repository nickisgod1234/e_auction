// S1 บนเครื่อง: ตัวเชื่อมต่อกลาง (ApiClient.raw) ที่ service เดิมใช้ ต้องต่อเซิร์ฟเวอร์จริงได้ และต้องปฏิเสธใบรับรองปลอม
// อ่านอย่างเดียว ไม่เขียนข้อมูลบนเซิร์ฟเวอร์ · ใช้ได้ทั้งทางเดิม (build สโตร์) ไม่ต้องเปิด cm-api
import 'dart:io';

import 'package:e_auction/core/api_client.dart';
import 'package:e_auction/services/add_auction_service/add_auction_service.dart';
import 'package:e_auction/services/customer_stats_service.dart';
import 'package:e_auction/services/product_service.dart';
import 'package:e_auction/views/config/config_prod.dart';
import 'package:e_auction/services/winner_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:patrol/patrol.dart';

import '../test/flows/flow_harness.dart';

void main() {
  patrolTest('S1 บนเครื่อง: ตัวเชื่อมต่อกลางตรวจใบรับรองและต่อเซิร์ฟเวอร์จริงได้', ($) async {
    final path = FlowPath(0, 'S1', 'บนเครื่อง: ตรวจใบรับรอง + https ทุกจุด (S1 S2)');
    final raw = ApiClient.instance.raw;

    await path.step('ERP', 'อ่านรายการผู้ชนะจาก ERP (winner_service) ได้', () async {
      final res = await raw.get(Uri.parse('${WinnerService.baseUrl}?action=get_all_winners'));
      expect(res.statusCode, 200);
    });
    await path.step('HTTPS', 'อ่านสถิติลูกค้าทาง https (customer_stats_service) ผ่านการตรวจใบรับรอง', () async {
      final res = await raw.get(Uri.parse('${CustomerStatsService.baseUrl}/customer_stats.php'));
      expect(res.statusCode, lessThan(500));
    });
    await path.step('IMG', 'โหลดรูปสินค้าจริงลงไฟล์ (AddAuctionService.downloadImage ตอนลงสินค้าซ้ำ)', () async {
      final list = await ProductService(baseUrl: Config.apiUrlAuction).getAllQuotations() ?? [];
      final url = list
          .map((q) => ProductService(baseUrl: Config.apiUrlAuction).convertToAppFormat(q)['image']?.toString() ?? '')
          .firstWhere((u) => u.startsWith('http'), orElse: () => '');
      expect(url, isNotEmpty, reason: 'ไม่มีสินค้าที่มีรูป');
      final file = await AddAuctionService.downloadImage(url);
      expect(file, isNotNull);
      expect(file!.lengthSync(), greaterThan(0));
    });
    await path.step('TLS', 'S2: ERP และรูปสินค้าเป็น https ทั้งหมด (เดิม Android ใช้ http)', () async {
      expect(WinnerService.baseUrl, startsWith('https://'));
      expect(Config.erpBaseUrl, startsWith('https://'));
      final list = await ProductService(baseUrl: Config.apiUrlAuction).getAllQuotations() ?? [];
      expect(list, isNotEmpty, reason: 'อ่านรายการประมูลทาง https ไม่ได้');
      final urls = list
          .map((q) => ProductService(baseUrl: Config.apiUrlAuction).convertToAppFormat(q)['image']?.toString() ?? '')
          .where((u) => u.startsWith('http'));
      expect(urls.where((u) => !u.startsWith('https://')), isEmpty);
    });
    await path.step('F3', 'F2/F3: service ทางเดิมที่ย้ายมาใช้ตัวเชื่อมต่อกลาง อ่านประเภทประมูลจาก ERP จริงได้ (AddAuctionService)', () async {
      final types = await AddAuctionService.loadQuotationTypes();
      expect(types.map((t) => t['code']), contains('AS01'));
    });
    await path.step('FAKE','ใบรับรองปลอม (self-signed) ต้องถูกปฏิเสธ', () async {
      await expectLater(raw.get(Uri.parse('https://self-signed.badssl.com/')),
          throwsA(isA<HandshakeException>()));
    });
  });
}
