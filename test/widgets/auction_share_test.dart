// ข้อความแชร์ประมูล (ใช้ร่วมกันทั้ง AS01/AS02 และ AS03)
import 'package:e_auction/views/first_page/widgets/auction_share.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('ต่อทางเข้าแอปท้ายรายละเอียดเสมอ', () {
    final text = AuctionShare.text(['ประมูล: นาฬิกา', 'ราคาปัจจุบัน ฿1,000']);
    expect(text.split('\n'), ['ประมูล: นาฬิกา', 'ราคาปัจจุบัน ฿1,000', AuctionShare.appHint]);
  });
}
