import 'package:flutter/material.dart';
import 'package:e_auction/theme/theme_controller.dart';
import 'package:e_auction/theme/bid_palette.dart';
import 'package:e_auction/models/auction.dart';
import 'package:e_auction/core/app_error.dart';
import 'package:e_auction/core/app_log.dart';
import 'package:e_auction/views/first_page/auction_page/auction_detail_view_page.dart';
import 'package:e_auction/views/first_page/auction_page/quantity_reduction_auction_detail_page.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:e_auction/utils/format.dart';
import 'package:e_auction/utils/time_calculator.dart';
import 'dart:async';
import 'package:e_auction/views/first_page/widgets/image_cache_size.dart';

class CurrentAuctionCard extends StatefulWidget {
  final Auction auction;

  const CurrentAuctionCard({
    super.key,
    required this.auction,
  });

  @override
  State<CurrentAuctionCard> createState() => _CurrentAuctionCardState();
}

/// สถานะ model → ข้อความเดิมที่ TimeCalculator ใช้
String _legacyStatus(AuctionStatus s) => switch (s) {
      AuctionStatus.live => 'current',
      AuctionStatus.upcoming => 'upcoming',
      AuctionStatus.ended => 'completed',
      AuctionStatus.unknown => 'unknown',
    };

class _CurrentAuctionCardState extends State<CurrentAuctionCard> {
  Timer? _timer;
  String _timeRemaining = '';

  Auction get _a => widget.auction;

  @override
  void initState() {
    super.initState();
    _updateTimeRemaining();
    _startTimer();
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  void _startTimer() {
    _timer = Timer.periodic(const Duration(seconds: 1), (timer) {
      _updateTimeRemaining();
    });
  }

  void _updateTimeRemaining() {
    final timeRemaining = TimeCalculator.calculateTimeRemaining(
      startDate: _a.startAt,
      endDate: _a.endAt,
      status: _legacyStatus(_a.status),
    );
    if (mounted) {
      setState(() {
        _timeRemaining = timeRemaining;
      });
    }
  }

  /// สีป้ายสถานะจากธีม (ตัวอักษรสีสถานะบนพื้นการ์ด อ่านออกทุกธีมทั้งบนรูปสว่างและมืด)
  Color _getStatusColor(BuildContext context, AuctionStatus status) {
    final bp = context.bp;
    // AS03 ใช้สีเดียวกับกำลังประมูลเสมอ
    if (_a.type == AuctionType.quantity) return bp.ok;
    switch (status) {
      case AuctionStatus.live:
        return bp.ok;
      case AuctionStatus.upcoming:
        return bp.warn;
      case AuctionStatus.ended:
        return bp.bad;
      case AuctionStatus.unknown:
        return bp.muted;
    }
  }

  String _getStatusText(AuctionStatus status) {
    switch (status) {
      case AuctionStatus.live:
        return 'กำลังประมูล';
      case AuctionStatus.upcoming:
        return 'ยังไม่เริ่ม';
      case AuctionStatus.ended:
        return 'สิ้นสุดแล้ว';
      case AuctionStatus.unknown:
        return 'ไม่ทราบสถานะ';
    }
  }

  /// ยังไม่เริ่มแสดงราคาเริ่ม · เริ่มแล้วแสดงราคาปัจจุบัน (ยังไม่มีคนเสนอ = ราคาเริ่ม)
  int _displayPrice(AuctionStatus status) {
    if (status == AuctionStatus.upcoming) return _a.startingPrice;
    return _a.currentPrice > 0 ? _a.currentPrice : _a.startingPrice;
  }

  void _open() {
    // หน้ารายละเอียดยังรับ Map (ย้ายในชิ้นถัดไป)
    final data = _a.toMap();
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) => _a.type == AuctionType.quantity
            ? QuantityReductionAuctionDetailPage(auctionData: data)
            : AuctionDetailViewPage(auctionData: data),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final status = _a.status;
    final timeRemaining = _timeRemaining.isNotEmpty ? _timeRemaining : 'กำลังโหลด...';
    final priceLabel = status == AuctionStatus.upcoming ? 'ราคาเริ่มต้น' : 'ราคาปัจจุบัน';

    return GestureDetector(
      onTap: () {
        try {
          _open();
        } catch (e) {
          AppLog.w('CurrentAuctionCard: เปิดหน้ารายละเอียดไม่ได้ $e');
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text('เกิดข้อผิดพลาดในการเปิดหน้า: ${AppError.from(e).message}'),
              backgroundColor: context.bp.bad,
            ),
          );
        }
      },
      child: Container(
        decoration: BoxDecoration(
          color: context.bp.surface,
          borderRadius: BorderRadius.circular(context.bp.radiusSmall),
          border: Border.all(color: context.bp.line),
        ),
        clipBehavior: Clip.antiAlias,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: Stack(
                fit: StackFit.expand,
                children: [
                  _buildAuctionImage(_a.image),
                  Positioned(
                    top: 8,
                    left: 8,
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                      decoration: BoxDecoration(
                        color: context.bp.surface,
                        borderRadius: BorderRadius.circular(99),
                        boxShadow: const [BoxShadow(color: Color(0x33000000), blurRadius: 4, offset: Offset(0, 1))],
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Container(
                            width: 6,
                            height: 6,
                            decoration: BoxDecoration(color: _getStatusColor(context, status), shape: BoxShape.circle),
                          ),
                          const SizedBox(width: 4),
                          Text(
                            _getStatusText(status),
                            style: TextStyle(
                              color: _getStatusColor(context, status),
                              fontSize: 11,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  // เวลาที่เหลือบนป้ายพื้นมืดโปร่ง อ่านได้ทั้งบนรูปสว่างและรูปมืด (เป็นป้ายบนรูป จึงตั้งพื้นดำโปร่งตายตัว)
                  Positioned(
                    left: 8,
                    bottom: 8,
                    right: 8,
                    child: Align(
                      alignment: Alignment.centerLeft,
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                        decoration: BoxDecoration(
                          color: const Color(0x99000000),
                          borderRadius: BorderRadius.circular(99),
                        ),
                        child: Text(
                          timeRemaining,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 12,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(8, 8, 8, 10),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    _a.title,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 13,
                      height: 1.25,
                      color: context.bp.text,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    '$priceLabel ${Format.formatCurrency(_displayPrice(status))}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w600,
                      color: context.bp.price,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    'เสนอราคา ${_a.totalBids} ครั้ง',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 11, color: context.bp.muted),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}


// เพิ่มฟังก์ชัน helper สำหรับแสดงรูป (ใช้ cache เพื่อโหลดเร็ว)
Widget _buildAuctionImage(String? imagePath) {
  // ไม่มีรูป: วาดกรอบตามธีมแทนรูป noimage.jpg (ในรูปเป็นภาษาอังกฤษ "No Image available" พื้นขาว · รายงานไล่ใช้แอปข้อ 12, 13)
  if (imagePath == null || imagePath.isEmpty || imagePath == 'assets/images/noimage.jpg') {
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
  return Image.asset(
    imagePath,
    fit: BoxFit.cover,
    errorBuilder: (context, error, stackTrace) => _imagePlaceholder(),
  );
}

Widget _imagePlaceholder() {
  return Container(
    color: activePalette.surfaceAlt,
    child: Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.image_outlined, color: activePalette.faint, size: 32),
          const SizedBox(height: 4),
          Text('ไม่มีรูปสินค้า', style: TextStyle(color: activePalette.muted, fontSize: 11)),
        ],
      ),
    ),
  );
} 