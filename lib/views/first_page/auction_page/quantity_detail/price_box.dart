// กล่องราคา จำนวนที่เหลือ เวลา และประวัติผู้จองของหน้า AS03 · แยกจากหน้าหลักใน L2
part of '../quantity_reduction_auction_detail_page.dart';

extension _PriceBox on _QuantityReductionAuctionDetailPageState {
  Widget _buildBasicInfo(dynamic currentPrice, dynamic startingPrice, dynamic maxQuantity, dynamic remainingQuantity, int currentQuantitySold) {
    // Convert to proper types
    final currentPriceDouble = (currentPrice is int) ? currentPrice.toDouble() : (currentPrice is double) ? currentPrice : 0.0;
    
    // ใช้ข้อมูลจาก ProductService
    int quantityInt, remainingQuantityInt;
    
    if (_latestAuctionData != null) {
      // ใช้ maxQuantity ที่ส่งมาจาก build method
      quantityInt = _safeToInt(maxQuantity) ?? 0;
      remainingQuantityInt = _safeToInt(remainingQuantity) ?? 0;
      
      AppLog.d('DEBUG: _buildBasicInfo - maxQuantity received: $maxQuantity');
      AppLog.d('DEBUG: _buildBasicInfo - quantityInt: $quantityInt');
      AppLog.d('DEBUG: _buildBasicInfo - remainingQuantityInt: $remainingQuantityInt');
    } else {
      quantityInt = _safeToInt(maxQuantity) ?? 0;
      remainingQuantityInt = _safeToInt(remainingQuantity) ?? 0;
    }
    
    return Container(
      margin: const EdgeInsets.all(16),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: context.bp.surface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: context.bp.line.withOpacity(0.3)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: Colors.purple.withOpacity(0.2),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Icon(Icons.attach_money, color: Colors.purple, size: 24),
              ),
              SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'ราคาปัจจุบัน',
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.bold,
                        color: Colors.purple[700],
                      ),
                    ),
                    SizedBox(height: 4),
                    Text(
                      Format.formatCurrency(currentPriceDouble),
                      style: TextStyle(
                        fontSize: 24,
                        fontWeight: FontWeight.bold,
                        color: Colors.purple[700],
                      ),
                    ),
                  ],
                ),
              ),
              Container(width: 1, height: 40, color: Colors.grey[300]),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // Text(
                    //   'ยอดรวมที่จอง',
                    //   style: TextStyle(
                    //     fontSize: 16,
                    //     fontWeight: FontWeight.bold,
                    //     color: Colors.purple[700],
                    //   ),
                    // ),
                    // SizedBox(height: 4),
                    // FutureBuilder<double>(
                    //   future: _getTotalBookedAmount(),
                    //   builder: (context, snapshot) {
                    //     final totalAmount = snapshot.data ?? 0.0;
                    //     return Text(
                    //       Format.formatCurrency(totalAmount),
                    //       style: TextStyle(
                    //         fontSize: 24,
                    //         fontWeight: FontWeight.bold,
                    //         color: Colors.purple[700],
                    //       ),
                    //     );
                    //   },
                    // ),
                  ],
                ),
              ),
            ],
          ),
          // แสดงสถานะสิ้นสุดการประมูล
          if (_isAuctionEnded()) ...[
            SizedBox(height: 16),
            Container(
              padding: EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: Colors.red.withOpacity(0.1),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: Colors.red.withOpacity(0.3)),
              ),
              child: Row(
                children: [
                  Icon(Icons.info_outline, color: Colors.red[700], size: 24),
                  SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'สิ้นสุดการประมูล',
                          style: TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.bold,
                            color: Colors.red[700],
                          ),
                        ),
                        SizedBox(height: 4),
                        Text(
                          _getAuctionEndReason(),
                          style: TextStyle(
                            fontSize: 14,
                            color: Colors.red[600],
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
          Row(
            children: [
              Container(
                padding: EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: Colors.purple.withOpacity(0.2),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Icon(Icons.inventory_2, color: Colors.purple, size: 24),
              ),
              SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'จำนวนสินค้า',
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.bold,
                        color: Colors.purple[700],
                      ),
                    ),
                    SizedBox(height: 4),
                    Text(
                      'เหลือ $remainingQuantityInt จาก $quantityInt รายการ',
                      style: TextStyle(
                        fontSize: 14,
                        color: context.bp.muted,
                      ),
                    ),
                    if (currentQuantitySold > 0)
                      Text(
                        'ขายแล้ว: $currentQuantitySold รายการ',
                        style: TextStyle(
                          fontSize: 12,
                          color: Colors.green[600],
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    // แสดงจำนวนที่ผู้ใช้จองไปแล้ว
                    FutureBuilder<int>(
                      future: _getBookedQuantity(),
                      builder: (context, snapshot) {
                        final myBookedQuantity = snapshot.data ?? 0;
                        if (myBookedQuantity > 0) {
                          return Container(
                            margin: EdgeInsets.only(top: 4),
                            padding: EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                            decoration: BoxDecoration(
                              color: Colors.purple.withOpacity(0.1),
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(color: Colors.purple.withOpacity(0.3)),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(Icons.person_pin, color: Colors.purple, size: 14),
                                SizedBox(width: 4),
                                Text(
                                  'คุณจองแล้ว: $myBookedQuantity รายการ',
                                  style: TextStyle(
                                    fontSize: 12,
                                    color: Colors.purple[700],
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ],
                            ),
                          );
                        }
                        return SizedBox.shrink();
                      },
                    ),
                    // แสดงข้อมูล bidder ล่าสุด
                    if (_latestAuctionData != null && _latestAuctionData!['bid_history'] != null && _latestAuctionData!['bid_history'].isNotEmpty)
                      Container(
                        margin: EdgeInsets.only(top: 8),
                        padding: EdgeInsets.all(8),
                        decoration: BoxDecoration(
                          color: context.bp.primary.withOpacity(0.1),
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(color: context.bp.primary.withOpacity(0.3)),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Icon(Icons.person, color: context.bp.primary, size: 16),
                                SizedBox(width: 4),
                                Text(
                                  'ผู้จองล่าสุด:',
                                  style: TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.bold,
                                    color: context.bp.primary,
                                  ),
                                ),
                              ],
                            ),
                            SizedBox(height: 4),
                            // เรียงลำดับ bid_history ให้ล่าสุดอยู่ด้านบน และแสดง 5 คนล่าสุด
                            Builder(
                              builder: (context) {
                                final bidHistory = (_latestAuctionData!['bid_history'] as List)
                                    .map((bid) => Map<String, dynamic>.from(bid))
                                    .toList();
                                
                                // เรียงตาม bid_time หรือ created_at (ล่าสุดก่อน)
                                bidHistory.sort((a, b) {
                                  final timeA = a['bid_time']?.toString() ?? a['created_at']?.toString() ?? '';
                                  final timeB = b['bid_time']?.toString() ?? b['created_at']?.toString() ?? '';
                                  try {
                                    final dateA = DateTime.parse(timeA);
                                    final dateB = DateTime.parse(timeB);
                                    return dateB.compareTo(dateA); // ล่าสุดก่อน
                                  } catch (e) {
                                    return 0;
                                  }
                                });
                                
                                // แสดง 5 คนล่าสุด
                                final latestBids = bidHistory.take(5).toList();
                                
                                return Column(
                                  children: latestBids.map((bid) {
                              final bidderName = bid['bidder_name']?.toString() ?? 'ไม่ระบุ';
                              final quantityRequested = _safeToInt(bid['quantity_requested']) ?? 0;
                              final bidTime = bid['bid_time']?.toString() ?? '';
                              
                              // จัดรูปแบบเบอร์โทรศัพท์ให้มี 0 นำหน้าและปิดด้วย XXXX
                              String formattedBidderName = bidderName;
                              if (bidderName.length == 9 && !bidderName.startsWith('0')) {
                                // ถ้าเป็นเบอร์ 9 หลักและไม่มี 0 นำหน้า ให้เพิ่ม 0 นำหน้า
                                formattedBidderName = '0$bidderName';
                              } else if (bidderName.length == 10 && bidderName.startsWith('0')) {
                                // ถ้าเป็นเบอร์ 10 หลักและมี 0 นำหน้าแล้ว ให้ใช้ตามเดิม
                                formattedBidderName = bidderName;
                              } else if (bidderName.length == 10 && !bidderName.startsWith('0')) {
                                // ถ้าเป็นเบอร์ 10 หลักและไม่มี 0 นำหน้า ให้เพิ่ม 0 นำหน้า
                                formattedBidderName = '0$bidderName';
                              }
                              
                              // ปิดเบอร์ด้วย XXXX 4 ตัวท้าย
                              if (formattedBidderName.length >= 6) {
                                final prefix = formattedBidderName.substring(0, formattedBidderName.length - 4);
                                formattedBidderName = '${prefix}XXXX';
                              }
                              
                              return Padding(
                                padding: EdgeInsets.only(bottom: 2),
                                child: Row(
                                  children: [
                                    Text(
                                      '• $formattedBidderName: $quantityRequested ชิ้น',
                                      style: TextStyle(
                                        fontSize: 11,
                                        color: context.bp.primary,
                                      ),
                                    ),
                                    if (bidTime.isNotEmpty) ...[
                                      Spacer(),
                                      Text(
                                        _formatBidTime(bidTime),
                                        style: TextStyle(
                                          fontSize: 10,
                                          color: context.bp.muted,
                                        ),
                                      ),
                                    ],
                                  ],
                                ),
                              );
                                  }).toList(),
                                );
                              },
                            ),
                          ],
                        ),
                      ),
                    SizedBox(height: 8),
                    LinearProgressIndicator(
                      value: quantityInt > 0 ? (quantityInt - remainingQuantityInt) / quantityInt : 0.0,
                      backgroundColor: Colors.grey[300],
                      valueColor: AlwaysStoppedAnimation<Color>(Colors.purple),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
