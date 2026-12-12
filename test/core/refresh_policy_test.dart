// RefreshPolicy: รอบเวลาปรับได้ · กลับมาเปิดดึงทันที · เบื้องหลังหยุด · หน้าอื่นทับไม่ดึง · กรอง push · dispose ครบ
import 'dart:async';

import 'package:e_auction/core/refresh_policy.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late List<RefreshReason> calls;
  late StreamController<Map<String, String>> pushes;

  setUp(() {
    calls = [];
    pushes = StreamController<Map<String, String>>.broadcast();
  });

  tearDown(() => pushes.close());

  Future<void> onRefresh(RefreshReason r) async => calls.add(r);

  testWidgets('ดึงตามรอบ และรอบถัดไปคิดใหม่จาก interval ทุกครั้ง', (tester) async {
    var every = const Duration(seconds: 10);
    final policy = RefreshPolicy(onRefresh: onRefresh, interval: () => every)..start();

    await tester.pump(const Duration(seconds: 9));
    expect(calls, isEmpty);
    await tester.pump(const Duration(seconds: 1));
    expect(calls, [RefreshReason.timer]);

    // ใกล้ปิด: รอบถัดไปเหลือ 3 วิ
    every = const Duration(seconds: 3);
    await tester.pump(const Duration(seconds: 10)); // รอบที่ตั้งไว้แล้ว (10 วิ)
    expect(calls.length, 2);
    await tester.pump(const Duration(seconds: 3));
    expect(calls.length, 3);
    await tester.pump(const Duration(seconds: 3));
    expect(calls.length, 4);
    policy.dispose();
  });

  testWidgets('reschedule ใช้ช่วงใหม่ทันที · interval คืน null = ไม่ดึงตามเวลา', (tester) async {
    Duration? every = const Duration(seconds: 30);
    final policy = RefreshPolicy(onRefresh: onRefresh, interval: () => every)..start();

    every = const Duration(seconds: 3);
    policy.reschedule();
    await tester.pump(const Duration(seconds: 3));
    expect(calls, [RefreshReason.timer]);

    every = null;
    await tester.pump(const Duration(seconds: 3));
    expect(calls.length, 2, reason: 'รอบที่ตั้งไว้ก่อนเปลี่ยนยังทำงาน');
    await tester.pump(const Duration(minutes: 5));
    expect(calls.length, 2, reason: 'ไม่มีรอบใหม่แล้ว');
    policy.dispose();
  });

  testWidgets('start(immediate) ดึงทันทีหนึ่งครั้ง', (tester) async {
    final policy = RefreshPolicy(onRefresh: onRefresh, interval: () => const Duration(seconds: 10))
      ..start(immediate: true);
    await tester.pump();
    expect(calls, [RefreshReason.manual]);
    await tester.pump(const Duration(seconds: 10));
    expect(calls, [RefreshReason.manual, RefreshReason.timer]);
    policy.dispose();
  });

  testWidgets('แอปไปเบื้องหลัง: หยุดดึง · กลับมาเปิด: ดึงทันทีแล้วนับรอบใหม่', (tester) async {
    final policy = RefreshPolicy(onRefresh: onRefresh, interval: () => const Duration(seconds: 10))..start();

    policy.didChangeAppLifecycleState(AppLifecycleState.inactive);
    policy.didChangeAppLifecycleState(AppLifecycleState.hidden);
    policy.didChangeAppLifecycleState(AppLifecycleState.paused);
    expect(policy.isInBackground, isTrue);
    await tester.pump(const Duration(minutes: 2));
    expect(calls, isEmpty, reason: 'อยู่เบื้องหลังไม่ดึงเลย');

    policy.didChangeAppLifecycleState(AppLifecycleState.hidden);
    policy.didChangeAppLifecycleState(AppLifecycleState.inactive);
    policy.didChangeAppLifecycleState(AppLifecycleState.resumed);
    await tester.pump();
    expect(calls, [RefreshReason.resume]);
    await tester.pump(const Duration(seconds: 10));
    expect(calls, [RefreshReason.resume, RefreshReason.timer]);
    policy.dispose();
  });

  testWidgets('inactive อย่างเดียว (ดึงศูนย์ควบคุม) ไม่หยุด และ resumed ซ้ำไม่ดึงเพิ่ม', (tester) async {
    final policy = RefreshPolicy(onRefresh: onRefresh, interval: () => const Duration(seconds: 10))..start();
    policy.didChangeAppLifecycleState(AppLifecycleState.inactive);
    policy.didChangeAppLifecycleState(AppLifecycleState.resumed);
    await tester.pump();
    expect(calls, isEmpty);
    await tester.pump(const Duration(seconds: 10));
    expect(calls, [RefreshReason.timer]);
    policy.dispose();
  });

  testWidgets('ฟังสถานะแอปจาก WidgetsBinding จริง', (tester) async {
    final policy = RefreshPolicy(onRefresh: onRefresh, interval: () => const Duration(seconds: 10))..start();
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    await tester.pump(const Duration(seconds: 30));
    expect(calls, isEmpty);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pump();
    expect(calls, [RefreshReason.resume]);
    policy.dispose();
  });

  testWidgets('มีหน้าอื่นทับ: ไม่ดึง · กลับมาบนสุดแล้วดึงทันทีเพราะพลาดรอบ', (tester) async {
    var active = true;
    final policy = RefreshPolicy(
      onRefresh: onRefresh,
      interval: () => const Duration(seconds: 30),
      isActive: () => active,
    )..start();

    active = false;
    await tester.pump(const Duration(seconds: 30));
    await tester.pump(const Duration(minutes: 2));
    expect(calls, isEmpty);

    active = true;
    await tester.pump(const Duration(seconds: 2));
    expect(calls, [RefreshReason.timer]);
    policy.dispose();
  });

  testWidgets('push ตอนถูกทับขณะ Timer รอบปกติยังค้าง: กลับมาบนสุดแล้วดึงภายใน coveredCheck ไม่รอรอบปกติ', (tester) async {
    var active = true;
    final policy = RefreshPolicy(
      onRefresh: onRefresh,
      interval: () => const Duration(minutes: 2),
      isActive: () => active,
      pushes: pushes.stream,
      pushTypes: const {'chat_message'},
    )..start();

    await tester.pump(const Duration(seconds: 10));
    active = false;
    pushes.add({'type': 'chat_message'});
    await tester.pump();
    expect(calls, isEmpty, reason: 'ถูกทับ ไม่ดึง');

    await tester.pump(const Duration(seconds: 5));
    active = true;
    await tester.pump(const Duration(seconds: 2));
    expect(calls, [RefreshReason.timer], reason: 'พลาด push ไว้ ดึงทันทีที่กลับมาบนสุด');
    policy.dispose();
  });

  testWidgets('push: ชนิดและตัวกรองตรงเท่านั้นที่ดึงทันที', (tester) async {
    final policy = RefreshPolicy(
      onRefresh: onRefresh,
      interval: () => const Duration(minutes: 5),
      pushes: pushes.stream,
      pushTypes: const {'chat_message'},
      pushFilter: (d) => d['session_id'] == '5',
    )..start();

    pushes.add({'type': 'outbid', 'auction_id': '5'});
    pushes.add({'type': 'chat_message', 'session_id': '6'});
    await tester.pump();
    expect(calls, isEmpty);

    pushes.add({'type': 'chat_message', 'session_id': '5'});
    await tester.pump();
    expect(calls, [RefreshReason.push]);
    policy.dispose();
  });

  testWidgets('push ตอนอยู่เบื้องหลัง ไม่ดึง (กลับมาเปิดดึงอยู่แล้ว)', (tester) async {
    final policy = RefreshPolicy(
      onRefresh: onRefresh,
      pushes: pushes.stream,
      pushTypes: const {'chat_message'},
    )..start();
    policy.didChangeAppLifecycleState(AppLifecycleState.paused);
    pushes.add({'type': 'chat_message'});
    await tester.pump();
    expect(calls, isEmpty);
    policy.didChangeAppLifecycleState(AppLifecycleState.resumed);
    await tester.pump();
    expect(calls, [RefreshReason.resume]);
    policy.dispose();
  });

  testWidgets('ไม่ดึงซ้อน: คำสั่งระหว่างดึงอยู่ต่อคิวไว้รอบเดียว', (tester) async {
    final gate = Completer<void>();
    var running = 0;
    var maxRunning = 0;
    final policy = RefreshPolicy(
      onRefresh: (r) async {
        calls.add(r);
        running++;
        if (running > maxRunning) maxRunning = running;
        if (calls.length == 1) await gate.future;
        running--;
      },
      pushes: pushes.stream,
      pushTypes: const {'outbid'},
    )..start(immediate: true);
    await tester.pump();
    pushes.add({'type': 'outbid'});
    pushes.add({'type': 'outbid'});
    await tester.pump();
    expect(calls, [RefreshReason.manual]);
    gate.complete();
    await tester.pump();
    await tester.pump();
    expect(calls, [RefreshReason.manual, RefreshReason.push]);
    expect(maxRunning, 1);
    policy.dispose();
  });

  testWidgets('error จาก onRefresh ไม่ทำให้รอบหยุด', (tester) async {
    final policy = RefreshPolicy(
      onRefresh: (r) async {
        calls.add(r);
        throw StateError('เน็ตหลุด');
      },
      interval: () => const Duration(seconds: 10),
    )..start();
    await tester.pump(const Duration(seconds: 10));
    await tester.pump(const Duration(seconds: 10));
    expect(calls.length, 2);
    policy.dispose();
  });

  testWidgets('dispose: ไม่มี Timer ค้าง ไม่ฟัง push และสถานะแอปอีก', (tester) async {
    final policy = RefreshPolicy(
      onRefresh: onRefresh,
      interval: () => const Duration(seconds: 3),
      pushes: pushes.stream,
      pushTypes: const {'outbid'},
    )..start();
    expect(pushes.hasListener, isTrue);
    policy.dispose();
    expect(pushes.hasListener, isFalse);
    expect(policy.isStarted, isFalse);
    pushes.add({'type': 'outbid'});
    policy.didChangeAppLifecycleState(AppLifecycleState.paused);
    policy.didChangeAppLifecycleState(AppLifecycleState.resumed);
    await policy.refreshNow();
    await tester.pump(const Duration(minutes: 1));
    expect(calls, isEmpty);
    // testWidgets จะล้มเองถ้ายังมี Timer ค้างตอนจบ
  });
}
