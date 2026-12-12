// ประมูลของฉัน: ป๊อปอัปแจ้งชำระเงินหลังชนะ (นับถอยหลัง ช่องทางติดต่อ) · แยกจากหน้าหลักใน L2
part of '../my_auctions_dialogs.dart';

class PaymentDialogContent extends StatefulWidget {
  final Map<String, dynamic> auction;

  const PaymentDialogContent({super.key, required this.auction});

  @override
  State<PaymentDialogContent> createState() => _PaymentDialogContentState();
}

class _PaymentDialogContentState extends State<PaymentDialogContent> {
  int timeLeft = 60;
  Timer? timer;
  bool isDialogOpen = true;

  @override
  void initState() {
    super.initState();
    _startTimer();
  }

  @override
  void dispose() {
    timer?.cancel();
    super.dispose();
  }

  void _startTimer() {
    timer = Timer.periodic(const Duration(seconds: 1), (periodicTimer) {
      if (mounted && isDialogOpen) {
        setState(() {
          if (timeLeft > 0) {
            timeLeft--;
          } else {
            periodicTimer.cancel();
            if (mounted && isDialogOpen) {
              Navigator.of(context).pop();
            }
          }
        });
      } else {
        periodicTimer.cancel();
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    return Dialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      child: Container(
        padding: EdgeInsets.all(24),
        decoration: BoxDecoration(
          color: context.bp.surface,
          borderRadius: BorderRadius.circular(20),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Header
            Row(
              children: [
                Container(
                  padding: EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: Colors.black,
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Icon(Icons.payment, color: Colors.white, size: 10),
                ),
                SizedBox(width: 12),
                Expanded(
                  child: Text(
                    'ติดต่อชำระเงิน',
                    style: TextStyle(
                      fontSize: 16,
                      color: context.bp.text,
                    ),
                  ),
                ),
              ],
            ),
            SizedBox(height: 24),

            // Countdown timer
            Container(
              padding: EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: Colors.orange.withOpacity(0.1),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: Colors.orange.withOpacity(0.3)),
              ),
              child: Row(
                children: [
                  Icon(Icons.timer, color: Colors.orange, size: 20),
                  SizedBox(width: 8),
                  Text(
                    'ปิดอัตโนมัติใน $timeLeft วินาที',
                    style: TextStyle(
                      fontWeight: FontWeight.w600,
                      color: Colors.orange,
                    ),
                  ),
                ],
              ),
            ),
            SizedBox(height: 20),

            // Success message
            Container(
              padding: EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: Colors.green.withOpacity(0.1),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: Colors.green.withOpacity(0.3)),
              ),
              child: Row(
                children: [
                  Icon(Icons.emoji_events, color: Colors.green, size: 20),
                  SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'ยินดีด้วย! คุณชนะการประมูล',
                      style: TextStyle(
                        fontWeight: FontWeight.w600,
                        color: Colors.green,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            SizedBox(height: 20),

            // Auction info
            Container(
              padding: EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: context.bp.bg,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Column(
                children: [
                  InfoRowWidget(
                    label: 'สินค้า',
                    value: widget.auction['title'],
                  ),
                  SizedBox(height: 8),
                  InfoRowWidget(
                    label: 'เลขที่ประมูล',
                    value: widget.auction['auctionId'],
                    isMonospace: true,
                  ),
                  SizedBox(height: 8),
                  InfoRowWidget(
                    label: 'ราคาที่ชนะ',
                    value: Format.formatCurrency(widget.auction['finalPrice']),
                    isHighlight: true,
                  ),
                ],
              ),
            ),
            SizedBox(height: 20),

            Text(
              'กรุณาติดต่อผู้ขายเพื่อชำระเงิน:',
              style: TextStyle(
                fontWeight: FontWeight.w600,
                fontSize: 16,
                color: context.bp.text,
              ),
            ),
            SizedBox(height: 12),

            // Contact info
            Container(
              padding: EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: context.bp.bg,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Column(
                children: [
                  ContactRowWidget(
                      icon: Icons.phone, contact: 'โทร: 02-123-4567'),
                  SizedBox(height: 8),
                  ContactRowWidget(
                      icon: Icons.chat, contact: 'Line: @e_auction_support'),
                  SizedBox(height: 8),
                  ContactRowWidget(
                      icon: Icons.email,
                      contact: 'Email: support@e-auction.com'),
                ],
              ),
            ),
            SizedBox(height: 16),

            Container(
              padding: EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: Colors.orange.withOpacity(0.1),
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: Colors.orange.withOpacity(0.3)),
              ),
              child: Row(
                children: [
                  Icon(Icons.lightbulb, color: Colors.orange, size: 16),
                  SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'อย่าลืมแจ้งเลขที่ประมูลเมื่อติดต่อผู้ขาย',
                      style: TextStyle(
                        fontSize: 12,
                        color: Colors.orange,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            SizedBox(height: 24),

            // Action button
            SizedBox(
              width: double.infinity,
              child: ElevatedButton(
                onPressed: () {
                  isDialogOpen = false;
                  timer?.cancel();
                  Navigator.of(context).pop();
                },
                style: ElevatedButton.styleFrom(
                  backgroundColor: Colors.black,
                  foregroundColor: Colors.white,
                  padding: EdgeInsets.symmetric(vertical: 16),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                  elevation: 0,
                ),
                child: Text(
                  'ปิด',
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
