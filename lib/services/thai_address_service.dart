import 'dart:convert';
import 'dart:io';

import 'package:path_provider/path_provider.dart';

import '../core/api_client.dart';
import '../core/app_error.dart';
import '../core/app_log.dart';
import '../core/cm_api.dart';

/// จังหวัด → อำเภอ → ตำบล ทาง cm-api (`GET /core/thai-addresses` ไม่ต้อง login)
///
/// - ต้นไม้ชื่อช่องเดียวกับ get_address_data.php เดิม dropdown เดิมใช้ต่อได้
///   `[{id, name_th, name_en, districts: [{id, name_th, name_en, sub_districts: [{id, name_th, name_en, zip_code}]}]}]`
/// - ทั้งก้อน ~760 KB จึงเก็บไว้ในเครื่องพร้อม ETag ครั้งถัดไปส่ง `If-None-Match` ได้ 304 = ใช้ของในเครื่อง
/// - เน็ตหลุดแต่มีของในเครื่อง ใช้ของในเครื่องต่อ · ในรอบเปิดแอปเดียวกันโหลดครั้งเดียว
class ThaiAddressService {
  ThaiAddressService._();

  static const _fileName = 'thai_addresses.json';

  /// โฟลเดอร์เก็บแคช (test เปลี่ยนได้) · null = โฟลเดอร์ application support ของแอป
  static Directory? cacheDir;

  static List<Map<String, dynamic>>? _memory;

  /// ล้างแคชในหน่วยความจำ (ใช้ใน test)
  static void resetMemory() => _memory = null;

  static Future<List<Map<String, dynamic>>> load() async {
    final memory = _memory;
    if (memory != null) return memory;

    final file = await _cacheFile();
    final cached = await _readCache(file);
    try {
      final response = await ApiClient.instance.raw.get(
        Uri.parse(CmApi.url('/core/thai-addresses')),
        headers: {
          'Accept': 'application/json',
          if (cached != null) 'If-None-Match': cached.etag,
        },
      );
      if (response.statusCode == 304 && cached != null) {
        return _memory = cached.data;
      }
      final json = ApiClient.decode(utf8.decode(response.bodyBytes));
      if (response.statusCode != 200 || json is! Map || json['ok'] != true || json['data'] is! List) {
        throw AppError(AppErrorKind.server, statusCode: response.statusCode);
      }
      final data = _rows(json['data'] as List);
      final etag = response.headers['etag'];
      if (file != null && etag != null && etag.isNotEmpty) {
        try {
          await file.writeAsString(jsonEncode({'etag': etag, 'data': data}));
        } catch (error) {
          AppLog.w('บันทึกแคชที่อยู่ไม่ได้: ${error.runtimeType}');
        }
      }
      return _memory = data;
    } catch (error) {
      if (cached != null) {
        AppLog.w('โหลดที่อยู่ใหม่ไม่ได้ ใช้ของในเครื่อง: ${error.runtimeType}');
        return _memory = cached.data;
      }
      throw AppError.from(error);
    }
  }

  static Future<File?> _cacheFile() async {
    try {
      final dir = cacheDir ?? await getApplicationSupportDirectory();
      return File('${dir.path}/$_fileName');
    } catch (_) {
      return null; // ไม่มีที่เก็บ (เช่น ใน test) โหลดจากเซิร์ฟเวอร์อย่างเดียว
    }
  }

  static Future<({String etag, List<Map<String, dynamic>> data})?> _readCache(File? file) async {
    if (file == null) return null;
    try {
      if (!await file.exists()) return null;
      final json = jsonDecode(await file.readAsString());
      if (json is! Map || json['etag'] is! String || json['data'] is! List) return null;
      final data = _rows(json['data'] as List);
      return data.isEmpty ? null : (etag: json['etag'] as String, data: data);
    } catch (_) {
      return null; // ไฟล์เสียถือว่าไม่มี
    }
  }

  static List<Map<String, dynamic>> _rows(List list) =>
      list.whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList();
}
