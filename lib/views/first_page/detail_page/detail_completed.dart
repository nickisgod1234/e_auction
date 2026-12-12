import 'package:e_auction/models/winner.dart';
import 'package:e_auction/theme/theme_controller.dart';
import 'package:e_auction/theme/bid_palette.dart';
import 'package:flutter/material.dart';
import 'package:e_auction/core/app_log.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:e_auction/utils/format.dart';
import 'package:e_auction/views/first_page/widgets/image_cache_size.dart';

class DetailCompleted extends StatelessWidget {
  final Map<String, dynamic> auctionData;

  const DetailCompleted({
    super.key,
    required this.auctionData,
  });

  // Helper method to get starting price as int
  int _getStartingPriceAsInt() {
    final startingPriceRaw = auctionData['startingPrice'];
    if (startingPriceRaw is double) {
      return startingPriceRaw.round();
    } else if (startingPriceRaw is int) {
      return startingPriceRaw;
    }
    return 0; // default value
  }

  // Helper method to build auction image (ใช้ cache เพื่อโหลดเร็ว)
  Widget _buildAuctionImage(String? imagePath) {
    if (imagePath == null || imagePath.isEmpty) {
      return _imagePlaceholder();
    }
    if (imagePath.startsWith('http://') || imagePath.startsWith('https://')) {
      return CachedNetworkImage(

        imageUrl: imagePath,
        memCacheWidth: imageCacheWidth(),
        fit: BoxFit.cover,
        placeholder: (context, url) => _imagePlaceholder(),
        errorWidget: (context, url, error) => _imagePlaceholder(),
        fadeInDuration: const Duration(milliseconds: 200),
      );
    }
    return Image.asset(imagePath, fit: BoxFit.cover,
        errorBuilder: (_, __, ___) => _imagePlaceholder());
  }

  Widget _imagePlaceholder() {
    return Container(
      color: activePalette.surfaceAlt,
      child: Center(
        child: Icon(Icons.image_not_supported, color: activePalette.muted, size: 48),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    AppLog.d('auctionData: $auctionData'); // เพิ่มบรรทัดนี้
    // Fallback helpers
    // ผู้ชนะ / ราคา / วันจบ อ่านผ่าน model (T5 · เดิมไล่หาหลายคีย์ในหน้านี้)
    final winner = Winner.fromApp(auctionData);
    String getFinalPrice() {
      final price = winner.finalPrice;
      return price == null ? '-' : Format.formatCurrency(price);
    }
    String getWinnerName() => winner.winnerName.isEmpty ? '-' : winner.winnerName;
    String getWinnerPhone() => winner.maskedPhone.isEmpty ? '-' : winner.maskedPhone;
    String getCompletedDate() => winner.completedText.isEmpty ? '-' : winner.completedText;

        return Scaffold(
      resizeToAvoidBottomInset: false,
      appBar: AppBar(
        title: Text('รายละเอียดการประมูล'),
        elevation: 0,
      ),
      body: SingleChildScrollView(
        keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
        padding: EdgeInsets.only(
          bottom: MediaQuery.of(context).viewInsets.bottom + 10,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Product Image
            SizedBox(
              width: double.infinity,
              height: 250,
              child: _buildAuctionImage(auctionData['image']),
            ),

            // Product Details
            Padding(
              padding: EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // Title
                  Text(
                    auctionData['title'] ?? 'สินค้า',
                    style: TextStyle(
                      fontSize: 24,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  SizedBox(height: 16),

                  // Auction Result Card
                  Container(
                    padding: EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: context.bp.bg,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'ผลการประมูล',
                          style: TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        SizedBox(height: 12),
                        if (winner.isAs03) ..._as03Rows(winner, getFinalPrice()) else ...[
                          _buildDetailRow('ราคาสุดท้าย', getFinalPrice()),
                          _buildDetailRow('ราคาเริ่มต้น',
                              Format.formatCurrency(_getStartingPriceAsInt())),
                          _buildDetailRow('จำนวนการประมูล',
                              '${auctionData['bidCount'] ?? 0} รายการ'),
                          _buildDetailRow('ผู้ชนะการประมูล', getWinnerName()),
                          _buildDetailRow('เบอร์โทรศัพท์', getWinnerPhone()),
                        ],
                        _buildDetailRow('วันที่เสร็จสิ้น', getCompletedDate()),
                      ],
                    ),
                  ),
                  SizedBox(height: 16),

                  // Product Description
                  Text(
                    'รายละเอียดสินค้า',
                    style: TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  SizedBox(height: 8),
                  Text(
                    auctionData['description'] ?? 'ไม่มีรายละเอียดสินค้า',
                    style: TextStyle(
                      fontSize: 16,
                      color: context.bp.muted,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// AS03 (ประมูลแบบลดจำนวน): ผู้จองทุกคนได้ตามที่จอง ไม่มีผู้ชนะคนเดียว
  /// แสดงจำนวน/ยอดรวมของฉัน ราคาต่อชิ้น และยอดจองทั้งรอบ (ช่องไหนไม่มีข้อมูลไม่แสดง เช่น ทางเดิม ERP)
  List<Widget> _as03Rows(Winner w, String finalPrice) {
    final unit = w.unitPrice ?? auctionData['unit_price'];
    return [
      _buildDetailRow('จำนวนที่คุณจองได้', w.myQuantity == null ? '-' : '${w.myQuantity} ชิ้น'),
      _buildDetailRow('ยอดรวมของคุณ', w.myTotalAmount != null ? Format.formatCurrency(w.myTotalAmount) : finalPrice),
      if (unit != null) _buildDetailRow('ราคาต่อชิ้น', Format.formatCurrency(unit)),
      if (w.totalReservedQuantity != null)
        _buildDetailRow(
            'จองทั้งรอบ',
            w.reserverCount == null
                ? '${w.totalReservedQuantity} ชิ้น'
                : '${w.totalReservedQuantity} ชิ้น จาก ${w.reserverCount} คน'),
    ];
  }

  Widget _buildDetailRow(String label, String value) {
    return Padding(
      padding: EdgeInsets.symmetric(vertical: 4),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(
            label,
            style: TextStyle(
              fontSize: 16,
              color: activePalette.muted,
            ),
          ),
          Text(
            value,
            style: TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.bold,
            ),
          ),
        ],
      ),
    );
  }
}
