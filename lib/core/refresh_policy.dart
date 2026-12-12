import 'dart:async';

import 'package:flutter/widgets.dart';

import 'app_log.dart';

/// เหตุที่ [RefreshPolicy] สั่งดึงข้อมูล (หน้าจอเลือกดึงแบบเบาหรือเต็มตามเหตุได้)
enum RefreshReason {
  /// ครบรอบเวลา
  timer,

  /// ได้ push ที่เกี่ยวกับหน้านี้
  push,

  /// แอปกลับมาเปิดจากเบื้องหลัง
  resume,

  /// หน้าจอสั่งเอง (เช่น เปิดหน้า กดรีเฟรช)
  manual,
}

/// ตัวกำหนดจังหวะดึงข้อมูลซ้ำของหน้าจอ (F1 "แอปถามเซิร์ฟเวอร์ถี่เกินไป")
///
/// - รอบเวลาปรับได้ทุกรอบ: [interval] ถูกเรียกใหม่ทุกครั้งที่ตั้งรอบถัดไป · คืน null = ไม่ดึงตามเวลา (รอ push / กลับมาเปิด)
/// - แอปอยู่เบื้องหลัง (paused / hidden / detached): หยุดทั้งหมด · กลับมาเปิด (resumed): ดึงทันทีแล้วนับรอบใหม่
/// - มีหน้าอื่นทับ ([isActive] คืน false เช่น `ModalRoute.isCurrent` เป็น false): ไม่ดึง แต่จำไว้ว่าพลาดรอบ
///   แล้วตรวจทุก [coveredCheck] (ตรวจค่าในเครื่องอย่างเดียว ไม่ยิงเซิร์ฟเวอร์) กลับมาอยู่หน้าบนสุดเมื่อไหร่ดึงทันที
/// - ได้ push ที่ `type` อยู่ใน [pushTypes] และผ่าน [pushFilter] (เช่น session_id ตรงห้องที่เปิด): ดึงทันที
/// - ไม่ดึงซ้อน: ระหว่างดึงอยู่มีคำสั่งใหม่ จะดึงต่ออีกรอบเดียวหลังรอบนี้เสร็จ
/// - [dispose] ยกเลิก Timer, push และตัวฟังสถานะแอปครบ · หลัง dispose ไม่เรียก [onRefresh] อีก
///
/// ไม่ใช่ framework: เป็นแค่ Timer + WidgetsBindingObserver + StreamSubscription ที่หลายหน้าใช้ร่วมกัน
class RefreshPolicy with WidgetsBindingObserver {
  RefreshPolicy({
    required this.onRefresh,
    this.interval,
    this.isActive,
    Stream<Map<String, String>>? pushes,
    this.pushTypes = const {},
    this.pushFilter,
    this.coveredCheck = const Duration(seconds: 2),
  }) : _pushes = pushes;

  /// งานดึงข้อมูลของหน้าจอ · error ที่หลุดออกมาจะถูกจดลง log แล้วนับรอบต่อ
  final Future<void> Function(RefreshReason reason) onRefresh;

  /// ช่วงถึงรอบถัดไป (เรียกใหม่ทุกครั้ง จึงปรับตามสถานะได้) · null หรือคืน null = ไม่ดึงตามเวลา
  final Duration? Function()? interval;

  /// หน้ายังอยู่บนสุดหรือไม่ · null = ถือว่าอยู่เสมอ
  final bool Function()? isActive;

  /// ชนิด push (`data['type']`) ที่ให้ดึงทันที
  final Set<String> pushTypes;

  /// กรอง push เพิ่ม (เช่น ห้องหรือประมูลตรงกับหน้านี้) · null = ทุกอันที่ชนิดตรง
  final bool Function(Map<String, String> data)? pushFilter;

  /// ระยะตรวจซ้ำตอนมีหน้าอื่นทับ
  final Duration coveredCheck;

  final Stream<Map<String, String>>? _pushes;

  Timer? _timer;
  StreamSubscription<Map<String, String>>? _pushSub;
  bool _started = false;
  bool _disposed = false;
  bool _background = false;
  bool _running = false;
  bool _missed = false;
  RefreshReason? _queued;

  /// เริ่มทำงานแล้วและยังไม่ dispose
  bool get isStarted => _started && !_disposed;

  /// แอปอยู่เบื้องหลัง (หยุดดึงอยู่)
  bool get isInBackground => _background;

  /// เริ่มฟังสถานะแอปและ push แล้วตั้งรอบแรก · [immediate] = ดึงทันทีหนึ่งครั้งก่อน
  void start({bool immediate = false}) {
    if (_disposed || _started) return;
    _started = true;
    WidgetsBinding.instance.addObserver(this);
    final pushes = _pushes;
    if (pushes != null && pushTypes.isNotEmpty) {
      _pushSub = pushes.listen(_onPush);
    }
    if (immediate) {
      unawaited(refreshNow(RefreshReason.manual));
    } else {
      _schedule();
    }
  }

  /// คำนวณรอบใหม่ทันที (เรียกเมื่อสถานะที่ใช้คิด [interval] เปลี่ยน เช่น มีคนเพิ่งเสนอราคา)
  void reschedule() {
    if (!isStarted || _background || _running) return;
    _schedule();
  }

  /// ดึงเดี๋ยวนี้ · ระหว่างดึงอยู่ = ต่อคิวไว้หนึ่งรอบ
  Future<void> refreshNow([RefreshReason reason = RefreshReason.manual]) async {
    if (_disposed) return;
    if (_running) {
      _queued = reason;
      return;
    }
    _running = true;
    _missed = false;
    _timer?.cancel();
    _timer = null;
    try {
      await onRefresh(reason);
    } catch (error) {
      AppLog.w('ดึงข้อมูลรอบ ${reason.name} ไม่สำเร็จ: ${error.runtimeType}');
    } finally {
      _running = false;
      if (!_disposed) {
        final queued = _queued;
        _queued = null;
        if (queued != null) {
          unawaited(refreshNow(queued));
        } else if (_started && !_background) {
          if (_missed) {
            _timer = Timer(coveredCheck, _checkCovered); // พลาด push ระหว่างดึงตอนถูกทับ: ตรวจถี่แทนรอรอบปกติ
          } else {
            _schedule();
          }
        }
      }
    }
  }

  void _schedule() {
    _timer?.cancel();
    _timer = null;
    if (_disposed || _background) return;
    final next = interval?.call();
    if (next == null) return;
    _timer = Timer(next, _tick);
  }

  void _tick() {
    _timer = null;
    if (_disposed || _background) return;
    if (!_active) {
      _missed = true;
      _timer = Timer(coveredCheck, _checkCovered);
      return;
    }
    unawaited(refreshNow(RefreshReason.timer));
  }

  /// ระหว่างมีหน้าอื่นทับ: ตรวจทุก [coveredCheck] ว่ากลับมาอยู่บนสุดหรือยัง (ไม่ยิงเซิร์ฟเวอร์)
  void _checkCovered() {
    _timer = null;
    if (_disposed || _background) return;
    if (!_active) {
      _timer = Timer(coveredCheck, _checkCovered);
      return;
    }
    if (_missed) {
      unawaited(refreshNow(RefreshReason.timer));
    } else {
      _schedule();
    }
  }

  bool get _active {
    final check = isActive;
    if (check == null) return true;
    try {
      return check();
    } catch (_) {
      return false; // หน้าถูกปิดไปแล้ว (context ใช้ไม่ได้)
    }
  }

  void _onPush(Map<String, String> data) {
    if (_disposed) return;
    if (!pushTypes.contains(data['type'])) return;
    final filter = pushFilter;
    if (filter != null && !filter(data)) return;
    if (_background) {
      _missed = true; // กลับมาเปิดแล้วดึงอยู่แล้ว
      return;
    }
    if (!_active) {
      // จดไว้แล้วตรวจทุก coveredCheck แทน Timer รอบปกติที่อาจค้างอยู่ (ไม่งั้นกลับมาบนสุดแล้วต้องรอถึงรอบปกติ เช่น 2 นาที)
      _missed = true;
      if (!_running) {
        _timer?.cancel();
        _timer = Timer(coveredCheck, _checkCovered);
      }
      return;
    }
    unawaited(refreshNow(RefreshReason.push));
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (!isStarted) return;
    switch (state) {
      case AppLifecycleState.resumed:
        if (!_background) return;
        _background = false;
        if (!_active) {
          _missed = true;
          _timer?.cancel();
          _timer = Timer(coveredCheck, _checkCovered);
          return;
        }
        unawaited(refreshNow(RefreshReason.resume));
      case AppLifecycleState.paused:
      case AppLifecycleState.hidden:
      case AppLifecycleState.detached:
        _background = true;
        _timer?.cancel();
        _timer = null;
      case AppLifecycleState.inactive:
        break; // ชั่วคราว (เช่น ดึงศูนย์ควบคุมลงมา) ไม่หยุด
    }
  }

  /// เลิกใช้: ยกเลิก Timer, push และตัวฟังสถานะแอป
  void dispose() {
    if (_disposed) return;
    _disposed = true;
    _timer?.cancel();
    _timer = null;
    unawaited(_pushSub?.cancel());
    _pushSub = null;
    if (_started) WidgetsBinding.instance.removeObserver(this);
  }
}
