// ลงขายสินค้า (ขั้น 6 ⚠1): ส่งวันเวลา ตรวจวันจบหลังวันเริ่ม และขั้นต่ำต้องกรอกเอง
import 'dart:io';

import 'package:e_auction/core/api_client.dart';
import 'package:e_auction/core/server_clock.dart';
import 'package:e_auction/services/add_auction_service/add_auction_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:intl/intl.dart';

String _fmt(DateTime d) => DateFormat('yyyy-MM-dd HH:mm:ss').format(d);

Map<String, dynamic> _form({String type = 'AS01', Object? inc = 50, Duration start = const Duration(hours: 1), Duration end = const Duration(hours: 5)}) {
  final now = DateTime.now();
  return {
    'product_name': 'นาฬิกา',
    'description': 'สภาพดี',
    'starting_price': 1000,
    'min_increment': inc,
    'start_date': _fmt(now.add(start)),
    'end_date': _fmt(now.add(end)),
    'purchase_order_type_id': '3',
    'quotation_type_code': type,
    if (type == 'AS03') 'max_quantity_available': 10,
  };
}

void main() {
  tearDown(() => ServerClock.offset = Duration.zero);

  Map<String, String> errors(Map<String, dynamic> data) =>
      AddAuctionService.validateAuctionData(data)['errors'] as Map<String, String>;

  test('ข้อมูลครบและถูกต้อง ผ่าน', () {
    expect(errors(_form()), isEmpty);
    expect(errors(_form(type: 'AS03', inc: 0)), isEmpty, reason: 'AS03 ไม่ต้องมีขั้นต่ำ');
  });

  test('วันจบต้องหลังวันเริ่ม (นับถึงเวลา ไม่ใช่แค่วันที่)', () {
    expect(errors(_form(start: const Duration(hours: 3), end: const Duration(hours: 2))), contains('end_date'));
    expect(errors(_form(start: const Duration(hours: 2), end: const Duration(hours: 2))), contains('end_date'));
  });

  test('วันเริ่มย้อนหลังไม่ได้ (เวลาเซิร์ฟเวอร์)', () {
    expect(errors(_form(start: const Duration(hours: -2))), contains('start_date'));
    ServerClock.offset = const Duration(hours: -3); // เครื่องเร็วไป 3 ชม. ที่จริงยังไม่ย้อนหลัง
    expect(errors(_form(start: const Duration(hours: -2))), isNot(contains('start_date')));
  });

  test('AS01/AS02 ไม่กรอกขั้นต่ำ ไม่ผ่าน (เดิมกลายเป็น 100 เอง)', () {
    expect(errors(_form(inc: 0)), contains('min_increment'));
    expect(errors(_form(inc: '')), contains('min_increment'));
  });

  test('ส่งรหัสผู้ใช้ระบบและผู้ขายของ ERP ตามค่าเริ่มต้นของ ERP พร้อม customer_id', () async {
    final data = await AddAuctionService.formatAuctionDataForAPI(_form());
    expect(data['created_by'], AddAuctionService.erpAppUserId);
    expect(data['vendor_id'], AddAuctionService.erpCloudmateVendorId);
    expect(data['start_date'], matches(RegExp(r'^\d{4}-\d\d-\d\d \d\d:\d\d:\d\d$')));
  });

  group('downloadImage (ลงสินค้าซ้ำ: โหลดรูปเดิมผ่านตัวเชื่อมต่อกลาง)', () {
    late Directory dir;
    setUp(() => dir = Directory.systemTemp.createTempSync('dl'));
    tearDown(() {
      dir.deleteSync(recursive: true);
      ApiClient.instance = ApiClient();
    });

    test('โหลดได้: เขียนไฟล์ตามนามสกุลเดิม', () async {
      ApiClient.instance = ApiClient(client: MockClient((_) async => http.Response.bytes([1, 2, 3], 200)));
      final file = await AddAuctionService.downloadImage('https://x.test/img/a.png?v=1', dir: dir);
      expect(file!.path, endsWith('.png'));
      expect(file.readAsBytesSync(), [1, 2, 3]);
    });

    test('URL ว่าง / รูปตัวอย่าง / ไม่ใช่ http ไม่เรียกเซิร์ฟเวอร์', () async {
      var calls = 0;
      ApiClient.instance = ApiClient(client: MockClient((_) async {
        calls++;
        return http.Response('', 200);
      }));
      for (final url in ['', 'assets/images/noimage.jpg', 'file:///a.jpg']) {
        expect(await AddAuctionService.downloadImage(url, dir: dir), isNull);
      }
      expect(calls, 0);
    });

    test('เซิร์ฟเวอร์ตอบ 404 คืน null', () async {
      ApiClient.instance = ApiClient(client: MockClient((_) async => http.Response('', 404)));
      expect(await AddAuctionService.downloadImage('https://x.test/a.jpg', dir: dir), isNull);
    });
  });
}
