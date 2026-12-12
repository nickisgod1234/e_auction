import 'package:e_auction/core/session.dart';
import 'package:e_auction/utils/user_data_manager.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  test('ยังไม่มีข้อมูล = ยังไม่ login', () async {
    SharedPreferences.setMockInitialValues({});
    expect(await Session.current(), isNull);
    expect(await Session.isLoggedIn(), isFalse);
  });

  test('อ่านข้อมูลผู้ใช้ที่ UserDataManager บันทึกไว้', () async {
    SharedPreferences.setMockInitialValues({
      'id': '42',
      'phone_number': '0812345678',
      'token_otp': 'abc',
      'name': 'สมชาย',
      'is_admin': true,
    });
    final session = await Session.current();
    expect(session, isNotNull);
    expect(session!.userId, '42');
    expect(session.phone, '0812345678');
    expect(session.name, 'สมชาย');
    expect(session.isAdmin, isTrue);
  });

  test('superadmin: role superadmin หรือ is_superadmin → isAdmin + isSuperAdmin · admin ปกติไม่ใช่ superadmin', () async {
    SharedPreferences.setMockInitialValues({});
    final base = {'id': '', 'phone_number': '0812345678', 'token_otp': 'cm-api'};
    await UserDataManager.saveUserData({...base, 'role': 'superadmin', 'is_admin': true, 'is_superadmin': true});
    expect(await UserDataManager.isAdmin(), isTrue);
    expect(await UserDataManager.isSuperAdmin(), isTrue);
    await UserDataManager.saveUserData({...base, 'role': 'superadmin'});
    expect(await UserDataManager.isAdmin(), isTrue, reason: 'role superadmin นับเป็นแอดมิน');
    expect(await UserDataManager.isSuperAdmin(), isTrue);
    await UserDataManager.saveUserData({...base, 'role': 'admin', 'is_admin': true, 'is_superadmin': false});
    expect(await UserDataManager.isAdmin(), isTrue);
    expect(await UserDataManager.isSuperAdmin(), isFalse);
    await UserDataManager.saveUserData({...base, 'role': 'customer', 'is_admin': false, 'is_superadmin': true});
    expect(await UserDataManager.isSuperAdmin(), isFalse, reason: 'ไม่ใช่แอดมินเป็น superadmin ไม่ได้');
    await UserDataManager.saveUserData({...base, 'id': '42', 'role': 'superadmin', 'is_admin': true, 'is_superadmin': true});
    final session = await Session.current();
    expect(session!.isSuperAdmin, isTrue);
    await UserDataManager.clearUserData();
    expect(await UserDataManager.isSuperAdmin(), isFalse);
  });

  test('id ว่างถือว่ายังไม่ login (ของเดิมนับว่า login แล้ว)', () async {
    SharedPreferences.setMockInitialValues({
      'id': '',
      'phone_number': '0812345678',
      'token_otp': 'abc',
    });
    expect(await Session.current(), isNull);
  });

  test('ไม่มี token ถือว่ายังไม่ login', () async {
    SharedPreferences.setMockInitialValues({
      'id': '42',
      'phone_number': '0812345678',
    });
    expect(await Session.current(), isNull);
  });

  testWidgets('requireLogin แสดงข้อความเมื่อยังไม่ login', (tester) async {
    SharedPreferences.setMockInitialValues({});
    Session? result = const Session(userId: 'x', phone: 'x');
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: Builder(
          builder: (context) => TextButton(
            onPressed: () async => result = await Session.requireLogin(context),
            child: const Text('เสนอราคา'),
          ),
        ),
      ),
    ));
    await tester.tap(find.text('เสนอราคา'));
    await tester.pumpAndSettle();
    expect(result, isNull);
    expect(find.text('กรุณาเข้าสู่ระบบก่อน'), findsOneWidget);
  });
}
