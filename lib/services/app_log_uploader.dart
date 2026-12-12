import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:flutter/widgets.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../core/app_log.dart';
import '../core/cm_api.dart';

/// ส่ง error ของแอปเข้า cm-api (`POST /core/app-logs`) ให้ทีมดูในหลังบ้านได้โดยไม่ต้องมีบัญชี Firebase
///
/// - Crashlytics ยังอยู่สำหรับแอปพังระดับ native · ตัวนี้เป็นที่ดู log หลักประจำวัน
/// - เก็บคิวในเครื่องก่อน (ไม่เกิน [maxQueue]) แล้วส่งเป็นชุดละ [batchSize] ทุก [interval]
///   และตอนกลับมาเปิดแอป · ส่งไม่ได้ (เน็ตหลุด, 429) เก็บไว้ส่งรอบหน้า
/// - ข้อความและ stack ปิดบังเบอร์โทรด้วย [AppLog.mask] ก่อนเก็บ · ไม่ส่ง token หรือรหัส OTP
/// - ทำงานเฉพาะเมื่อแอปใช้ cm-api ([CmApi.enabled])
class AppLogUploader with WidgetsBindingObserver {
  AppLogUploader({this.interval = const Duration(minutes: 2)});

  static AppLogUploader instance = AppLogUploader();

  static const int batchSize = 50;
  static const int maxQueue = 500;
  static const _queueKey = 'app_log_queue';
  static const _deviceKey = 'app_log_device_id';

  final Duration interval;
  Timer? _timer;
  bool _sending = false;
  Future<void> _pending = Future.value();

  /// เริ่มส่งเป็นรอบ และส่งทันทีตอนเริ่มกับตอนกลับมาเปิดแอป
  void start() {
    if (!CmApi.enabled || _timer != null) return;
    WidgetsBinding.instance.addObserver(this);
    _timer = Timer.periodic(interval, (_) => flush());
    unawaited(flush());
  }

  void stop() {
    _timer?.cancel();
    _timer = null;
    WidgetsBinding.instance.removeObserver(this);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) unawaited(flush());
  }

  /// เพิ่ม log เข้าคิว · [level] = warning / error / fatal
  Future<void> add(String level, String message,
      {Object? error, StackTrace? stack, Map<String, Object?>? context}) {
    if (!CmApi.enabled) return Future.value();
    final text = error == null || message.contains('$error') ? message : '$message: $error';
    final entry = <String, Object?>{
      'level': level,
      'message': _cut(AppLog.mask(text), 2000),
      if (stack != null) 'stack': _cut(AppLog.mask(stack.toString()), 16000),
      if (context != null && context.isNotEmpty) 'context': context,
      'occurred_at': DateTime.now().toUtc().toIso8601String(),
    };
    // ต่อคิวการเขียนทีละครั้ง กันสองรายการเขียนทับกัน
    _pending = _pending.then((_) => _append(entry)).catchError((_) {});
    return _pending;
  }

  Future<void> _append(Map<String, Object?> entry) async {
    final prefs = await SharedPreferences.getInstance();
    final queue = _read(prefs)..add(entry);
    final overflow = queue.length - maxQueue;
    if (overflow > 0) queue.removeRange(0, overflow); // ทิ้งของเก่าสุด
    await prefs.setString(_queueKey, jsonEncode(queue));
  }

  /// ส่งคิวที่ค้างอยู่ทีละชุด · คืนจำนวนรายการที่ส่งสำเร็จ
  Future<int> flush() async {
    if (!CmApi.enabled || _sending) return 0;
    _sending = true;
    var sent = 0;
    try {
      await _pending;
      final prefs = await SharedPreferences.getInstance();
      final device = await _deviceInfo(prefs);
      while (true) {
        final queue = _read(prefs);
        if (queue.isEmpty) break;
        final batch = queue.take(batchSize).toList();
        await CmApi.call('POST', '/core/app-logs', body: {...device, 'logs': batch});
        // ลบเฉพาะที่ส่งแล้ว (ระหว่างส่งอาจมีรายการใหม่ต่อท้าย)
        final latest = _read(prefs);
        await prefs.setString(_queueKey, jsonEncode(latest.skip(batch.length).toList()));
        sent += batch.length;
      }
    } catch (error) {
      // ส่งไม่ได้ เก็บไว้รอบหน้า · ห้ามเรียก AppLog.e ตรงนี้ จะวนกลับมาเข้าคิวเอง
      AppLog.w('ส่ง log เข้า cm-api ไม่สำเร็จ เก็บไว้ส่งรอบหน้า');
    } finally {
      _sending = false;
    }
    return sent;
  }

  /// จำนวนรายการที่รอส่ง (ใช้ใน test)
  Future<int> pendingCount() async {
    await _pending;
    return _read(await SharedPreferences.getInstance()).length;
  }

  List<Map<String, dynamic>> _read(SharedPreferences prefs) {
    try {
      final raw = prefs.getString(_queueKey);
      if (raw == null) return [];
      return (jsonDecode(raw) as List).map((e) => Map<String, dynamic>.from(e as Map)).toList();
    } catch (_) {
      return [];
    }
  }

  Future<Map<String, Object?>> _deviceInfo(SharedPreferences prefs) async {
    var deviceId = prefs.getString(_deviceKey);
    if (deviceId == null) {
      // เลขสุ่มของเครื่องนี้ ไม่ผูกกับตัวตนผู้ใช้ ใช้นับว่าปัญหาเกิดกี่เครื่อง
      final rnd = Random.secure();
      deviceId = List.generate(16, (_) => rnd.nextInt(256).toRadixString(16).padLeft(2, '0')).join();
      await prefs.setString(_deviceKey, deviceId);
    }
    String version = '', build = '';
    try {
      final info = await PackageInfo.fromPlatform();
      version = info.version;
      build = info.buildNumber;
    } catch (_) {}
    return {
      'app': CmApi.app,
      'app_version': version,
      'build': build,
      'platform': Platform.isIOS ? 'ios' : (Platform.isAndroid ? 'android' : Platform.operatingSystem),
      'os_version': Platform.operatingSystemVersion,
      'device_id': deviceId,
    };
  }

  static String _cut(String text, int max) => text.length <= max ? text : text.substring(0, max);
}
