// AdminPagedList (หน้าบันทึกระบบในเมนูแอดมิน): ดึงลงรีเฟรชระหว่างที่หน้าถัดไปยังโหลดค้าง
// ผลของหน้าถัดไปจากรอบก่อนต้องถูกทิ้ง ไม่ต่อท้ายรายการใหม่จนแถวซ้ำ
import 'dart:async';

import 'package:e_auction/services/admin/admin_log_service.dart';
import 'package:e_auction/views/first_page/admin_dashboard/admin_log_widgets.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('รีเฟรชระหว่างโหลดหน้า 2 ค้าง: ผลหน้า 2 ของรอบเก่าไม่ต่อท้ายรายการใหม่', (tester) async {
    // คำขอหน้า 2 แต่ละครั้งได้ Completer ของตัวเอง (ครั้งแรก = ของรอบก่อนรีเฟรช)
    final page2 = <Completer<LogPage<int>>>[];
    var page1Calls = 0;
    Future<LogPage<int>> load(int page) async {
      if (page == 1) {
        page1Calls++;
        return LogPage(List.generate(3, (i) => i), page: 1, perPage: 3);
      }
      final c = Completer<LogPage<int>>();
      page2.add(c);
      return c.future;
    }

    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: AdminPagedList<int>(
          load: load,
          emptyText: 'ว่าง',
          itemBuilder: (context, n) => SizedBox(height: 60, child: Text('แถว $n', key: ValueKey('row-$n'))),
        ),
      ),
    ));
    await tester.pump();
    await tester.pump();
    expect(page1Calls, 1);
    // ครบ perPage → มีแถวท้าย "กำลังโหลดเพิ่ม" แล้วเริ่มขอหน้า 2 (ค้างไว้)
    expect(find.byKey(const ValueKey('log-load-more')), findsOneWidget);
    await tester.pump();
    expect(page2, hasLength(1));

    // ดึงลงรีเฟรช → โหลดหน้า 1 ใหม่
    await tester.fling(find.byType(ListView), const Offset(0, 400), 1500);
    // (มีแถบโหลดหมุนอยู่ pumpAndSettle ไม่จบ จึงเดินเวลาเอง)
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    await tester.pump(const Duration(seconds: 1));
    await tester.pump(const Duration(seconds: 1));
    expect(page1Calls, 2);

    // หน้า 2 ของรอบเก่าตอบช้า → ต้องไม่ถูกต่อท้าย
    page2.first.complete(LogPage([100, 101], page: 2, perPage: 3));
    await tester.pump();
    await tester.pump();
    expect(find.byKey(const ValueKey('row-100')), findsNothing);
    expect(find.byKey(const ValueKey('row-0')), findsOneWidget);
    // หน้า 2 ของรอบใหม่ยังต่อท้ายได้ตามปกติ
    if (page2.length > 1) {
      page2.last.complete(LogPage([200], page: 2, perPage: 3));
      await tester.pump();
      await tester.pump();
      expect(find.byKey(const ValueKey('row-200')), findsOneWidget);
    }
  });
}
