import 'package:e_auction/core/cm_api.dart';
import 'package:e_auction/views/first_page/widgets/dev_server_banner.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// แถบเตือน "ทดสอบ · เซิร์ฟเวอร์ dev" แสดงเฉพาะ build ที่ชี้ cm-api ตัว dev
void main() {
  late String saved;
  setUp(() => saved = CmApi.baseUrl);
  tearDown(() => CmApi.baseUrl = saved);

  Widget app() => MaterialApp(
        builder: (context, child) => DevServerBanner(child: child!),
        home: Scaffold(
          appBar: AppBar(title: const Text('หน้าแรก')),
          body: const Center(child: Text('เนื้อหา')),
        ),
      );

  group('CmApi.isDevServer', () {
    test('ตัว dev และเครื่องนักพัฒนา = true', () {
      for (final url in [
        'https://dev.cm-mecustomers.com/cm-api/api/v1',
        'http://localhost:8088/api/v1',
        'http://127.0.0.1:8088/api/v1',
      ]) {
        CmApi.baseUrl = url;
        expect(CmApi.isDevServer, isTrue, reason: url);
      }
    });

    test('ตัวจริงหรือไม่ใส่ค่า = false', () {
      for (final url in ['https://www.cm-mecustomers.com/cm-api/api/v1', '']) {
        CmApi.baseUrl = url;
        expect(CmApi.isDevServer, isFalse, reason: url);
      }
    });
  });

  testWidgets('ชี้ตัว dev: แสดงแถบ และแถบหัวอยู่ใต้แถบ ไม่ถูกทับ', (tester) async {
    CmApi.baseUrl = 'https://dev.cm-mecustomers.com/cm-api/api/v1';
    await tester.pumpWidget(app());
    expect(find.text(DevServerBanner.label), findsOneWidget);
    final banner = tester.getRect(find.byKey(const ValueKey('dev_server_banner')));
    final appBar = tester.getRect(find.byType(AppBar));
    expect(appBar.top, greaterThanOrEqualTo(banner.bottom));
    expect(find.text('เนื้อหา'), findsOneWidget);
  });

  testWidgets('ชี้ตัวจริง: ไม่แสดงแถบ', (tester) async {
    CmApi.baseUrl = 'https://www.cm-mecustomers.com/cm-api/api/v1';
    await tester.pumpWidget(app());
    expect(find.text(DevServerBanner.label), findsNothing);
    expect(tester.getRect(find.byType(AppBar)).top, 0);
  });

  testWidgets('ไม่ใส่ CM_API_BASE: ไม่แสดงแถบ', (tester) async {
    CmApi.baseUrl = '';
    await tester.pumpWidget(app());
    expect(find.text(DevServerBanner.label), findsNothing);
  });
}
