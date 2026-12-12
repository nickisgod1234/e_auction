import 'package:e_auction/core/legal_links.dart';
import 'package:flutter_test/flutter_test.dart';

/// ที่อยู่หน้ากฎหมาย: ค่าจากเซิร์ฟเวอร์ (/core/consents ช่อง url) ก่อน ไม่มีใช้ค่าเริ่มต้น
void main() {
  tearDown(LegalLinks.reset);

  test('ไม่มีค่าจากเซิร์ฟเวอร์ ใช้ค่าเริ่มต้น', () {
    expect(LegalLinks.urlFor(LegalLinks.terms), 'https://www.cm-mecustomers.com/cm-api/legal/terms');
    expect(LegalLinks.urlFor(LegalLinks.privacy), 'https://www.cm-mecustomers.com/cm-api/legal/privacy');
    expect(LegalLinks.urlFor(LegalLinks.deleteAccount), 'https://www.cm-mecustomers.com/cm-api/legal/delete-account');
  });

  test('เซิร์ฟเวอร์ส่ง url มา ใช้ค่านั้น', () {
    LegalLinks.remember(LegalLinks.privacy, 'https://example.test/privacy-v2');
    expect(LegalLinks.urlFor(LegalLinks.privacy), 'https://example.test/privacy-v2');
    expect(LegalLinks.urlFor(LegalLinks.terms), LegalLinks.termsDefault);
  });

  test('ค่าว่าง null หรือไม่ใช่ https ไม่รับ', () {
    for (final bad in [null, '', 'http://example.test/x', 'javascript:alert(1)', 'ไม่ใช่ลิงก์']) {
      LegalLinks.remember(LegalLinks.terms, bad);
    }
    expect(LegalLinks.urlFor(LegalLinks.terms), LegalLinks.termsDefault);
  });
}
