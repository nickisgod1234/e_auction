import 'dart:async';
import 'dart:io';

import 'package:e_auction/core/app_error.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('แปลง error ดิบเป็นประเภทที่ถูกต้อง', () {
    test('รอนานเกิน', () {
      expect(AppError.from(TimeoutException('x')).kind, AppErrorKind.timeout);
    });

    test('ไม่มีเน็ต', () {
      expect(AppError.from(const SocketException('x')).kind,
          AppErrorKind.noInternet);
      expect(AppError.from(Exception('ClientException: Failed host lookup'))
          .kind, AppErrorKind.noInternet);
    });

    test('JSON อ่านไม่ได้', () {
      expect(AppError.from(const FormatException('x')).kind,
          AppErrorKind.badResponse);
    });

    test('AppError เดิมคงไว้ตามเดิม', () {
      const e = AppError(AppErrorKind.server, statusCode: 500);
      expect(identical(AppError.from(e), e), isTrue);
    });

    test('ไม่รู้สาเหตุ', () {
      expect(AppError.from(StateError('x')).kind, AppErrorKind.unknown);
    });
  });

  group('ข้อความภาษาไทย', () {
    test('เซิร์ฟเวอร์ error บอกรหัส', () {
      expect(const AppError(AppErrorKind.server, statusCode: 503).message,
          contains('503'));
    });

    test('ข้อความจากเซิร์ฟเวอร์แสดงตามที่ส่งมา ถ้าว่างใช้ข้อความกลาง', () {
      expect(
          const AppError(AppErrorKind.rejected, serverMessage: 'ประมูลปิดแล้ว')
              .message,
          'ประมูลปิดแล้ว');
      expect(const AppError(AppErrorKind.rejected, serverMessage: ' ').message,
          'ทำรายการไม่สำเร็จ');
    });

    test('ลองใหม่ได้เฉพาะปัญหาที่ลองแล้วมีโอกาสสำเร็จ', () {
      expect(const AppError(AppErrorKind.timeout).canRetry, isTrue);
      expect(const AppError(AppErrorKind.rejected).canRetry, isFalse);
      expect(const AppError(AppErrorKind.notLoggedIn).canRetry, isFalse);
    });
  });

  testWidgets('showAppError แสดงข้อความและปุ่มลองใหม่', (tester) async {
    var retried = 0;
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: Builder(
          builder: (context) => TextButton(
            onPressed: () => showAppError(context, TimeoutException('x'),
                onRetry: () => retried++),
            child: const Text('go'),
          ),
        ),
      ),
    ));
    await tester.tap(find.text('go'));
    // รอ SnackBar เลื่อนขึ้นมาจนสุดก่อน ไม่งั้นกดปุ่มไม่โดน
    await tester.pumpAndSettle();
    expect(find.text('เซิร์ฟเวอร์ตอบช้าเกินไป ลองใหม่อีกครั้ง'), findsOneWidget);
    await tester.tap(find.text('ลองใหม่'));
    expect(retried, 1);
  });

  testWidgets('ไม่มีปุ่มลองใหม่เมื่อเซิร์ฟเวอร์ปฏิเสธ', (tester) async {
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: Builder(
          builder: (context) => TextButton(
            onPressed: () => showAppError(
                context,
                const AppError(AppErrorKind.rejected,
                    serverMessage: 'ประมูลปิดแล้ว'),
                onRetry: () {}),
            child: const Text('go'),
          ),
        ),
      ),
    ));
    await tester.tap(find.text('go'));
    await tester.pump();
    expect(find.text('ประมูลปิดแล้ว'), findsOneWidget);
    expect(find.text('ลองใหม่'), findsNothing);
  });
}
