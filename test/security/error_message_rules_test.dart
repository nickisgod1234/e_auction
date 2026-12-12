// T4: หน้าจอห้ามโชว์ข้อความ error ดิบ (เช่น SocketException: Failed host lookup ...) ให้ผู้ใช้
// ให้แปลงด้วย AppError.from(e).message ที่ได้ข้อความไทยอ่านเข้าใจ
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  test('T4: หน้าจอไม่ต่อข้อความ error ดิบ (\$e / e.toString()) ท้ายคำว่า "ผิดพลาด"', () {
    final raw = RegExp(r"ผิดพลาด[^'\x22]*:\s?\$(\{e(\.toString\(\))?\}|e\b)");
    final bad = <String>[];
    for (final f in Directory('lib/views').listSync(recursive: true).whereType<File>()) {
      if (!f.path.endsWith('.dart')) continue;
      final lines = f.readAsLinesSync();
      for (var i = 0; i < lines.length; i++) {
        if (!lines[i].trimLeft().startsWith('//') && raw.hasMatch(lines[i])) bad.add('${f.path}:${i + 1}');
      }
    }
    expect(bad, isEmpty);
  });
}
