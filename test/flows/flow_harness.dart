// โครงของ flow test: test เดินตามเส้นทางใน flow ของแผนภาพ (docs/diagrams/biddee-diagrams.html) ทีละกล่อง
//
// - flowTest(ขั้น, รหัสเส้นทาง, ชื่อ, ...) = test 1 ตัวต่อ 1 เส้นทาง
// - path.step('รหัสกล่อง', 'สิ่งที่คาดว่าจะเห็น', ...) = ตรวจ 1 กล่อง รหัสต้องตรงกับรหัสกล่องใน mermaid
// - ทุก step พิมพ์บรรทัด FLOWSTEP {...} ให้ tool/flow_report.dart อ่านไปวาดรายงานระบายสี
// - ถ้า step ไหนผิด เส้นทางนั้นหยุดตรงนั้น กล่องถัดไปจะเป็นสีเทา (ยังไม่ได้ตรวจ)

import 'dart:convert';

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

class FlowPath {
  FlowPath(this.flow, this.id, this.title);

  final int flow;
  final String id;
  final String title;
  bool _titled = false;

  /// ตรวจ 1 กล่องใน flow · [note] = หมายเหตุที่จะขึ้นในรายงาน เช่น ตรวจแบบจำลอง
  Future<void> step(String node, String expect, Future<void> Function() check,
      {String? note}) async {
    try {
      await check();
      _emit(node, expect, true, note: note);
    } catch (e) {
      _emit(node, expect, false, note: note, error: _short('$e'));
      rethrow;
    }
  }

  void _emit(String node, String expect, bool ok, {String? note, String? error}) {
    final line = 'FLOWSTEP ${jsonEncode({
          'flow': flow,
          'path': id,
          // ใส่ชื่อเส้นทางแค่บรรทัดแรก ให้บรรทัดสั้น (log ของ iOS ตัดข้อความที่ยาวเกิน 1024 ไบต์)
          if (!_titled) 'title': title,
          'node': node,
          'expect': expect,
          'ok': ok,
          if (note != null) 'note': note,
          if (error != null) 'error': error,
        })}';
    _titled = true;
    // ignore: avoid_print
    print(line);
  }

  static String _short(String s) {
    final lines = s.split('\n').map((l) => l.trim()).where((l) => l.isNotEmpty);
    final text = lines.take(6).join(' · ');
    return text.length > 300 ? '${text.substring(0, 300)}…' : text;
  }
}

/// test 1 ตัว = 1 เส้นทางใน flow ขั้น [flow]
void flowTest(int flow, String id, String title,
    Future<void> Function(WidgetTester tester, FlowPath path) body) {
  testWidgets('ขั้น $flow · $id $title', (tester) => body(tester, FlowPath(flow, id, title)));
}

/// รอให้หน้าจอนิ่งแบบมีกำหนดเวลา (หน้าแรกมีตัววิ่งข้อความ pumpAndSettle จะรอไม่จบ)
Future<void> settle(WidgetTester tester, [Duration total = const Duration(seconds: 2)]) async {
  const frame = Duration(milliseconds: 100);
  for (var t = Duration.zero; t < total; t += frame) {
    await tester.pump(frame);
  }
}

/// จำลองว่าผู้ใช้สลับออกไปแอปอื่น (เช่น Settings) แล้วกลับมา
Future<void> leaveAndReturn(WidgetTester tester) async {
  final binding = tester.binding;
  binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
  binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
  await tester.pump();
  binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
  binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
  await settle(tester);
}
