// config_prod.dart
// ค่าที่อยู่เซิร์ฟเวอร์ของแอปจริง · ห้ามใส่ IP ภายใน (192.168.x.x / 172.x) หรือ http ที่นี่ (S6, S2)
// ค่าทดสอบของ cm-api ให้ส่งตอน build ด้วย --dart-define=CM_API_BASE=... (ดู lib/core/cm_api.dart)
class Config {
  static const String apiUrlAuction = 'https://www.cm-mecustomers.com';
  static const String erpCloudmate = 'erp-cloudmate';
  static const String erpPrd = 'cm-erp-prd';
  static String get erpBaseUrl => '$apiUrlAuction/$erpCloudmate';
  static String get erpPrdBaseUrl => '$apiUrlAuction/$erpPrd';
  // สร้าง/อนุมัติสินค้า → cm-erp-prd (API dual-write ไป erp-cloudmate)
  static String get erpWriteBaseUrl => erpPrdBaseUrl;

  /// เซิร์ฟเวอร์เดียวกับแชท MORKET โฟลเดอร์ cm-erp-prd คนละไฟล์
  static const String technicianErpHost =
      'https://www.cm-mecustomers.com/cm-erp-prd';
  static String get technicianApiUrl =>
      '$technicianErpHost/modules/sales/controllers/flutter_technician_controller.php';
  static const String apiUrl = 'https://www.cm-mejobs.com';
  static const String apiUrlotpsever = 'https://www.cm-mejobs.com/HR-API-morket/';
}
