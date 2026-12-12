// S1 + S2 + S3 + S6 + S7 + กฎ 3 ชั้น: ตรวจใบรับรองเสมอ · service ไม่สร้างตัวเชื่อมต่อเอง · หน้าจอไม่ยิง API เอง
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
          if (f.readAsLinesSync().any((l) => !l.trimLeft().startsWith('//') && pattern.hasMatch(l))) f.path
      ];

  test('ไม่มี badCertificateCallback ในโค้ดแอป', () {
    expect(offenders(RegExp(r'badCertificateCallback\s*=')), isEmpty);
  });

  test('service ไม่สร้าง HttpClient / IOClient เอง (ใช้ ApiClient)', () {
    expect(offenders(RegExp(r'\bHttpClient\(\)|\bIOClient\(')), isEmpty);
  });

  test('F2/F3: นอก lib/core ไม่ส่งคำขอด้วย http.get/post ตรง ไม่สร้าง http.Client และไม่ request.send() เอง (ใช้ตัวเชื่อมต่อกลางที่มีเวลารอ)', () {
    final bad = offenders(RegExp(r'\bhttp\.(get|post|put|delete|patch)\(|\bhttp\.Client\(\)|\brequest\.send\(\)'))
        .where((p) => !p.replaceAll('\\', '/').startsWith('lib/core/'))
        .toList();
    expect(bad, isEmpty);
  });

  test('หน้าจอไม่ยิง API เอง (lib/views ห้าม import http / dio)', () {
    final views = [
      for (final f in files)
        if (f.path.startsWith('lib/views/') &&
            f.readAsLinesSync().any((l) => RegExp(r"^import 'package:(http/|dio/)").hasMatch(l)))
          f.path
    ];
    expect(views, isEmpty);
  });

  test('หน้าจอไม่เรียกตัวเชื่อมต่อกลางเอง (lib/views ห้ามใช้ ApiClient / CmApi.call ต้องผ่าน lib/services)', () {
    final views = [
      for (final f in files)
        if (f.path.replaceAll('\\', '/').startsWith('lib/views/') &&
            f.readAsLinesSync().any((l) =>
                !l.trimLeft().startsWith('//') &&
                (RegExp(r"^import 'package:e_auction/core/api_client.dart'").hasMatch(l) ||
                    RegExp(r'\bApiClient\.instance\b|\bCmApi\.call\(').hasMatch(l))))
          f.path
    ];
    expect(views, isEmpty);
  });

  test('ใช้ package:http ตัวเดียว ไม่มี dio ทั้งในโค้ดและ pubspec', () {
    expect(offenders(RegExp(r"^import 'package:dio/")), isEmpty);
    expect(File('pubspec.yaml').readAsStringSync(), isNot(contains(RegExp(r'^\s+dio:', multiLine: true))));
  });

  test('S7: ไม่มี print / debugPrint ในโค้ดแอป (ใช้ AppLog ที่ปิดเองใน release และปิดบังเบอร์)', () {
    final bad = [
      for (final f in files)
        if (!f.path.endsWith('core/app_log.dart') &&
            f.readAsLinesSync().any((l) =>
                !l.trimLeft().startsWith('//') && RegExp(r'(^|[^.\w])(debugPrint|print)\(').hasMatch(l)))
          f.path
    ];
    expect(bad, isEmpty);
  });

  test('S6: ไม่มี IP ภายใน (192.168.x / 172.16–31.x / 10.x) ในโค้ดแอป', () {
    // dev ของ cm-api ส่งผ่าน --dart-define เท่านั้น
    expect(offenders(RegExp(r'\b(192\.168|172\.(1[6-9]|2\d|3[01])|10\.\d+\.\d+\.\d+)\b')), isEmpty);
  });

  test('S2: ต่อเซิร์ฟเวอร์ด้วย https เสมอ ไม่แปลง https เป็น http และ config ไม่มี http://', () {
    expect(offenders(RegExp(r"replaceFirst\('https://',\s*'http://'\)")), isEmpty);
    final config = File('lib/views/config/config_prod.dart')
        .readAsLinesSync()
        .where((l) => !l.trimLeft().startsWith('//'));
    expect(config.where((l) => l.contains("'http://")), isEmpty);
  });

  test('S3: แอปจริงไม่ยอมให้ใช้ http (Android release / iOS ATS)', () {
    final manifest = File('android/app/src/main/AndroidManifest.xml').readAsStringSync();
    expect(manifest, isNot(contains('usesCleartextTraffic="true"')));
    final netConfig = File('android/app/src/main/res/xml/network_security_config.xml').readAsStringSync();
    expect(netConfig, isNot(contains('cleartextTrafficPermitted="true"')));
    expect(netConfig, isNot(contains('src="user"')));
    final plist = File('ios/Runner/Info.plist').readAsStringSync();
    expect(plist, isNot(contains('NSAllowsArbitraryLoads')));
  });
}
