import 'package:e_auction/core/api_client.dart';
import 'package:e_auction/core/app_log.dart';
import 'package:e_auction/core/cm_api.dart';
import 'package:e_auction/services/auth_service/cm_auth_service.dart';
import 'package:e_auction/views/config/config_prod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:e_auction/core/app_url.dart';

/// ข้อมูลโปรไฟล์ที่หน้าโปรไฟล์ใช้ (หน้าจอไม่ยิง API เอง)
class ProfileService {
  /// ที่อยู่รูปโปรไฟล์ของผู้ใช้ที่ login อยู่ ไม่มีรูปหรือโหลดไม่ได้คืน null
  ///
  /// - ทาง cm-api: ใช้ `avatar_url` ที่บันทึกไว้ตอน login ไม่เรียกเซิร์ฟเวอร์ HR เดิม
  /// - ทางเดิม: ถาม `check_phone.php` ด้วยเบอร์ในเครื่อง · ไม่ log body เพราะเซิร์ฟเวอร์เดิมส่งรหัสผ่านมาด้วย (⚠3)
  static Future<String?> profilePictureUrl() async {
    final prefs = await SharedPreferences.getInstance();
    if (CmApi.enabled) {
      final saved = prefs.getString('profile_picture') ?? '';
      return saved.isEmpty ? null : saved;
    }

    final phone = prefs.getString('phone_number') ?? '';
    if (phone.isEmpty) return null;
    try {
      final data = await ApiClient.instance.postJson(
          '${Config.apiUrlotpsever}login_phone_local/check_phone.php', {'phone_number': phone});
      if (data is! Map || data['success'] != true || data['data'] is! Map) return null;
      return resolvePictureUrl((data['data'] as Map)['profile_picture']?.toString(), Config.apiUrlotpsever);
    } catch (error) {
      AppLog.w('โหลดรูปโปรไฟล์ไม่ได้: ${error.runtimeType}');
      return null;
    }
  }

  /// อัปโหลดรูปโปรไฟล์ใหม่ (ทาง cm-api เท่านั้น) → URL รูปใหม่
  static Future<String?> uploadAvatar(String path) => const CmAuthService().uploadAvatar(path);

  /// ลบรูปโปรไฟล์ (ทาง cm-api เท่านั้น)
  static Future<void> deleteAvatar() => const CmAuthService().deleteAvatar();

  /// แปลง path รูปจากเซิร์ฟเวอร์เป็น URL เต็ม (ได้ URL เต็มมาแล้วใช้ตามนั้น) · [base] ลงท้ายด้วย `/`
  static String? resolvePictureUrl(String? path, String base) {
    if (path == null || path.isEmpty) return null;
    if (path.startsWith('http')) return AppUrl.secure(path);
    return '$base${path.startsWith('/') ? path.substring(1) : path}';
  }
}
