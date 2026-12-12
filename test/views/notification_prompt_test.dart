import 'package:e_auction/views/first_page/widget_home_cm/notification_prompt.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// เปิดหน้าอธิบายแล้วคืนค่าที่ผู้ใช้เลือก
Future<bool?> openSheet(WidgetTester tester, String tap) async {
  bool? result;
  await tester.pumpWidget(MaterialApp(
    home: Builder(
      builder: (context) => TextButton(
        onPressed: () async {
          result = await showModalBottomSheet<bool>(
            context: context,
            isScrollControlled: true, // เหมือนที่แอปเปิดจริง
            builder: (_) => const NotificationExplainSheet(),
          );
        },
        child: const Text('open'),
      ),
    ),
  ));
  await tester.tap(find.text('open'));
  await tester.pumpAndSettle();
  expect(find.text('ใกล้ปิดประมูล'), findsOneWidget);
  expect(find.text('ประกาศผู้ชนะ'), findsOneWidget);
  expect(find.text('ผลอนุมัติสินค้า'), findsOneWidget);
  await tester.tap(find.text(tap));
  await tester.pumpAndSettle();
  return result;
}

void main() {
  testWidgets('กดเปิดแจ้งเตือน คืน true', (tester) async {
    expect(await openSheet(tester, 'เปิดแจ้งเตือน'), isTrue);
  });

  testWidgets('กดไว้ทีหลัง คืน false', (tester) async {
    expect(await openSheet(tester, 'ไว้ทีหลัง'), isFalse);
  });
}
