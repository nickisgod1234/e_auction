// ค่ายอีเมลสำเร็จรูปในหน้าแก้ค่าอีเมลของแอดมิน (11 ธ.ค. 2026): เลือกค่าย → เติม host พอร์ต การเข้ารหัส · ช่องที่ล็อกไม่แตะ · custom ไม่เติม
// ค่าในไฟล์นี้เป็นค่าสมมติ
import 'package:e_auction/services/admin/admin_system_config_service.dart';
import 'package:e_auction/theme/app_theme.dart';
import 'package:e_auction/views/first_page/admin_dashboard/admin_system_config_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../flows/flow_6_admin_test.dart' show cfgField;

const _presets = [
  {
    'key': 'gmail',
    'label': 'Gmail / Google Workspace',
    'host': 'smtp.gmail.com',
    'port': 587,
    'encryption': 'tls',
    'help': 'ใช้ App Password'
  },
  {'key': 'yahoo', 'label': 'Yahoo Mail', 'host': 'smtp.mail.yahoo.com', 'port': 465, 'encryption': 'ssl', 'help': 'ใช้ App password'},
  {'key': 'custom', 'label': 'เมลโฮสติ้งของบริษัท / ค่ายอื่น', 'host': null, 'port': null, 'encryption': null, 'help': 'กรอกเอง'},
];

Map<String, Object?> _mail({bool hostLocked = false, String? preset}) => {
      'group': 'mail',
      'label': 'อีเมล (SMTP)',
      'testable': true,
      'preset': preset,
      'presets': _presets,
      'fields': [
        cfgField('mailer', 'วิธีส่ง', 'select', value: 'log', env: 'MAIL_MAILER', options: ['smtp', 'log']),
        cfgField('host', 'SMTP host', 'text',
            value: hostLocked ? 'smtp.locked.test' : '127.0.0.1', source: hostLocked ? 'env' : 'default', env: 'MAIL_HOST'),
        cfgField('port', 'พอร์ต', 'int', value: 2525, env: 'MAIL_PORT'),
        cfgField('encryption', 'การเข้ารหัส', 'select', env: 'MAIL_SCHEME', options: ['tls', 'ssl']),
      ],
    };

Future<void> _pick(WidgetTester tester, String label) async {
  await tester.tap(find.byKey(const ValueKey('config-input-preset')));
  await tester.pumpAndSettle();
  await tester.tap(find.text(label).last);
  await tester.pumpAndSettle();
}

String _text(WidgetTester tester, String key) => tester
    .widget<TextField>(find.descendant(of: find.byKey(ValueKey('config-input-$key')), matching: find.byType(TextField)))
    .controller!
    .text;

void main() {
  test('อ่าน presets และ preset จากเซิร์ฟเวอร์ · กลุ่มอื่นไม่มี', () {
    final g = ConfigGroup(_mail(preset: 'yahoo'));
    expect(g.presets.map((p) => p.key), ['gmail', 'yahoo', 'custom']);
    expect((g.presetOf('yahoo')!.port, g.presetOf('yahoo')!.encryption), (465, 'ssl'));
    expect(g.presetOf('custom')!.host, isNull);
    expect(g.preset, 'yahoo');
    expect(ConfigGroup({'group': 'sms'}).presets, isEmpty);
  });

  testWidgets('เลือก Gmail → เติม host พอร์ต การเข้ารหัส และแสดงคำแนะนำ · เปลี่ยนเป็น custom ไม่ล้างค่า', (tester) async {
    final g = ConfigGroup(_mail());
    await tester.pumpWidget(MaterialApp(theme: AppTheme.build(AppThemeId.values.first), home: AdminSystemConfigEditPage(group: g)));
    await tester.pumpAndSettle();
    expect(find.text('เลือกค่ายอีเมล'), findsOneWidget);

    await _pick(tester, 'Gmail / Google Workspace');
    expect((_text(tester, 'host'), _text(tester, 'port')), ('smtp.gmail.com', '587'));
    expect(find.text('ตัวเลือก tls'), findsOneWidget);
    expect(find.text('ใช้ App Password'), findsOneWidget);
    expect(g.diff({'host': _text(tester, 'host'), 'port': _text(tester, 'port'), 'encryption': 'tls'}).values,
        {'host': 'smtp.gmail.com', 'port': 587, 'encryption': 'tls'});

    await _pick(tester, 'เมลโฮสติ้งของบริษัท / ค่ายอื่น');
    expect(_text(tester, 'host'), 'smtp.gmail.com');
    expect(find.text('กรอกเอง'), findsOneWidget);
  });

  testWidgets('host ล็อกด้วย .env: เลือกค่ายแล้วไม่แตะ host แต่ยังเติมพอร์ต', (tester) async {
    await tester.pumpWidget(MaterialApp(
        theme: AppTheme.build(AppThemeId.values.first), home: AdminSystemConfigEditPage(group: ConfigGroup(_mail(hostLocked: true)))));
    await tester.pumpAndSettle();
    await _pick(tester, 'Yahoo Mail');
    expect(find.text('smtp.locked.test'), findsOneWidget);
    expect(_text(tester, 'port'), '465');
    expect(find.text('ตัวเลือก ssl'), findsOneWidget);
  });
}
