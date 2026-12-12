import 'package:http/http.dart' as http;

import 'app_error.dart';
import 'app_log.dart';
import 'cm_api.dart';

/// กันทาง cm-api ไม่ให้ย้อนไปเรียก ERP / HR-API เดิม (แยกขาด 30 พ.ย. 2026)
///
/// - ห่อตัวเชื่อมต่อของ [ApiClient] ทุกคำขอของแอปจึงผ่านตรงนี้
/// - เมื่อ [CmApi.enabled]: คำขอไปโดเมนเดิม (cm-mecustomers.com / cm-mejobs.com) ที่ไม่ใช่ cm-api ถูกหยุดก่อนออกจากเครื่อง
///   โยน [AppError] และรายงานผ่าน [AppLog.e] (ขึ้น Crashlytics + log หลังบ้าน) ให้รู้ว่ายังมีจุดที่ไม่ได้ย้าย
/// - รูปภาพ (jpg/png/gif/webp) ยังโหลดได้ เพราะรูปโปรไฟล์เดิมบางรูปเป็น URL เดิม
/// - ทางเดิม (ไม่มี CM_API_BASE) ไม่มีผลใดๆ
class LegacyGuard {
  LegacyGuard._();

  static const legacyHosts = ['cm-mecustomers.com', 'cm-mejobs.com'];

  static final _image = RegExp(r'\.(jpe?g|png|gif|webp)$', caseSensitive: false);

  /// [url] เป็นคำขอไประบบเดิมที่ทาง cm-api ห้ามเรียกหรือไม่
  static bool blocks(Uri url) {
    if (!CmApi.enabled) return false;
    if (url.toString().startsWith(CmApi.baseUrl)) return false;
    final host = url.host.toLowerCase();
    final legacy = legacyHosts.any((h) => host == h || host.endsWith('.$h'));
    if (!legacy) return false;
    return !_image.hasMatch(url.path);
  }
}

/// ตัวเชื่อมต่อที่หยุดคำขอไประบบเดิมเมื่อแอปใช้ cm-api
class LegacyGuardClient extends http.BaseClient {
  LegacyGuardClient(this._inner);

  final http.Client _inner;

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) {
    if (LegacyGuard.blocks(request.url)) {
      AppLog.e('ทาง cm-api เรียกระบบเดิม ${request.method} ${request.url.host}${request.url.path}');
      return Future.error(AppError(AppErrorKind.unknown, cause: 'legacy endpoint blocked: ${request.url.path}'));
    }
    return _inner.send(request);
  }

  @override
  void close() => _inner.close();
}
