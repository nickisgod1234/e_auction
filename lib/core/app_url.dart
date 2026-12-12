/// ที่อยู่จากเซิร์ฟเวอร์ (รูปสินค้า รูปโปรไฟล์ รูปช่าง) บางแถวเก็บเป็น http:// ไว้
/// แอปปิด http แล้ว (S3) จึงเปลี่ยนโดเมนของบริษัทเป็น https ซึ่งมีใบรับรองถูกต้อง
/// ที่อยู่อื่น (เช่น cm-api บนเครื่อง dev) คงไว้ตามเดิม
class AppUrl {
  AppUrl._();

  static const _secureHosts = ['cm-mecustomers.com', 'cm-mejobs.com'];

  static String secure(String url) {
    if (!url.startsWith('http://')) return url;
    final host = Uri.tryParse(url)?.host ?? '';
    final ours = _secureHosts.any((h) => host == h || host.endsWith('.$h'));
    return ours ? 'https://${url.substring(7)}' : url;
  }
}
