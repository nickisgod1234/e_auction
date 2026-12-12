// ข้อความที่ผู้ใช้เห็นต้องเป็นภาษาไทย (กติกาใน CLAUDE.md) · ตรวจจุดที่เคยหลุดเป็นภาษาอังกฤษ
// ชื่อช่องแจ้งเตือน Android ขึ้นในหน้าตั้งค่าของเครื่อง · หัวหน้าแอดมิน · โหมดสาธิต
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  final files = Directory('lib')
      .listSync(recursive: true)
      .whereType<File>()
      .where((f) => f.path.endsWith('.dart'))
      .toList();

  List<String> offenders(RegExp pattern) => [
        for (final f in files)
          for (final l in f.readAsLinesSync())
            if (!l.trimLeft().startsWith('//') && pattern.hasMatch(l)) '${f.path}: ${l.trim()}'
      ];

  test('ชื่อ/คำอธิบายช่องแจ้งเตือน Android เป็นภาษาไทย', () {
    expect(offenders(RegExp(r"'[A-Za-z ]+ Notifications'|channelDescription: '[A-Za-z]")), isEmpty);
  });

  test('ไม่มีหัวข้อภาษาอังกฤษที่เคยหลุด (Admin Dashboard / Admin Chat / Demo Mode / Refno)', () {
    expect(offenders(RegExp(r"'(Admin Dashboard|Admin Chat|Demo Mode)'|Refno:")), isEmpty);
  });
}
