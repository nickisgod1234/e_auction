import 'package:shared_preferences/shared_preferences.dart';

import '../core/app_error.dart';
import '../core/app_log.dart';
import '../core/cm_api.dart';
import '../theme/bid_palette.dart';

/// ค่าธีมหน้าตาแอป: ค่าที่ผู้ใช้เลือกเอง (เก็บในเครื่อง) และค่าเริ่มต้นที่แอดมินตั้ง (cm-api)
///
/// - `GET /core/app-config?app=biddee` ไม่ต้อง login · เก็บค่าล่าสุดไว้ใช้ตอนออฟไลน์
/// - `GET /biddee/admin/settings`, `PUT /biddee/admin/settings/theme` เฉพาะแอดมิน
/// - ทางเดิม (ไม่มี CM_API_BASE) ไม่เรียกอะไร ใช้ค่าในเครื่องอย่างเดียว
class AppThemeService {
  AppThemeService._();

  static const userKey = 'app_theme_choice';
  static const defaultCacheKey = 'app_theme_default_cache';

  /// ธีมที่ผู้ใช้เลือกเอง (null = ตามค่าเริ่มต้นของระบบ)
  static Future<AppThemeId?> readUserChoice() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      return AppThemeId.fromKey(prefs.getString(userKey));
    } catch (error) {
      AppLog.w('อ่านธีมที่เลือกไม่ได้: ${error.runtimeType}');
      return null;
    }
  }

  static Future<void> saveUserChoice(AppThemeId? id) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      if (id == null) {
        await prefs.remove(userKey);
      } else {
        await prefs.setString(userKey, id.key);
      }
    } catch (error) {
      AppLog.w('บันทึกธีมที่เลือกไม่ได้: ${error.runtimeType}');
    }
  }

  /// ค่าเริ่มต้นล่าสุดที่เคยได้จากเซิร์ฟเวอร์
  static Future<AppThemeId?> readCachedDefault() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      return AppThemeId.fromKey(prefs.getString(defaultCacheKey));
    } catch (_) {
      return null;
    }
  }

  static Future<void> _cacheDefault(AppThemeId id) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(defaultCacheKey, id.key);
    } catch (_) {}
  }

  /// ถามค่าเริ่มต้นจากเซิร์ฟเวอร์ · ถามไม่ได้ (ออฟไลน์ / endpoint ยังไม่ขึ้น) คืน null
  static Future<AppThemeId?> fetchDefault() async {
    if (!CmApi.enabled) return null;
    try {
      final data = await CmApi.publicCall('GET', '/core/app-config?app=${CmApi.app}');
      final id = AppThemeId.fromKey(data is Map ? data['default_theme'] : null);
      if (id != null) await _cacheDefault(id);
      return id;
    } on AppError catch (error) {
      AppLog.w('อ่านธีมเริ่มต้นไม่ได้: ${error.kind.name}');
      return null;
    } catch (error) {
      AppLog.w('อ่านธีมเริ่มต้นไม่ได้: ${error.runtimeType}');
      return null;
    }
  }

  /// แอดมิน: ค่าตั้งปัจจุบัน (ธีมเริ่มต้น) · โยน [AppError] ถ้าไม่สำเร็จ
  static Future<AppThemeId> adminReadDefault() async {
    final data = await CmApi.call('GET', '/biddee/admin/settings');
    final theme = data is Map ? data['theme'] : null;
    return AppThemeId.fromKey(theme is Map ? theme['default_theme'] : null) ?? AppThemeId.current;
  }

  /// แอดมิน: ตั้งธีมเริ่มต้นของทั้งแอป · โยน [AppError] ถ้าไม่สำเร็จ
  static Future<AppThemeId> adminSetDefault(AppThemeId id) async {
    final data = await CmApi.call('PUT', '/biddee/admin/settings/theme', body: {'default_theme': id.key});
    final saved = AppThemeId.fromKey(data is Map ? data['default_theme'] : null) ?? id;
    await _cacheDefault(saved);
    return saved;
  }
}
