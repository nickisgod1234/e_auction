import 'package:e_auction/core/app_url.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('S3: โดเมนบริษัทที่เป็น http เปลี่ยนเป็น https', () {
    expect(AppUrl.secure('http://cm-mecustomers.com/erp-cloudmate/a.jpg'),
        'https://cm-mecustomers.com/erp-cloudmate/a.jpg');
    expect(AppUrl.secure('http://www.cm-mejobs.com/HR-API-morket/p.png'),
        'https://www.cm-mejobs.com/HR-API-morket/p.png');
  });

  test('S3: https และที่อยู่อื่นคงเดิม', () {
    expect(AppUrl.secure('https://cm-mecustomers.com/a.jpg'), 'https://cm-mecustomers.com/a.jpg');
    expect(AppUrl.secure('http://localhost:8088/storage/a.jpg'), 'http://localhost:8088/storage/a.jpg');
    expect(AppUrl.secure('http://evil-cm-mecustomers.com/a.jpg'), 'http://evil-cm-mecustomers.com/a.jpg');
    expect(AppUrl.secure('assets/images/noimage.jpg'), 'assets/images/noimage.jpg');
  });
}
