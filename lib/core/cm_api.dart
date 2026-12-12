import 'api_client.dart';
import 'token_store.dart';

/// ทางเข้า API กลาง cm-api (Laravel) ระหว่างย้ายจาก PHP เดิม
///
/// ที่อยู่มาจาก `--dart-define=CM_API_BASE=...` (เช่น dev `http://localhost:8088/api/v1`)
/// - ใส่ = แอปใช้ cm-api ในส่วนที่ย้ายแล้ว (ตอนนี้: login)
/// - ไม่ใส่ = ใช้ทางเดิม (build ที่ส่งสโตร์ระหว่างที่ cm-api ยังไม่ขึ้นเซิร์ฟเวอร์จริง)
///
/// เมื่อ cm-api ขึ้นเซิร์ฟเวอร์แล้ว ให้เปลี่ยนค่าเริ่มต้นเป็น
/// `https://www.cm-mecustomers.com/cm-api/api/v1` แล้วลบทางเดิมออก
class CmApi {
  CmApi._();

  /// ที่อยู่ cm-api (test เปลี่ยนได้)
  static String baseUrl = const String.fromEnvironment('CM_API_BASE');

  /// แอปใช้ cm-api อยู่หรือไม่
  static bool get enabled => baseUrl.isNotEmpty;

  /// build นี้ชี้ cm-api ตัว dev หรือเครื่องนักพัฒนาหรือไม่ (แสดงแถบเตือนทุกหน้า)
  /// ตัวจริง (www.cm-mecustomers.com) หรือไม่ใส่ค่า = false
  static bool get isDevServer {
    if (!enabled) return false;
    final host = (Uri.tryParse(baseUrl)?.host ?? '').toLowerCase();
    return host == 'dev.cm-mecustomers.com' ||
        host == 'localhost' ||
        host == '127.0.0.1';
  }

  /// ชื่อแอปที่ส่งไปกับ OTP (cm-api รองรับหลายแอป)
  static const String app = 'biddee';

  /// ที่อยู่เต็มของ [path] (ใช้กับคำขอที่ต้องตั้ง header เอง เช่น If-None-Match)
  static String url(String path) => _url(path);

  static String _url(String path) =>
      '${baseUrl.endsWith('/') ? baseUrl.substring(0, baseUrl.length - 1) : baseUrl}$path';

  /// เรียกโดยไม่แนบ token (เช่น ขอ/ยืนยัน OTP)
  static Future<dynamic> publicCall(String method, String path, {Object? body}) =>
      ApiClient.instance.envelope(method, _url(path), body: body);

  /// เรียกโดยแนบ token ของผู้ใช้ที่ login อยู่
  static Future<dynamic> call(String method, String path, {Object? body}) async =>
      ApiClient.instance.envelope(method, _url(path),
          body: body, token: await TokenStore.instance.read());

  /// POST multipart (ส่งไฟล์) โดยแนบ token · [files] = ชื่อช่อง → path ไฟล์ในเครื่อง · ชื่อช่องซ้ำได้ (เช่น `images[]`)
  static Future<dynamic> multipart(String path,
          {List<MapEntry<String, String>> fields = const [],
          List<MapEntry<String, String>> files = const []}) async =>
      ApiClient.instance.envelopeMultipart(_url(path),
          fields: fields, files: files, token: await TokenStore.instance.read());
}
