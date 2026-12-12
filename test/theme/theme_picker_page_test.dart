import 'package:e_auction/theme/app_theme.dart';
import 'package:e_auction/theme/theme_controller.dart';
import 'package:e_auction/views/first_page/setting_page/theme_picker_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  Future<ThemeController> pump(WidgetTester tester) async {
    final c = ThemeController();
    await tester.pumpWidget(ChangeNotifierProvider.value(
      value: c,
      child: Consumer<ThemeController>(
        builder: (context, t, _) => MaterialApp(theme: AppTheme.build(t.effective), home: const ThemePickerPage()),
      ),
    ));
    return c;
  }

  testWidgets('แสดงตัวเลือก ค่าเริ่มต้นของระบบ + 4 ธีม · แตะแล้วธีมของแอปเปลี่ยนทันที', (tester) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    final c = await pump(tester);
    expect(find.text('ใช้ค่าเริ่มต้นของระบบ'), findsOneWidget);
    for (final id in AppThemeId.values) {
      expect(find.text(id.label), findsOneWidget);
    }

    await tester.tap(find.byKey(const ValueKey('theme_option_noir')));
    await tester.pumpAndSettle();
    expect(c.effective, AppThemeId.noir);
    final scaffold = tester.widget<Scaffold>(find.byType(Scaffold));
    expect(scaffold.backgroundColor, isNull);
    expect(Theme.of(tester.element(find.byType(ThemePickerPage))).scaffoldBackgroundColor, BidPalette.noir.bg);
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getString('app_theme_choice'), 'noir');

    await tester.tap(find.byKey(const ValueKey('theme_option_system')));
    await tester.pumpAndSettle();
    expect(c.userChoice, isNull);
    expect(c.effective, AppThemeId.current);
  });

  testWidgets('ป้าย "ค่าเริ่มต้น" อยู่ที่ธีมที่แอดมินตั้ง', (tester) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    final c = await pump(tester);
    c.setSystemDefault(AppThemeId.ivory);
    await tester.pumpAndSettle();
    final badge = find.descendant(
        of: find.byKey(const ValueKey('theme_option_ivory')), matching: find.text('ค่าเริ่มต้น'));
    expect(badge, findsOneWidget);
    expect(find.textContaining('มรกตงาช้าง'), findsWidgets);
  });
}
