import 'dart:io';

import 'package:package_info_plus/package_info_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../core/app_error.dart';
import '../core/app_log.dart';
import '../core/cm_api.dart';

/// ผลการเช็คเวอร์ชัน
enum AppUpdateLevel {
  /// ล่าสุดแล้ว / ไม่ได้ตั้ง / ถามไม่ได้
  none,

  /// ต่ำกว่าล่าสุด: แนะนำแบบปิดได้
  recommended,

  /// ต่ำกว่าขั้นต่ำ: ต้องอัปเดตก่อนใช้งาน
  required,
}

class AppUpdateStatus {
  const AppUpdateStatus(this.level,
      {required this.current, this.latest, this.storeUrl, this.message});

  final AppUpdateLevel level;

  /// เวอร์ชันของแอปที่ติดตั้งอยู่
  final String current;

  /// เวอร์ชันล่าสุดในสโตร์ (ไม่ได้ตั้ง = null)
  final String? latest;

  /// ลิงก์สโตร์ (ไม่ได้ตั้ง = null)
  final String? storeUrl;

  /// ข้อความเพิ่มเติมจากหลังบ้าน
  final String? message;
}

/// บังคับอัปเดตแอป (cm-api `GET /core/app-version` สัญญาข้อ 9)
///
/// - ทำงานเฉพาะทาง cm-api · ทางเดิมคืน [AppUpdateLevel.none] โดยไม่เรียกอะไร
/// - ถามไม่ได้ (เน็ตหลุด/เซิร์ฟเวอร์ล่ม) = ใช้แอปต่อได้ ไม่บล็อกผู้ใช้
/// - แนะนำแบบปิดได้ เตือนครั้งเดียวต่อเวอร์ชันล่าสุด ([dismissRecommended])
class AppUpdateService {
  AppUpdateService._();

  /// test เปลี่ยนได้
  static Future<String> Function() currentVersion =
      () async => (await PackageInfo.fromPlatform()).version;
  static String Function() platform = () => Platform.isIOS ? 'ios' : 'android';

  static const _dismissedKey = 'app_update_dismissed_latest';

  static Future<AppUpdateStatus> check() async {
    if (!CmApi.enabled) return const AppUpdateStatus(AppUpdateLevel.none, current: '');
    String current;
    try {
      current = await currentVersion();
    } catch (error) {
      AppLog.w('อ่านเวอร์ชันแอปไม่ได้: $error');
      return const AppUpdateStatus(AppUpdateLevel.none, current: '');
    }
    try {
      final data = await CmApi.publicCall('GET', '/core/app-version?platform=${platform()}');
      final d = data is Map ? data : const {};
      String? s(Object? v) => (v == null || '$v'.trim().isEmpty) ? null : '$v'.trim();
      final min = s(d['min_version']);
      final latest = s(d['latest_version']);
      final level = (min != null && compare(current, min) < 0)
          ? AppUpdateLevel.required
          : (latest != null && compare(current, latest) < 0)
              ? AppUpdateLevel.recommended
              : AppUpdateLevel.none;
      return AppUpdateStatus(level,
          current: current, latest: latest, storeUrl: s(d['store_url']), message: s(d['message']));
    } on AppError catch (error) {
      AppLog.w('เช็คเวอร์ชันแอปไม่ได้: ${error.kind.name}');
      return AppUpdateStatus(AppUpdateLevel.none, current: current);
    }
  }

  /// ควรแสดงคำแนะนำหรือไม่ (เคยปิดของเวอร์ชันนี้แล้วไม่แสดงซ้ำ)
  static Future<bool> shouldShowRecommended(AppUpdateStatus status) async {
    if (status.level != AppUpdateLevel.recommended) return false;
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString(_dismissedKey) != status.latest;
  }

  static Future<void> dismissRecommended(AppUpdateStatus status) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_dismissedKey, status.latest ?? '');
  }

  /// เทียบเวอร์ชันแบบตัวเลขทีละส่วน (1.10.0 > 1.9.9 · 1.1 = 1.1.0) · ตัด +บิลด์ และ -ป้าย ออก
  static int compare(String a, String b) {
    List<int> parts(String v) =>
        v.split(RegExp(r'[+-]')).first.split('.').map((e) => int.tryParse(e) ?? 0).toList();
    final x = parts(a), y = parts(b);
    for (var i = 0; i < (x.length > y.length ? x.length : y.length); i++) {
      final d = (i < x.length ? x[i] : 0).compareTo(i < y.length ? y[i] : 0);
      if (d != 0) return d;
    }
    return 0;
  }
}
