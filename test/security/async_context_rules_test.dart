// T3: กัน lint use_build_context_synchronously ถูกปิด (กันแอปพังเมื่อออกจากหน้าก่อนรอผลเสร็จ)
// lint นี้มากับ flutter_lints · จำนวนต้องเป็น 0 ตรวจด้วย flutter analyze
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  final options = File('analysis_options.yaml').readAsStringSync();

  test('analysis_options.yaml ใช้ชุด flutter_lints', () {
    expect(options, contains('include: package:flutter_lints/flutter.yaml'));
  });

  test('ไม่ได้ปิด use_build_context_synchronously', () {
    expect(options, isNot(contains(RegExp(r'^\s*use_build_context_synchronously:\s*false', multiLine: true))));
  });
}
