// ขั้นตอนจอง AS03: ป๊อปอัปเลือกจำนวน นับถอยหลังก่อนจอง ยกเลิก ส่งการจอง · แยกจากหน้าหลักใน L2
part of '../quantity_reduction_auction_detail_page.dart';

extension _BookingFlow on _QuantityReductionAuctionDetailPageState {
  /// [showError] = ผู้ใช้กดอัปเดตเอง ให้บอกเมื่อโหลดไม่สำเร็จ (ตอนดึงเองทุก 15 วิ เงียบไว้ ไม่ให้ข้อความเด้งซ้ำ)
  /// คืน true เมื่อได้ข้อมูลล่าสุดมาแสดงแล้ว (false = ไม่ได้ข้อมูล / เน็ตหลุด ใช้ข้อมูลเดิมบนจอ)
  Future<bool> _loadLatestData({bool showError = false}) async {
    // ทาง cm-api: โหลดรายการเดียวพร้อมประวัติ (เดิมโหลดรายการทั้งก้อนเพื่อหาตัวเดียว ⚠1)
    if (CmApi.enabled) {
      try {
        final id = _auction.infoId;
        final data = await const BidService().latest(id);
        if (!mounted || data == null) return false;
        _update(() {
          _latestAuctionData = data;
          _parseImages();
        });
        return true;
      } on AppError catch (e) {
        // เน็ตหลุด: ใช้ข้อมูลเดิม
        if (showError && mounted) showAppError(context, e, onRetry: () => _loadLatestData(showError: true));
        return false;
      }
    }
    try {
      final quotationId = _auction.infoId;
      
      // ใช้ ProductService ในการโหลดข้อมูลใหม่
      final allQuotations = await _productService.getAllQuotations();
      if (allQuotations != null) {
        // หา quotation ที่ตรงกับ ID
        final targetQuotation = allQuotations.firstWhere(
          (quotation) => quotation['quotation_more_information_id'] == quotationId,
          orElse: () => {},
        );
        
        if (targetQuotation.isNotEmpty) {
          // เรียก API bid history แยก
          final bidHistoryData = await const BidService().bidHistory(quotationId);
          if (!mounted) return false;
          
          _update(() {
            _latestAuctionData = targetQuotation;
            // เพิ่ม bid_history จาก API แยก
            if (bidHistoryData != null) {
              _latestAuctionData!['bid_history'] = bidHistoryData;
            }
            // Parse images ใหม่เมื่อโหลดข้อมูลล่าสุด
            _parseImages();
          });
          AppLog.d('DEBUG: _loadLatestData - Loaded data from ProductService: $_latestAuctionData');
          return true;
        } else {
          AppLog.d('DEBUG: Quotation not found with ID: $quotationId');
        }
      } else {
        AppLog.w('DEBUG: Failed to load quotations from ProductService');
        if (showError && mounted) {
          showAppError(context, const AppError(AppErrorKind.unknown), onRetry: () => _loadLatestData(showError: true));
        }
      }
    } catch (e) {
      AppLog.w('DEBUG: Error loading latest data: $e');
      if (showError && mounted) showAppError(context, e, onRetry: () => _loadLatestData(showError: true));
    }
    return false;
  }

  /// ส่งการจองไป ERP ผ่าน BidService (ApiClient: มีเวลารอ ตรวจใบรับรอง)
  /// กันกดซ้ำระหว่างส่ง · เหตุผลที่ไม่สำเร็จแสดงเป็นข้อความไทยอ่านง่าย (เดิมแสดง Exception ดิบ)
  Future<void> _joinAuction(int quantity) async {
    if (_isJoining) return;
    _update(() => _isJoining = true);
    final quotationId = _auction.infoId;
    try {
      final prefs = await SharedPreferences.getInstance();
      final currentPrice = _latestAuctionData?['current_price'] ?? _auction.currentPrice;
      final auction = await const BidService().reserve(
        quotationId: quotationId,
        quantity: quantity,
        price: num.tryParse(currentPrice.toString()) ?? 500,
        bidderId: prefs.getString('id') ?? '',
        bidderName: prefs.getString('phone_number') ?? '',
      );
      if (!mounted) return;
      if (auction != null) _update(() => _latestAuctionData = auction);
      await _loadLatestData();

      final joinedAuctions = prefs.getStringList('joined_quantity_reduction_auctions') ?? [];
      if (!joinedAuctions.contains(quotationId)) {
        joinedAuctions.add(quotationId);
        await prefs.setStringList('joined_quantity_reduction_auctions', joinedAuctions);
      }
      if (!mounted) return;
      _update(() {
        _isJoining = false;
      });
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('จองสินค้าสำเร็จ! จำนวน: $quantity รายการ'),
          backgroundColor: Colors.green,
        ),
      );
      maybeAskNotification(context, AskMoment.firstBid);
    } catch (error) {
      if (!mounted) return;
      _update(() => _isJoining = false);
      final reason = switch (error) {
        ReservationRejected(:final message) when (message ?? '').trim().isNotEmpty => message!.trim(),
        AppError() => error.message,
        _ => 'กรุณาลองใหม่',
      };
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('จองไม่สำเร็จ: $reason'), backgroundColor: Colors.red),
      );
      _loadLatestData(); // ยอดที่เหลืออาจเปลี่ยนแล้ว
    }
  }

  // แสดง Dialog สำหรับการจอง
  void _showBookingDialog() async {
    // ตรวจ login และเวลาเซิร์ฟเวอร์ก่อน (เดิมไม่เช็ค ส่ง id ว่างได้)
    final block = await BidService.check({...widget.auctionData, ...?_latestAuctionData});
    if (!mounted) return;
    // ทาง cm-api: ยังไม่มีชื่อ → กรอกชื่อก่อน บันทึกแล้วไปต่อ
    if (block == BidBlock.profileIncomplete) {
      if (!await showCompleteProfileDialog(context, action: 'จอง')) return;
      if (!mounted) return;
    } else if (block != null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(BidService.message(block).replaceFirst('ลงประมูล', 'จอง')), backgroundColor: Colors.red),
      );
      return;
    }
    final TextEditingController quantityController = TextEditingController();
    
    // ใช้ _getMaxAvailableQuantity() เพื่อคำนวณจำนวนที่เหลือ
    final availableQuantity = _getMaxAvailableQuantity();
    
    if (availableQuantity <= 0) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('ไม่มีสินค้าให้จอง'),
          backgroundColor: Colors.red,
        ),
      );
      return;
    }
    
    // ดึงจำนวนที่จองไปแล้ว
    final bookedQuantity = await _getBookedQuantity();
    if (!mounted) return;
    final isAdditionalBooking = bookedQuantity > 0;
    
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (context) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: Row(
          children: [
            Container(
              padding: EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: Colors.purple.withOpacity(0.1),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Icon(
                isAdditionalBooking ? Icons.add_shopping_cart : Icons.book_online, 
                color: Colors.purple, 
                size: 24
              ),
            ),
            SizedBox(width: 12),
            Expanded(
              child: Text(
                isAdditionalBooking ? 'จองเพิ่ม' : 'เข้าร่วมการจอง',
                style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.bold,
                  color: Colors.purple[700],
                ),
              ),
            ),
          ],
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              isAdditionalBooking 
                  ? 'คุณต้องการจองเพิ่มสินค้า ${_auction.title} หรือไม่?'
                  : 'คุณต้องการจองสินค้า ${_auction.title} หรือไม่?',
              style: TextStyle(fontSize: 16),
            ),
            // แสดงจำนวนที่จองไปแล้ว (ถ้ามี)
            if (isAdditionalBooking) ...[
              SizedBox(height: 12),
              Container(
                padding: EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: Colors.green.withOpacity(0.1),
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: Colors.green.withOpacity(0.3)),
                ),
                child: Row(
                  children: [
                    Icon(Icons.check_circle, color: Colors.green[700], size: 20),
                    SizedBox(width: 8),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'คุณจองไปแล้ว:',
                            style: TextStyle(
                              fontSize: 12,
                              color: context.bp.muted,
                            ),
                          ),
                          Text(
                            '$bookedQuantity รายการ',
                            style: TextStyle(
                              fontSize: 18,
                              fontWeight: FontWeight.bold,
                              color: Colors.green[700],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ],
            SizedBox(height: 16),
            Text(
              'จำนวนที่ต้องการจอง:',
              style: TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w600,
                color: context.bp.muted,
              ),
            ),
            SizedBox(height: 8),
            TextField(
              controller: quantityController,
              keyboardType: TextInputType.number,
              decoration: InputDecoration(
                hintText: 'ระบุจำนวน (สูงสุด $availableQuantity)',
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(8),
                ),
                prefixIcon: Icon(Icons.shopping_cart),
              ),
            ),
            SizedBox(height: 12),
            // แสดงจำนวนที่เหลือ
            Container(
              padding: EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: context.bp.primary.withOpacity(0.1),
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: context.bp.primary.withOpacity(0.3)),
              ),
              child: Row(
                children: [
                  Icon(Icons.inventory_2, color: context.bp.primary, size: 20),
                  SizedBox(width: 8),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'จำนวนสินค้าที่เหลือ:',
                          style: TextStyle(
                            fontSize: 12,
                            color: context.bp.muted,
                          ),
                        ),
                        Text(
                          '$availableQuantity รายการ',
                          style: TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.bold,
                            color: context.bp.primary,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            SizedBox(height: 12),
            Container(
              padding: EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: Colors.purple.withOpacity(0.05),
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: Colors.purple.withOpacity(0.2)),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '📋 กติกาการจอง:',
                    style: TextStyle(
                      fontWeight: FontWeight.bold,
                      color: Colors.purple[700],
                    ),
                  ),
                  SizedBox(height: 8),
                  Text('• กรุณาระบุจำนวนที่ต้องการจอง (ไม่เกิน $availableQuantity รายการ)'),
                  Text('• เมื่อจองแล้ว จะมีเวลา 15 วินาทีในการยกเลิก'),
                  Text('• ราคาจะลดลงอัตโนมัติตามเวลาที่กำหนด'),
                  Text('• ผู้ที่จองก่อนจะได้สิทธิ์ซื้อก่อน'),
                  SizedBox(height: 8),
                  Text(
                    '💰 ราคาปัจจุบัน: ${Format.formatCurrency(_latestAuctionData?['current_price'] ?? _auction.currentPrice)}',
                    style: TextStyle(
                      fontWeight: FontWeight.bold,
                      color: Colors.purple[700],
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: Text('ยกเลิก', style: TextStyle(color: context.bp.muted)),
          ),
          ElevatedButton(
            onPressed: () {
              final quantity = int.tryParse(quantityController.text) ?? 0;
              if (quantity <= 0) {
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(
                    content: Text('กรุณาระบุจำนวนที่ต้องการจอง'),
                    backgroundColor: Colors.red,
                  ),
                );
                return;
              }
              if (quantity > availableQuantity) {
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(
                    content: Text('จำนวนที่จองเกินกว่าที่มี (สูงสุด $availableQuantity)'),
                    backgroundColor: Colors.red,
                  ),
                );
                return;
              }
              Navigator.pop(context);
              _startBookingCountdown(quantity);
            },
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.purple,
              foregroundColor: Colors.white,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
            ),
            child: Text('จองเลย'),
          ),
        ],
      ),
    );
  }

  // เริ่ม countdown สำหรับการจอง
  void _startBookingCountdown(int quantity) {
    _update(() {
      _isCountdownActive = true;
      _countdownSeconds = 15;
      _pendingBookingQuantity = quantity;
    });
    
    _countdownTimer = Timer.periodic(Duration(seconds: 1), (timer) {
      _update(() {
        _countdownSeconds--;
      });
      
      if (_countdownSeconds <= 0) {
        timer.cancel();
        _executeBooking();
      }
    });
    
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('เริ่มจอง! คุณมีเวลา 15 วินาทีในการยกเลิก (จำนวน: $quantity รายการ)'),
        backgroundColor: Colors.orange,
        duration: Duration(seconds: 3),
        action: SnackBarAction(
          label: 'ยกเลิก',
          textColor: Colors.white,
          onPressed: _cancelBooking,
        ),
      ),
    );
  }
  
  /// กดย้อนกลับระหว่างนับถอยหลัง: ถามว่าจะจองเลยหรือยกเลิก
  Future<void> _confirmLeaveDuringCountdown() async {
    final choice = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('ยังจองไม่เสร็จ'),
        content: Text('กำลังจอง ${_pendingBookingQuantity ?? ''} รายการ จะจองเลยหรือยกเลิกการจอง?'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(dialogContext, false), child: const Text('ยกเลิกการจอง')),
          ElevatedButton(onPressed: () => Navigator.pop(dialogContext, true), child: const Text('จองเลย')),
        ],
      ),
    );
    if (!mounted || choice == null || !_isCountdownActive) return;
    if (choice) {
      _countdownTimer?.cancel();
      _executeBooking(); // ส่งทันที แล้วอยู่ดูผลในหน้านี้
    } else {
      _cancelBooking();
      if (mounted) Navigator.of(context).pop();
    }
  }

  // ยกเลิกการจอง
  void _cancelBooking() {
    _countdownTimer?.cancel();
    _update(() {
      _isCountdownActive = false;
      _countdownSeconds = 15;
      _pendingBookingQuantity = null;
    });
    
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('ยกเลิกการจองแล้ว'),
        backgroundColor: Colors.grey,
      ),
    );
  }
  
  // ส่งข้อมูลการจองไปยัง API
  void _executeBooking() {
    if (_pendingBookingQuantity != null) {
      _joinAuction(_pendingBookingQuantity!);
      _update(() {
        _isCountdownActive = false;
        _pendingBookingQuantity = null;
      });
    }
  }
}
