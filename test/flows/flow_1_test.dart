// flow test ขั้น 1: เปิดแอปและขอสิทธิ์แจ้งเตือน (ข้อ N1)
// รหัสกล่องตรงกับ flow ขั้น 1 ในแผนภาพ: A M UV FU RU L H Q E POP OK LATER NO SET
// ป๊อปอัปของระบบ (POP) และหน้า Settings ในนี้เป็นของจำลอง ของจริงตรวจใน integration_test/flow_1_device_test.dart

import 'package:e_auction/core/api_client.dart';
import 'package:e_auction/core/cm_api.dart';
import 'package:e_auction/main.dart';
import 'package:e_auction/services/app_update_service.dart';
import 'package:e_auction/views/first_page/app_update/app_update_gate.dart';
import 'package:e_auction/services/notification_permission.dart';
import 'package:e_auction/views/first_page/home_screen.dart';
import 'package:e_auction/views/first_page/request_otp_page/request_otp_login.dart';
import 'package:e_auction/views/first_page/widget_home_cm/notification_prompt.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fakes.dart';
import 'flow_harness.dart';

const _sheetTitle = 'เปิดการแจ้งเตือนไหม';
const _bannerText = 'การแจ้งเตือนปิดอยู่ อาจพลาดเตือนใกล้ปิดประมูล';
const _simulated = 'จำลอง: ตรวจว่าแอปเรียกป๊อปอัปของระบบ · ของจริงตรวจบนเครื่อง';

final _backend = FakeBackend();

/// เปิดหน้าแรกแบบผู้ใช้ที่เพิ่ง login สำเร็จ
Future<void> _openHome(WidgetTester tester) async {
  await _backend.run(() async {
    await tester.pumpWidget(MaterialApp(navigatorKey: navigatorKey, home: const HomeScreen()));
  });
  await settle(tester);
}

void main() {
  setUp(() {
    PackageInfo.setMockInitialValues(
      appName: 'e_auction',
      packageName: 'com.cloudmate.th.e_auction',
      version: '1.1.1',
      buildNumber: '24',
      buildSignature: '',
    );
  });

  flowTest(1, 'P0', 'เปิดแอปครั้งแรก ไม่มีป๊อปอัป เห็นหน้า login', (tester, path) async {
    SharedPreferences.setMockInitialValues({});
    final fake = useFakePermission(AuthorizationStatus.notDetermined);

    await path.step('A', 'เปิดแอปได้ ไม่ crash', () async {
      await _backend.run(() async => tester.pumpWidget(const MyApp()));
      await settle(tester);
      expect(tester.takeException(), isNull);
    });
    await path.step('M', 'เริ่มแอปโดยไม่ขอสิทธิ์แจ้งเตือน', () async {
      expect(fake.asked, 0);
    }, note: 'ตรวจว่าไม่มีการขอสิทธิ์ระหว่างเปิดแอป · main() จริงตรวจบนเครื่อง');
    await path.step('UV', 'ทางเดิม: ไม่ถามเวอร์ชันแอป ไม่มีหน้าอัปเดต', () async {
      expect(_backend.calls.where((c) => c.contains('app-version')), isEmpty);
      expect(find.byType(ForceUpdatePage), findsNothing);
    });
    await path.step('L', 'หน้า login ขึ้นทันที ไม่มีหน้าอธิบายหรือป๊อปอัป', () async {
      expect(find.byType(RequestOtpLoginPage), findsOneWidget);
      expect(find.text(_sheetTitle), findsNothing);
    });
  });

  flowTest(1, 'P1', 'ยังไม่เคยถาม → หน้าอธิบาย → เปิดแจ้งเตือน → อนุญาต', (tester, path) async {
    seedLoggedInUser();
    final fake = useFakePermission(AuthorizationStatus.notDetermined,
        answer: AuthorizationStatus.authorized);

    await path.step('H', 'login แล้วเข้าหน้าแรก', () async {
      await _openHome(tester);
      expect(find.byType(HomeScreen), findsOneWidget);
    });
    await path.step('Q', 'เช็คสถานะได้ "ยังไม่เคยถาม"', () async {
      expect(await NotificationPermission.instance.status(), NotifyStatus.notAsked);
    });
    await path.step('E', 'หน้าอธิบายขึ้น บอกว่าจะเตือนเรื่องอะไร', () async {
      expect(find.text(_sheetTitle), findsOneWidget);
      expect(find.text('ใกล้ปิดประมูล'), findsOneWidget);
      expect(fake.asked, 0, reason: 'ต้องยังไม่เรียกป๊อปอัปของระบบก่อนผู้ใช้กด');
    });
    await path.step('POP', 'กดเปิดแจ้งเตือนแล้วแอปเรียกป๊อปอัปของระบบ', () async {
      await tester.tap(find.text('เปิดแจ้งเตือน'));
      await settle(tester);
      expect(fake.asked, 1);
    }, note: _simulated);
    await path.step('OK', 'อนุญาตแล้ว ไม่มีแถบเตือน', () async {
      expect(find.text(_sheetTitle), findsNothing);
      expect(find.text(_bannerText), findsNothing);
    });
  });

  flowTest(1, 'P2', 'ยังไม่เคยถาม → เปิดแจ้งเตือน → ไม่อนุญาต → แถบเตือน → Settings → กลับมาแถบหาย',
      (tester, path) async {
    seedLoggedInUser();
    final fake = useFakePermission(AuthorizationStatus.notDetermined,
        answer: AuthorizationStatus.denied);

    await path.step('H', 'login แล้วเข้าหน้าแรก', () => _openHome(tester));
    await path.step('Q', 'เช็คสถานะได้ "ยังไม่เคยถาม"', () async {
      expect(await NotificationPermission.instance.status(), NotifyStatus.notAsked);
    });
    await path.step('E', 'หน้าอธิบายขึ้น', () async {
      expect(find.text(_sheetTitle), findsOneWidget);
    });
    await path.step('POP', 'กดเปิดแจ้งเตือนแล้วแอปเรียกป๊อปอัปของระบบ', () async {
      await tester.tap(find.text('เปิดแจ้งเตือน'));
      await settle(tester);
      expect(fake.asked, 1);
    }, note: _simulated);
    await path.step('NO', 'ไม่อนุญาต: แถบเตือนขึ้นบนหน้าแรก', () async {
      expect(find.text(_bannerText), findsOneWidget);
    });
    await path.step('SET', 'กดปุ่ม "เปิด" บนแถบแล้วพาไปหน้า Settings ของแอป', () async {
      await tester.tap(find.text('เปิด'));
      await settle(tester);
      expect(fake.opened, 1);
    }, note: 'จำลอง: ตรวจว่าแอปสั่งเปิด Settings · หน้าจริงตรวจบนเครื่อง');
    await path.step('Q', 'เปิดใน Settings แล้วกลับมา เช็คใหม่ แถบหายเอง', () async {
      fake.current = AuthorizationStatus.authorized;
      await leaveAndReturn(tester);
      expect(find.text(_bannerText), findsNothing);
    });
  });

  flowTest(1, 'P3', 'ยังไม่เคยถาม → ไว้ทีหลัง → ถามอีกครั้งตอนเสนอราคาครั้งแรก', (tester, path) async {
    seedLoggedInUser();
    final fake = useFakePermission(AuthorizationStatus.notDetermined);

    await path.step('H', 'login แล้วเข้าหน้าแรก', () => _openHome(tester));
    await path.step('Q', 'เช็คสถานะได้ "ยังไม่เคยถาม"', () async {
      expect(await NotificationPermission.instance.status(), NotifyStatus.notAsked);
    });
    await path.step('E', 'หน้าอธิบายขึ้น', () async {
      expect(find.text(_sheetTitle), findsOneWidget);
    });
    await path.step('LATER', 'กดไว้ทีหลัง: หน้าอธิบายปิด ไม่เรียกป๊อปอัป ไม่มีแถบเตือน', () async {
      await tester.tap(find.text('ไว้ทีหลัง'));
      await settle(tester);
      expect(find.text(_sheetTitle), findsNothing);
      expect(fake.asked, 0);
      expect(find.text(_bannerText), findsNothing);
    });
    await path.step('E', 'เสนอราคาครั้งแรก: หน้าอธิบายขึ้นอีกครั้ง', () async {
      final context = tester.element(find.byType(HomeScreen));
      maybeAskNotification(context, AskMoment.firstBid);
      await settle(tester);
      expect(find.text(_sheetTitle), findsOneWidget);
    }, note: 'เรียกจุดเดียวกับที่ปุ่มเสนอราคาเรียก · หน้าประมูลยังยิง API เอง จึงยังเปิดหน้าประมูลใน test ไม่ได้');
  });

  flowTest(1, 'P4', 'เคยอนุญาตแล้ว → ไม่ถาม ไม่มีแถบเตือน', (tester, path) async {
    seedLoggedInUser({NotificationPermission.keyRequested: true});
    final fake = useFakePermission(AuthorizationStatus.authorized);

    await path.step('H', 'login แล้วเข้าหน้าแรก', () => _openHome(tester));
    await path.step('Q', 'เช็คสถานะได้ "อนุญาตแล้ว"', () async {
      expect(await NotificationPermission.instance.status(), NotifyStatus.granted);
    });
    await path.step('OK', 'ไม่มีหน้าอธิบาย ไม่มีแถบเตือน ไม่เรียกป๊อปอัป', () async {
      expect(find.text(_sheetTitle), findsNothing);
      expect(find.text(_bannerText), findsNothing);
      expect(fake.asked, 0);
    });
  });

  flowTest(1, 'P5', 'เคยปฏิเสธแล้ว → ไม่ถามซ้ำ → แถบเตือน', (tester, path) async {
    seedLoggedInUser({NotificationPermission.keyRequested: true});
    final fake = useFakePermission(AuthorizationStatus.denied);

    await path.step('H', 'login แล้วเข้าหน้าแรก', () => _openHome(tester));
    await path.step('Q', 'เช็คสถานะได้ "ปฏิเสธแล้ว"', () async {
      expect(await NotificationPermission.instance.status(), NotifyStatus.denied);
    });
    await path.step('NO', 'ไม่มีหน้าอธิบาย ไม่ถามซ้ำ แต่มีแถบเตือน', () async {
      expect(find.text(_sheetTitle), findsNothing);
      expect(fake.asked, 0);
      expect(find.text(_bannerText), findsOneWidget);
    });
  });

  // ---- บังคับอัปเดต (ทาง cm-api · cm-api สัญญาข้อ 9) ----
  group('บังคับอัปเดต', () {
    late FakeBackend cm;
    late ApiClient saved;
    setUp(() {
      SharedPreferences.setMockInitialValues({});
      CmApi.baseUrl = 'http://cm.test/api/v1';
      AppUpdateService.platform = () => 'android';
      cm = FakeBackend();
      // ทั้ง test ให้ตัวเชื่อมต่อกลางวิ่งมาที่ backend ปลอม (การเช็คเวอร์ชันทำหลังเฟรมแรก แบบ async)
      saved = ApiClient.instance;
      ApiClient.instance = ApiClient(client: cm.client());
    });
    tearDown(() {
      CmApi.baseUrl = const String.fromEnvironment('CM_API_BASE');
      ApiClient.instance = saved;
    });

    void version({String? min, String? latest}) => cm.routes['/core/app-version'] = {
          'ok': true,
          'data': {'app': 'biddee', 'platform': 'android', 'min_version': min, 'latest_version': latest,
            'store_url': 'https://play.google.com/store/apps/details?id=com.cloudmate.th.e_auction', 'message': null},
        };

    Future<void> openApp(WidgetTester tester) async {
      await tester.pumpWidget(MaterialApp(
        navigatorKey: navigatorKey,
        builder: (context, child) => AppUpdateGate(navigatorKey: navigatorKey, child: child!),
        home: const Scaffold(body: Text('หน้า login')),
      ));
      await settle(tester);
    }

    flowTest(1, 'P6', 'เวอร์ชันต่ำกว่าขั้นต่ำ → หน้าบังคับอัปเดต ปิดไม่ได้', (tester, path) async {
      version(min: '1.2.0', latest: '1.2.0');
      await path.step('UV', 'ถาม GET /core/app-version?platform= ตอนเปิดแอป', () async {
        await openApp(tester);
        expect(cm.calls.where((c) => c.contains('/core/app-version?platform=android')), hasLength(1));
      });
      await path.step('FU', 'หน้าบังคับอัปเดตภาษาไทยทับทั้งแอป มีปุ่มไปสโตร์ ย้อนกลับไม่ได้', () async {
        expect(find.byType(ForceUpdatePage), findsOneWidget);
        expect(find.text('กรุณาอัปเดตแอป'), findsOneWidget);
        expect(find.text('ไปที่สโตร์เพื่ออัปเดต'), findsOneWidget);
        expect(find.text('หน้า login'), findsNothing);
        await tester.binding.handlePopRoute();
        await tester.pump();
        expect(find.byType(ForceUpdatePage), findsOneWidget);
      });
    });

    flowTest(1, 'P7', 'เวอร์ชันต่ำกว่าล่าสุด → แนะนำแบบปิดได้ ไม่ถามซ้ำ', (tester, path) async {
      version(min: '1.0.0', latest: '1.2.0');
      await path.step('UV', 'ถามเวอร์ชันตอนเปิดแอป', () => openApp(tester));
      await path.step('RU', 'ป๊อปอัปแนะนำ กด "ไว้ทีหลัง" แล้วใช้แอปต่อ', () async {
        expect(find.text('มีแอปเวอร์ชันใหม่'), findsOneWidget);
        await tester.tap(find.text('ไว้ทีหลัง'));
        await settle(tester);
        expect(find.text('มีแอปเวอร์ชันใหม่'), findsNothing);
        final status = await AppUpdateService.check();
        expect(await AppUpdateService.shouldShowRecommended(status), isFalse, reason: 'ปิดแล้วไม่แนะนำซ้ำในเวอร์ชันเดิม');
      });
      await path.step('L', 'เข้าหน้าแอปได้ตามปกติ', () async {
        expect(find.text('หน้า login'), findsOneWidget);
        expect(find.byType(ForceUpdatePage), findsNothing);
      });
    });

    flowTest(1, 'P8', 'ล่าสุดแล้ว / ถามไม่ได้ → เข้าแอปตามปกติ', (tester, path) async {
      cm.routes['/core/app-version'] = const FakeReply.offline();
      await path.step('UV', 'ถามเวอร์ชันไม่ได้ (เน็ตหลุด) ไม่บล็อกผู้ใช้', () => openApp(tester));
      await path.step('L', 'ไม่มีหน้าอัปเดตหรือป๊อปอัป เข้าแอปได้', () async {
        expect(find.byType(ForceUpdatePage), findsNothing);
        expect(find.text('มีแอปเวอร์ชันใหม่'), findsNothing);
        expect(find.text('หน้า login'), findsOneWidget);
      });
    });
  });
}
