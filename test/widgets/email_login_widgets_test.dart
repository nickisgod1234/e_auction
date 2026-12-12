// หน้า login แท็บเบอร์/อีเมล และขั้นตอนรหัสทางอีเมล: วาดได้ครบทั้ง 4 ธีม บนจอมือถือแคบ ไม่ล้นจอ
// สีปุ่มสลับมาจากชุดสีของธีม (ข้อความบนปุ่มที่เลือกอ่านออก)
import 'package:e_auction/services/auth_service/cm_auth_service.dart';
import 'package:e_auction/theme/app_theme.dart';
import 'package:e_auction/theme/bid_palette.dart';
import 'package:e_auction/views/first_page/request_otp_page/email_code_flow.dart';
import 'package:e_auction/views/first_page/request_otp_page/pin_widgets.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  for (final id in AppThemeId.values) {
    testWidgets('ธีม ${id.label}: ปุ่มสลับเบอร์/อีเมล + ขั้นตอนรหัสอีเมล วาดได้ไม่ล้นจอ (จอ 360 px)', (tester) async {
      tester.view.physicalSize = const Size(1080, 2340);
      tester.view.devicePixelRatio = 3;
      addTearDown(tester.view.reset);
      var useEmail = false;
      await tester.pumpWidget(MaterialApp(
        theme: AppTheme.build(id),
        home: StatefulBuilder(
          builder: (context, setState) => Scaffold(
            body: ListView(padding: const EdgeInsets.all(16), children: [
              LoginMethodToggle(useEmail: useEmail, onChanged: (v) => setState(() => useEmail = v)),
              const SizedBox(height: 16),
              EmailCodeFlow(
                requestLabel: 'ส่งรหัสทางอีเมล',
                onRequest: (_) async => const OtpRequest(ref: 'K7QD', resendIn: 60, length: 6, expiresIn: 600),
                onVerify: (_, __, ___) async {},
                sentMessage: (email, _) => 'ส่งรหัสไปที่ $email แล้ว',
              ),
            ]),
          ),
        ),
      ));
      await tester.tap(find.byKey(const ValueKey('login-method-email')));
      await tester.pump();
      expect(useEmail, isTrue);

      // ปุ่มที่เลือกใช้สีหลักของธีม ข้อความใช้สีบนสีหลัก
      final palette = Theme.of(tester.element(find.byType(LoginMethodToggle))).extension<BidPalette>() ?? BidPalette.of(id);
      final selected = tester.widget<Text>(find.descendant(of: find.byType(LoginMethodToggle), matching: find.text('อีเมล')));
      expect(selected.style?.color, palette.onPrimary);

      await tester.enterText(find.byType(TextField).first, 'somchai@example.com');
      await tester.tap(find.text('ส่งรหัสทางอีเมล'));
      await tester.pump();
      expect(find.byType(EmailCodeTextField), findsOneWidget);
      expect(find.textContaining('K7QD'), findsOneWidget);
      expect(find.textContaining('ส่งรหัสใหม่ได้ใน'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.pump(const Duration(seconds: 61));
      expect(find.text('ส่งรหัสใหม่'), findsOneWidget);
    });
  }
}
