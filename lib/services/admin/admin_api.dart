import '../../core/cm_api.dart';

/// ตัวช่วยร่วมของ service แอดมิน (`/biddee/admin/*` ทาง cm-api)
///
/// - สิทธิ์แอดมินตรวจที่เซิร์ฟเวอร์จาก token (ไม่ใช่แอดมิน = 403 → [AppError] ข้อความไทย)
/// - logic ทั้งหมดอยู่บนเซิร์ฟเวอร์ ตัวเดียวกับเว็บหลังบ้าน (แอปแค่ส่งคำสั่งและแสดงผล)
class AdminApi {
  AdminApi._();

  /// ต่อ query จากค่าที่ไม่ว่าง เช่น `{'q': 'abc', 'status': null}` → `?q=abc`
  static String query(Map<String, Object?> params) {
    final parts = <String>[
      for (final e in params.entries)
        if (e.value != null && '${e.value}'.isNotEmpty) '${e.key}=${Uri.encodeQueryComponent('${e.value}')}',
    ];
    return parts.isEmpty ? '' : '?${parts.join('&')}';
  }

  /// GET รายการ (data เป็น List) แปลงเป็น Map ทีละแถว
  static Future<List<Map<String, dynamic>>> list(String path, [Map<String, Object?> params = const {}]) async {
    final data = await CmApi.call('GET', '$path${query(params)}');
    if (data is! List) return const [];
    return data.whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList();
  }

  /// เรียกแล้วได้ data เป็น Map (ไม่ใช่ Map คืนว่าง)
  static Future<Map<String, dynamic>> map(String method, String path, {Object? body}) async {
    final data = await CmApi.call(method, path, body: body);
    return data is Map ? Map<String, dynamic>.from(data) : <String, dynamic>{};
  }
}

/// อ่านค่าจาก JSON แบบไม่พัง
extension AdminJson on Map<String, dynamic> {
  String str(String key) => this[key]?.toString() ?? '';
  String? strOrNull(String key) {
    final v = this[key]?.toString();
    return (v == null || v.isEmpty) ? null : v;
  }

  // ค่าตัวเลขอาจมาเป็นข้อความ (เช่น decimal ของ Laravel "10.00") จึงไม่ใช้ `as num`
  int integer(String key) => intOrNull(key) ?? 0;
  int? intOrNull(String key) {
    final v = this[key];
    if (v is num) return v.toInt();
    return v == null ? null : int.tryParse('$v') ?? double.tryParse('$v')?.toInt();
  }

  double number(String key) => numberOrNull(key) ?? 0;
  double? numberOrNull(String key) {
    final v = this[key];
    if (v is num) return v.toDouble();
    return v == null ? null : double.tryParse('$v');
  }

  bool flag(String key) => this[key] == true;
  DateTime? time(String key) => DateTime.tryParse(this[key]?.toString() ?? '')?.toLocal();
  Map<String, dynamic> child(String key) =>
      this[key] is Map ? Map<String, dynamic>.from(this[key] as Map) : <String, dynamic>{};
}
