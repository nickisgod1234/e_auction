// Smoke test: เปิดแอปครั้งแรกแล้วต้องเห็นหน้า login ไม่ crash
//
// ทดสอบเฉพาะ MyApp (ไม่รวม main()) จึงไม่เรียก Firebase, notification
// หรือ API จริง ส่วน SharedPreferences กับ PackageInfo ใช้ค่าจำลอง

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:e_auction/main.dart';
import 'package:e_auction/views/first_page/request_otp_page/request_otp_login.dart';

void main() {
  setUp(() {
    // ผู้ใช้ใหม่ ยังไม่เคยล็อกอิน
    SharedPreferences.setMockInitialValues({});
    PackageInfo.setMockInitialValues(
      appName: 'e_auction',
      packageName: 'com.cloudmate.th.e_auction',
      version: '1.1.1',
      buildNumber: '24',
      buildSignature: '',
    );
  });

  testWidgets('เปิดแอปครั้งแรกแล้วเห็นหน้า login', (tester) async {
    await tester.pumpWidget(const MyApp());
    await tester.pumpAndSettle();

    expect(find.byType(RequestOtpLoginPage), findsOneWidget);
    expect(find.text('ล็อกอินด้วยเบอร์โทร'), findsOneWidget);
    expect(find.text('เวอร์ชัน 1.1.1'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('กดล็อกอินด้วยเบอร์โทรแล้วมีช่องกรอกเบอร์', (tester) async {
    await tester.pumpWidget(const MyApp());
    await tester.pumpAndSettle();

    await tester.tap(find.text('ล็อกอินด้วยเบอร์โทร'));
    await tester.pumpAndSettle();

    expect(find.widgetWithText(TextField, 'กรอกเบอร์โทรศัพท์'), findsOneWidget);
    expect(find.text('ตกลง'), findsOneWidget);
    expect(find.text('ล็อกอินด้วยเบอร์โทร'), findsNothing);
  });
}
