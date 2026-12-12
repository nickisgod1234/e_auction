// หน้าเครื่องที่เข้าสู่ระบบ (DV · ทาง cm-api): แสดงเครื่องนี้/เครื่องอื่น ยกเลิกทีละเครื่องต้องยืนยัน
// ออกจากระบบทุกเครื่องต้องยืนยันแล้วกลับไปหน้า login · ข้อผิดพลาดแสดงข้อความไทยพร้อมปุ่มลองใหม่ · วาดได้ทั้ง 4 ธีม
import 'package:e_auction/core/app_error.dart';
import 'package:e_auction/services/auth_service/cm_auth_service.dart';
import 'package:e_auction/theme/app_theme.dart';
import 'package:e_auction/views/first_page/setting_page/device_sessions_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

class _FakeAuth extends CmAuthService {
  _FakeAuth(this.list);

  List<DeviceSession> list;
  Object? loadError;
  Object? logoutAllError;
  final revoked = <int>[];
  int logoutAllCalls = 0;

  @override
  Future<List<DeviceSession>> devices() async {
    final error = loadError;
    if (error != null) throw error;
    return List.of(list);
  }

  @override
  Future<void> revokeDevice(int id) async {
    revoked.add(id);
    list = list.where((d) => d.id != id).toList();
  }

  @override
  Future<int> logoutAllDevices() async {
    logoutAllCalls++;
    final error = logoutAllError;
    if (error != null) throw error;
    return list.length;
  }
}

final _now = DateTime.now();
List<DeviceSession> _sample() => [
      DeviceSession(id: 9, deviceName: 'BidDee บน iPhone/iPad', current: true, lastUsedAt: _now),
      DeviceSession(
          id: 3, deviceName: 'BidDee บน Android', current: false, lastUsedAt: _now.subtract(const Duration(hours: 2))),
      const DeviceSession(id: 4, deviceName: 'BidDee app', current: false),
    ];

void main() {
  Future<void> pump(WidgetTester tester, _FakeAuth auth,
      {AppThemeId? theme, void Function(BuildContext)? onSignedOut}) async {
    tester.view.physicalSize = const Size(1080, 2340);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MaterialApp(
      theme: AppTheme.build(theme ?? AppThemeId.values.first),
      home: DeviceSessionsPage(auth: auth, onSignedOut: onSignedOut ?? (_) {}),
    ));
    await tester.pumpAndSettle();
  }

  for (final id in AppThemeId.values) {
    testWidgets('ธีม ${id.label}: แสดงเครื่องนี้และเครื่องอื่น วาดได้ไม่ล้นจอ (จอ 360 px)', (tester) async {
      await pump(tester, _FakeAuth(_sample()), theme: id);
      expect(tester.takeException(), isNull);
      expect(find.byKey(const ValueKey('device_current')), findsOneWidget);
      expect(find.text('เครื่องนี้ · ใช้อยู่ตอนนี้'), findsOneWidget);
      expect(find.text('BidDee บน Android'), findsOneWidget);
      expect(find.text('ใช้ล่าสุด 2 ชม.ที่แล้ว'), findsOneWidget);
      expect(find.text('มือถือ (ไม่ทราบรุ่น)'), findsOneWidget);
      // เครื่องนี้ไม่มีปุ่มยกเลิก (ใช้ออกจากระบบปกติ / ทุกเครื่อง)
      expect(find.byKey(const ValueKey('device_revoke_9')), findsNothing);
      expect(find.byKey(const ValueKey('device_revoke_3')), findsOneWidget);
      expect(find.byKey(const ValueKey('devices_logout_all')), findsOneWidget);
    });
  }

  testWidgets('ยกเลิกเครื่องอื่น: กดยกเลิกในกล่องยืนยันแล้วไม่ทำอะไร · ยืนยันแล้วเครื่องหายจากรายการ', (tester) async {
    final auth = _FakeAuth(_sample());
    await pump(tester, auth);

    await tester.tap(find.byKey(const ValueKey('device_revoke_3')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('ยกเลิก'));
    await tester.pumpAndSettle();
    expect(auth.revoked, isEmpty);

    await tester.tap(find.byKey(const ValueKey('device_revoke_3')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('device_revoke_confirm')));
    await tester.pumpAndSettle();
    expect(auth.revoked, [3]);
    expect(find.text('BidDee บน Android'), findsNothing);
    expect(find.text('ให้ BidDee บน Android ออกจากระบบแล้ว'), findsOneWidget);
  });

  testWidgets('ออกจากระบบทุกเครื่อง: ต้องยืนยันก่อน แล้วไปหน้า login', (tester) async {
    final auth = _FakeAuth(_sample());
    var signedOut = 0;
    await pump(tester, auth, onSignedOut: (_) => signedOut++);

    await tester.tap(find.byKey(const ValueKey('devices_logout_all')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('ยกเลิก'));
    await tester.pumpAndSettle();
    expect(auth.logoutAllCalls, 0);

    await tester.tap(find.byKey(const ValueKey('devices_logout_all')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('devices_logout_all_confirm')));
    await tester.pumpAndSettle();
    expect(auth.logoutAllCalls, 1);
    expect(signedOut, 1);
  });

  testWidgets('ออกจากระบบทุกเครื่องไม่สำเร็จ: แสดงข้อความ ยังอยู่หน้าเดิม', (tester) async {
    final auth = _FakeAuth(_sample())..logoutAllError = const AppError(AppErrorKind.noInternet);
    var signedOut = 0;
    await pump(tester, auth, onSignedOut: (_) => signedOut++);
    await tester.tap(find.byKey(const ValueKey('devices_logout_all')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('devices_logout_all_confirm')));
    await tester.pumpAndSettle();
    expect(signedOut, 0);
    expect(find.text(const AppError(AppErrorKind.noInternet).message), findsOneWidget);
    expect(find.byKey(const ValueKey('devices_list')), findsOneWidget);
  });

  testWidgets('โหลดรายการไม่ได้: แสดงข้อความไทยและปุ่มลองใหม่ กดแล้วโหลดได้', (tester) async {
    final auth = _FakeAuth(_sample())..loadError = const AppError(AppErrorKind.noInternet);
    await pump(tester, auth);
    expect(find.text(const AppError(AppErrorKind.noInternet).message), findsOneWidget);
    auth.loadError = null;
    await tester.tap(find.byKey(const ValueKey('devices_retry')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('device_current')), findsOneWidget);
  });
}
