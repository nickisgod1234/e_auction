// ขั้นตอนเสนอราคาของหน้ารายละเอียดประมูล: ข้อความแจ้ง ป๊อปอัปผลลัพธ์ เปิดช่องกรอกราคา ยืนยัน/ยกเลิก ข้อตกลง · แยกจากหน้าหลักใน L2
part of '../auction_detail_view_page.dart';

extension _BidFlow on _AuctionDetailViewPageState {
  // แสดง Custom Toast Message
  void _showCustomToast(BuildContext context, String message,
      {bool isSuccess = true}) {
    if (!mounted) return;
    try {
      final overlay = Overlay.of(context, rootOverlay: true);
      final overlayEntry = OverlayEntry(
      builder: (context) => Positioned(
        top: MediaQuery.of(context).padding.top + 20,
        left: 20,
        right: 20,
        child: Material(
          color: Colors.transparent,
          child: Container(
            padding: EdgeInsets.symmetric(horizontal: 20, vertical: 16),
            decoration: BoxDecoration(
              color: isSuccess ? Colors.green : Colors.red,
              borderRadius: BorderRadius.circular(12),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withOpacity(0.2),
                  blurRadius: 10,
                  offset: Offset(0, 4),
                ),
              ],
            ),
            child: Row(
              children: [
                Container(
                  padding: EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: context.bp.surface.withOpacity(0.2),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Icon(
                    isSuccess ? Icons.check_circle : Icons.error,
                    color: Colors.white,
                    size: 20,
                  ),
                ),
                SizedBox(width: 12),
                Expanded(
                  child: Text(
                    message,
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );

      overlay.insert(overlayEntry);
      Future.delayed(Duration(seconds: 3), () {
        if (mounted) {
          overlayEntry.remove();
        }
      });
    } catch (e) {
      // ป้องกันแอป crash เงียบๆ
    }
  }

    // แสดง Custom Success Dialog
  /// คืน Future ที่เสร็จเมื่อผู้ใช้กดตกลง (ให้ถามเปิดแจ้งเตือนหลังปิดป๊อปอัปนี้ ไม่ซ้อนกัน)
  Future<void> _showSuccessDialog(BuildContext context, String message) async {

    try {
      await showDialog(
        context: context,
        barrierDismissible: false,
        useRootNavigator: true,
        builder: (context) => Dialog(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
          child: Container(
            padding: EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  padding: EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: Colors.green.withOpacity(0.1),
                    shape: BoxShape.circle,
                  ),
                  child: Icon(Icons.check_circle, color: Colors.green, size: 48),
                ),
                SizedBox(height: 16),
                Text(
                  'สำเร็จ!',
                  style: TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.bold,
                    color: Colors.green,
                  ),
                ),
                SizedBox(height: 8),
                Text(
                  message,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 16,
                    color: context.bp.muted,
                  ),
                ),
                SizedBox(height: 24),
                SizedBox(
                  width: double.infinity,
                  child: ElevatedButton(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: Colors.green,
                      foregroundColor: Colors.white,
                      shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12)),
                      padding: EdgeInsets.symmetric(vertical: 16),
                    ),
                    onPressed: () => Navigator.pop(context),
                    child: Text('ตกลง',
                        style:
                            TextStyle(fontSize: 16, fontWeight: FontWeight.w600)),
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    } catch (e) {
      AppLog.w('🔍 DEBUG: Error showing success dialog: $e');
    }
  }

  // เพิ่มเมธอดสำหรับแสดง dialog ลงประมูล
  /// เปิดช่องกรอกราคา (AS01 และ AS02 ใช้ทางเดียวกัน เดิมแยกเป็น 2 ชุดที่เหมือนกันและตั้งประเภทผิด)
  void _showBidDialog(BuildContext context) async {
    final quotationId = _auction.infoId;
    final isReverseAuction = _isReverseAuction();

    Map<String, dynamic>? latestData;
    try {
      latestData = await const BidService().latest(quotationId);
    } on AppError catch (error) {
      if (context.mounted) _showCustomToast(context, error.message, isSuccess: false);
      return;
    }
    if (!context.mounted) return;
    if (latestData == null) {
      _showCustomToast(context, 'ไม่สามารถโหลดข้อมูลล่าสุดได้', isSuccess: false);
      return;
    }
    // ข้อมูลล่าสุดอาจบอกว่าปิดไปแล้วระหว่างที่เปิดหน้าอยู่
    final block = BidService.timeBlock({...widget.auctionData, ...latestData});
    if (block != null) {
      _update(() => _latestAuctionData = latestData);
      _showCustomToast(context, BidService.message(block), isSuccess: false);
      return;
    }
    final latest = latestData;

    showDialog(
      context: context,
      builder: (BuildContext dialogContext) {
        return AuctionBidDialog(
          auctionData: widget.auctionData,
          latestData: latest,
          onBidConfirmed: (bidData) async {
            Navigator.pop(dialogContext);
            final prefs = await SharedPreferences.getInstance();
            _pendingBid = {
              'quotationId': quotationId,
              'minimumIncrease': bidData['minimumIncrease'].toString(),
              'bidAmount': bidData['bidAmount'].toString(),
              'bidderId': prefs.getString('id') ?? '',
              'bidderName': prefs.getString('phone_number') ?? '',
              'currentPrice': int.tryParse(latest['current_price']?.toString() ?? '0') ?? 0,
              'productTitle': _auction.title,
              'timestamp': ServerClock.now().toIso8601String(),
              'isReverseAuction': isReverseAuction,
            };
            if (!mounted) return;
            _showPendingBidConfirmationDialog(this.context);
          },
          onCancel: () => Navigator.pop(dialogContext),
        );
      },
    );
  }

  // เพิ่มเมธอดสำหรับแสดง dialog ยืนยันการประมูลที่ pending
  void _showPendingBidConfirmationDialog(BuildContext context) {
    AppLog.d('🔍 DEBUG: _showPendingBidConfirmationDialog called');
    if (_pendingBid == null) return;

    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (BuildContext context) {
        return AuctionPendingBidDialog(
          pendingBid: _pendingBid!,
          onCancel: () {
            Navigator.pop(context);
            _cancelPendingBid();
          },
          onConfirm: () {
            Navigator.pop(context);
            _confirmPendingBid(context);
          },
        );
      },
    );
  }

  // เพิ่มเมธอดสำหรับยืนยันการประมูลที่ pending
  void _confirmPendingBid(BuildContext context) async {
    final pending = _pendingBid;
    if (pending == null) return;
    final isReverseAuction = pending['isReverseAuction'] == true;

    BidResult result;
    try {
      result = await const BidService().place(
        quotationId: pending['quotationId'],
        minimumIncrease: pending['minimumIncrease'],
        bidAmount: pending['bidAmount'],
        bidderId: pending['bidderId'],
        bidderName: pending['bidderName'],
      );
    } on AppError catch (error) {
      if (!mounted) return;
      _showCustomToast(this.context, 'ประมูลไม่สำเร็จ: ${error.message}', isSuccess: false);
      return;
    }
    if (!mounted) return;

    if (!result.success) {
      final reason = (result.message ?? '').trim();
      _showCustomToast(this.context, reason.isEmpty ? 'ประมูลไม่สำเร็จ กรุณาลองใหม่' : 'ประมูลไม่สำเร็จ: $reason',
          isSuccess: false);
      return;
    }

    // สำเร็จ: แสดงบนจอ (เดิมพิมพ์ลง log อย่างเดียว ผู้ใช้ไม่เห็น) · AS01 = ลงประมูล · AS02 = เสนอราคา
    final title = isReverseAuction ? 'เสนอราคาสำเร็จ' : 'ลงประมูลสำเร็จ';
    final amount = Format.formatCurrency(int.tryParse(pending['bidAmount'].toString()) ?? 0);
    final coupon = BidService.lastCoupon;
    BidService.lastCoupon = null;
    // ทาง cm-api: เซิร์ฟเวอร์ออกคูปองรางวัลให้เมื่อเสนอราคาครั้งแรกในประมูลนี้
    final couponText = coupon == null ? '' : '\nได้รับคูปอง ${coupon['name'] ?? coupon['code'] ?? ''}';
    final successClosed = _showSuccessDialog(this.context, '$title $amount$couponText');

    try {
      await sendBidSuccessNotification(
        FlutterLocalNotificationsPlugin(),
        _auction.title.isEmpty ? 'สินค้า' : _auction.title,
        amount,
        pending['bidderName'] ?? '',
      );
    } catch (error) {
      AppLog.w('แจ้งเตือนในเครื่องหลังประมูลไม่สำเร็จ: $error');
    }

    // ดึงราคาล่าสุดทันที
    try {
      final latestData = await const BidService().latest(pending['quotationId'].toString());
      if (mounted) {
        _update(() {
          if (latestData != null) _latestAuctionData = latestData;
          _pendingBid = null;
        });
        if (latestData != null) realtimePriceKey.currentState?.updateAuctionData(latestData);
      }
    } on AppError {
      // ดึงราคาล่าสุดไม่สำเร็จ ไม่ต้องแจ้งผู้ใช้
    }

    // ถามเปิดแจ้งเตือนหลังผู้ใช้ปิดป๊อปอัปสำเร็จแล้ว (เดิมแผ่นถามขึ้นทับป๊อปอัป กดตกลงไม่ได้จนกว่าจะปิดแผ่น · พบจาก test J1 2 ธ.ค. 2026)
    await successClosed;
    if (mounted) maybeAskNotification(this.context, AskMoment.firstBid);
  }

  void _cancelPendingBid() {
    _update(() {
      _pendingBid = null;
    });
    _showCustomToast(context, 'ยกเลิกการประมูลสำเร็จ', isSuccess: true);
  }

  void _showDisclaimerDialog(BuildContext context, VoidCallback onAccept) {
    bool dontShowAgain = false;
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (context) {
        return StatefulBuilder(
          builder: (context, setState) {
            return AlertDialog(
              shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(16)),
              title: Row(
                children: [
                  Icon(Icons.info_outline, color: Colors.orange, size: 28),
                  SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'ข้อสงวนสิทธิ์ของบริษัทฯ',
                      style: TextStyle(
                          fontWeight: FontWeight.bold,
                          fontSize: 18,
                          color: Colors.orange[900]),
                    ),
                  ),
                ],
              ),
              content: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                      'บริษัทฯ ขอสงวนสิทธิ์ในการยกเลิกหรือเลื่อนการประมูลโดยไม่ต้องแจ้งเหตุผล'),
                  SizedBox(height: 8),
                  Text(
                      'คำตัดสินของคณะกรรมการหรือผู้แทนบริษัทฯ ถือเป็นที่สิ้นสุด'),
                  SizedBox(height: 8),
                  Text(
                      'บริษัทฯ ไม่รับผิดชอบต่อความเสียหายหรือข้อพิพาทที่อาจเกิดขึ้นหลังจากการส่งมอบสินค้า'),
                  SizedBox(height: 16),
                  Row(
                    children: [
                      Checkbox(
                        value: dontShowAgain,
                        onChanged: (val) {
                          setState(() {
                            dontShowAgain = val ?? false;
                          });
                        },
                      ),
                      Expanded(child: Text('ไม่ต้องแสดงอีกจนกว่าจะปิดแอป')),
                    ],
                  ),
                ],
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.of(context).pop(),
                  child: Text('ยกเลิก'),
                ),
                ElevatedButton(
                  onPressed: () {
                    _AuctionDetailViewPageState._hideDisclaimer = dontShowAgain;
                    Navigator.of(context).pop();
                    onAccept();
                  },
                  child: Text('ยอมรับและดำเนินการต่อ'),
                ),
              ],
            );
          },
        );
      },
    );
  }

  /// กดลงประมูล: ตรวจก่อนว่า login แล้ว ถึงเวลาเริ่ม และยังไม่หมดเวลา (ข้อ T8)
  void _onBidPressed(BuildContext context) async {
    final block = await BidService.check({...widget.auctionData, ...?_latestAuctionData});
    if (!mounted) return;
    if (!context.mounted) return;
    // ทาง cm-api: ยังไม่มีชื่อ → กรอกชื่อก่อน บันทึกแล้วไปต่อ (เซิร์ฟเวอร์ต้องการโปรไฟล์ครบ)
    if (block == BidBlock.profileIncomplete) {
      if (!await showCompleteProfileDialog(context)) return;
      if (!context.mounted) return;
    } else if (block != null) {
      _showCustomToast(this.context, BidService.message(block), isSuccess: false);
      return;
    }
    if (_AuctionDetailViewPageState._hideDisclaimer) {
      _showBidDialog(context);
    } else {
      _showDisclaimerDialog(context, () => _showBidDialog(context));
    }
  }
}
