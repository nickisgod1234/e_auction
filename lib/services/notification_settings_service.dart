import 'package:shared_preferences/shared_preferences.dart';

import '../core/cm_api.dart';
import 'auth_service/cm_auth_service.dart';

/// ค่าแจ้งเตือนของบัญชี (`/biddee/me/notification-settings` · ทาง cm-api 8 ธ.ค. 2026)
class NotificationSettings {
  const NotificationSettings({required this.dailyNew, required this.marketingOptIn});

  /// รับสรุปประมูลใหม่รายวัน (ไม่นับเป็นการตลาด · ค่าเริ่มต้นเปิด)
  final bool dailyNew;

  /// รับข่าวสาร/โปรโมชัน (opt-out · ค่าเริ่มต้นเปิด)
  final bool marketingOptIn;
}

/// สวิตช์ "สรุปประมูลใหม่รายวัน" (daily_new)
///
/// เซิร์ฟเวอร์ส่ง push `daily_new` รายคนเข้าหัวข้อ `eauction_user_<customer_id>` ที่แอปสมัครอยู่แล้ว
/// เฉพาะคนที่ไม่ได้ปิด → แอปไม่ต้อง subscribe/unsubscribe หัวข้อเพิ่ม แค่ส่งค่าขึ้นเซิร์ฟเวอร์
class NotificationSettingsService {
  const NotificationSettingsService();

  /// ค่าในเครื่อง (บันทึกตอน login / GET /biddee/me `notify_daily_new` / ทุกครั้งที่สลับ) · ไม่เคยได้ค่า = เปิด
  Future<bool> dailyNewCached() async =>
      (await SharedPreferences.getInstance()).getBool(CmAuthService.dailyNewKey) ?? true;

  /// อ่านจากเซิร์ฟเวอร์แล้วจำในเครื่อง · ไม่สำเร็จโยน AppError
  Future<NotificationSettings> load() async => _save(await CmApi.call('GET', '/biddee/me/notification-settings'));

  /// เปิด/ปิดสรุปรายวัน · ไม่สำเร็จโยน AppError (หน้าจอคืนสวิตช์เป็นค่าเดิม)
  Future<NotificationSettings> setDailyNew(bool value) async =>
      _save(await CmApi.call('PUT', '/biddee/me/notification-settings', body: {'daily_new': value}));

  Future<NotificationSettings> _save(Object? data) async {
    final m = data is Map ? data : const {};
    final prefs = await SharedPreferences.getInstance();
    final daily = m['daily_new'] is bool ? m['daily_new'] as bool : (prefs.getBool(CmAuthService.dailyNewKey) ?? true);
    await prefs.setBool(CmAuthService.dailyNewKey, daily);
    final marketing = m['marketing_opt_in'] is bool
        ? m['marketing_opt_in'] as bool
        : (prefs.getBool(CmAuthService.marketingOptInKey) ?? true);
    if (m['marketing_opt_in'] is bool) await prefs.setBool(CmAuthService.marketingOptInKey, marketing);
    return NotificationSettings(dailyNew: daily, marketingOptIn: marketing);
  }
}
