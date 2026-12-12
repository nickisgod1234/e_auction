import 'package:flutter/material.dart';
import 'package:e_auction/theme/bid_palette.dart';
import 'package:e_auction/models/auction.dart';
import 'package:e_auction/core/app_error.dart';
import 'package:e_auction/core/app_log.dart';
import 'package:e_auction/core/server_clock.dart';
import 'package:e_auction/core/cm_api.dart';
import 'package:e_auction/core/refresh_policy.dart';
import 'package:e_auction/services/push_notification_service.dart';
import 'package:e_auction/services/bid_service.dart';
import 'package:e_auction/views/first_page/widgets/complete_profile_dialog.dart';
import 'package:e_auction/theme/app_theme.dart';
import 'package:e_auction/utils/format.dart';
import 'package:e_auction/utils/time_calculator.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'dart:convert';
import 'dart:async';
import 'package:e_auction/views/config/config_prod.dart';
import 'package:e_auction/views/first_page/widgets/auction_image_widget.dart';
import 'package:e_auction/views/first_page/widgets/auction_share.dart';
import 'package:e_auction/noti_ios/noti_ios.dart';
import 'package:e_auction/views/first_page/widget_home_cm/notification_prompt.dart';
import 'package:e_auction/services/notification_permission.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:e_auction/views/first_page/widgets/auction_bid_dialog.dart';
import 'package:e_auction/views/first_page/widgets/auction_pending_bid_dialog.dart';

part 'auction_detail/bid_flow.dart';
part 'auction_detail/product_sections.dart';
part 'auction_detail/realtime_price_widget.dart';


class AuctionDetailViewPage extends StatefulWidget {
  final Map<String, dynamic> auctionData;

  AuctionDetailViewPage({super.key, required this.auctionData});

  @override
  _AuctionDetailViewPageState createState() => _AuctionDetailViewPageState();
}

class _AuctionDetailViewPageState extends State<AuctionDetailViewPage> {
  final GlobalKey<_RealtimeAuctionPriceWidgetState> realtimePriceKey =
      GlobalKey<_RealtimeAuctionPriceWidgetState>();
  final GlobalKey<NavigatorState> navigatorKey = GlobalKey<NavigatorState>();
  Map<String, dynamic>? _latestAuctionData;

  /// ข้อมูลตอนเปิดหน้า (T5) · ข้อมูลล่าสุดจากเซิร์ฟเวอร์ยังอยู่ใน _latestAuctionData
  late final Auction _auction = Auction.fromApp(widget.auctionData);

  // Add a static variable to track the disclaimer popup state
  static bool _hideDisclaimer = false;
  
  // เพิ่มตัวแปรสำหรับระบบ hold bid
  Map<String, dynamic>? _pendingBid;
  
  // Image gallery state
  int _selectedImageIndex = 0;
  List<String> _imageUrls = [];

  /// เช็คทุก 5 วิ ว่าหมดเวลาหรือยัง เพื่อเปลี่ยนปุ่มเป็น ปิดประมูลแล้ว ทันทีที่ถึงเวลา
  Timer? _endWatch;
  bool _wasEnded = false;

  @override
  void initState() {
    super.initState();
    _parseImages();
    _wasEnded = _isEnded();
    _endWatch = Timer.periodic(const Duration(seconds: 5), (_) {
      final ended = _isEnded();
      if (ended != _wasEnded && mounted) setState(() => _wasEnded = ended);
      if (ended) _endWatch?.cancel();
    });
  }

  @override
  void dispose() {
    _endWatch?.cancel();
    super.dispose();
  }
  
  // อ่านรูปจาก Map ดิบ เพราะหน้าประมูลของฉันยังส่งข้อมูลรูปแบบ ERP มา (ย้ายพร้อมหน้านั้น)
  void _parseImages() {
    _imageUrls = [];
    
    // ใช้ images array ที่ parse แล้วจาก product_service
    if (widget.auctionData['images'] != null && widget.auctionData['images'] is List) {
      final imagesList = widget.auctionData['images'] as List;
      if (imagesList.isNotEmpty) {
        for (var img in imagesList) {
          if (img != null && img.toString().isNotEmpty) {
            _imageUrls.add(img.toString());
          }
        }
      }
    }
    
    // ถ้ายังไม่มีรูป ให้ใช้ image เดียว (backward compatibility)
    if (_imageUrls.isEmpty && widget.auctionData['image'] != null) {
      final singleImage = widget.auctionData['image'].toString();
      if (singleImage.isNotEmpty && singleImage != 'assets/images/noimage.jpg') {
        _imageUrls.add(singleImage);
      }
    }
    
    // ถ้ายังไม่มีรูปเลย ให้ parse จาก quotation_image (fallback)
    if (_imageUrls.isEmpty) {
      final quotationImage = widget.auctionData['quotation_image'];
      if (quotationImage != null) {
        try {
          String imageData = quotationImage.toString().trim();
          
          // ลบ quotes นอกสุดถ้ามี (สำหรับกรณี "[\"img.jpg\"]")
          if (imageData.startsWith('"') && imageData.endsWith('"')) {
            imageData = imageData.substring(1, imageData.length - 1);
            // Unescape backslashes
            imageData = imageData.replaceAll('\\"', '"').replaceAll('\\\\', '\\');
          }
          
          // ถ้าเป็น JSON array string ให้ parse
          if (imageData.startsWith('[') && imageData.endsWith(']')) {
            // ลอง parse หลายครั้งในกรณีที่ double encoded
            dynamic parsed = imageData;
            for (int i = 0; i < 3; i++) {
              try {
                if (parsed is String) {
                  parsed = jsonDecode(parsed);
                } else {
                  break;
                }
              } catch (e) {
                break;
              }
            }
            
            if (parsed is List && parsed.isNotEmpty) {
              for (var img in parsed) {
                if (img != null && img.toString().isNotEmpty) {
                  // Clean the image name
                  String imgName = img.toString()
                      .replaceAll('"', '')
                      .replaceAll('\\', '')
                      .trim();
                  if (imgName.isNotEmpty) {
                    _imageUrls.add(_buildImageUrl(imgName));
                  }
                }
              }
            }
          } else if (imageData.isNotEmpty && 
                     imageData != '[]' && 
                     imageData != '"[]"') {
            // ถ้าเป็น string เดียว
            imageData = imageData
                .replaceAll('"', '')
                .replaceAll('\\', '')
                .trim();
            
            if (imageData.isNotEmpty) {
              _imageUrls.add(_buildImageUrl(imageData));
            }
          }
        } catch (e) {
          AppLog.w('Error parsing images in auction_detail_view_page: $e');
        }
      }
    }
    
    // ถ้ายังไม่มีรูปเลย ให้ใช้ noimage.jpg
    if (_imageUrls.isEmpty) {
      _imageUrls.add('assets/images/noimage.jpg');
    }
  }
  
  // Build image URL from image name
  String _buildImageUrl(String imageName) {
    if (imageName.isEmpty || 
        imageName == '[]' || 
        imageName == 'assets/images/noimage.jpg' ||
        imageName.startsWith('http://') ||
        imageName.startsWith('https://') ||
        imageName.startsWith('assets/')) {
      return imageName;
    }
    
    // Check if it's a valid image extension
    final validExtensions = ['.jpg', '.jpeg', '.png', '.gif', '.webp'];
    final hasValidExtension = validExtensions.any((ext) => 
        imageName.toLowerCase().endsWith(ext));
    
    if (!hasValidExtension) {
      return 'assets/images/noimage.jpg';
    }
    
    // Build full URL
    String baseUrl = 'https://cm-mecustomers.com/${Config.erpCloudmate}/modules/sales/uploads/quotation/$imageName';
    
    
    return baseUrl;
  }

  /// หมดเวลาแล้วหรือยัง (เวลาเซิร์ฟเวอร์ ใช้ข้อมูลล่าสุดถ้ามี)
  bool _isEnded() =>
      BidService.timeBlock({...widget.auctionData, ...?_latestAuctionData}) == BidBlock.ended;

  /// ให้ส่วนที่แยกไป part file (extension) สั่งวาดใหม่ได้ (setState ใช้ได้เฉพาะในคลาส)
  void _update(VoidCallback fn) => setState(fn);

  bool _isReverseAuction() => _auction.type == AuctionType.priceDown;

  /// ชื่อผู้ขาย (ไม่มี = CloudmateTH แบบเดิม)
  String get _sellerName => _auction.sellerName.isEmpty ? 'CloudmateTH' : _auction.sellerName;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      resizeToAvoidBottomInset: false, // ป้องกัน keyboard บัง content
      appBar: AppBar(
        elevation: 0,
        title: Text(
          'รายละเอียดสินค้า',
          style: TextStyle(
            fontSize: 20,
            fontWeight: FontWeight.bold,
            color: context.bp.onHeader,
          ),
        ),
        leading: const BackButton(),
        actions: [
          IconButton(
            icon: Icon(Icons.share, color: context.bp.onHeader),
            tooltip: 'แชร์',
            onPressed: _shareAuction,
          ),
        ],
      ),
      body: SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Product Image
            _buildProductImage(),

            // Product Info
            _buildProductInfo(context),

            // Realtime Auction Price
            RealtimeAuctionPriceWidget(
              key: realtimePriceKey,
              quotationId: _auction.infoId,
              baseUrl: Config.apiUrlAuction,
              auctionTitle: _auction.title,
            ),


            // Item Notes
            _buildItemNotes(context),

            // Seller Info
            _buildSellerInfo(context),

            // ระยะท้ายหน้า (ปุ่มลงประมูลอยู่ในแถบล่างแยก ไม่บังเนื้อหาแล้ว)
            SizedBox(height: 24),
          ],
        ),
      ),
      // แถบล่างติดจอ: ขั้นต่ำ + ปุ่มลงประมูล (เดิมเป็นปุ่มลอยที่บังกล่องราคาและการ์ดผู้ขาย · รายงานไล่ใช้แอปข้อ 4)
      bottomNavigationBar: _buildBidBar(context),
    );
  }


  /// แชร์ประมูล: คัดลอกข้อความลงคลิปบอร์ด (ดู AuctionShare)
  Future<void> _shareAuction() async {
    final price = realtimePriceKey.currentState?._auctionData?['current_price'] ?? _auction.currentPrice;
    await AuctionShare.copy(context, [
      'ประมูล: ${_auction.title}',
      'ราคาปัจจุบัน ${Format.formatCurrency(price)}',
    ]);
  }

  /// แถบล่าง: ราคาขั้นต่ำทางซ้าย ปุ่มลงประมูลทางขวา สีตามธีม
  Widget _buildBidBar(BuildContext context) {
    final bp = context.bp;
    final scheme = Theme.of(context).colorScheme;
    final ended = _isEnded();
    final reverse = _isReverseAuction();
    final minInc = Format.formatCurrency(_latestAuctionData?['minimum_increase'] ?? _auction.minimumIncrease);
    final BoxDecoration buttonBox = ended
        ? BoxDecoration(color: bp.surfaceAlt, borderRadius: BorderRadius.circular(28))
        : reverse
            ? BoxDecoration(color: bp.bad, borderRadius: BorderRadius.circular(28))
            : bp.buttonDecoration().copyWith(borderRadius: BorderRadius.circular(28));
    final Color onButton = ended ? bp.muted : (reverse ? scheme.onError : bp.onPrimary);

    return Container(
      decoration: BoxDecoration(
        color: bp.surface,
        border: Border(top: BorderSide(color: bp.line)),
        boxShadow: bp.shadow,
      ),
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 10, 16, 10),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      reverse ? 'ลดขั้นต่ำครั้งละ' : 'เพิ่มขั้นต่ำครั้งละ',
                      style: TextStyle(fontSize: 12, color: bp.muted),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      minInc,
                      style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: bp.text),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 12),
              Container(
                height: 52,
                constraints: const BoxConstraints(minWidth: 168),
                decoration: buttonBox,
                child: ElevatedButton(
                  onPressed: () => _onBidPressed(context),
                  // หมดเวลาแล้ว: ปุ่มเป็นสีเทา กดแล้วบอกว่าปิดแล้ว (ไม่เปิดช่องกรอกราคา)
                  style: ElevatedButton.styleFrom(
                    backgroundColor: Colors.transparent,
                    shadowColor: Colors.transparent,
                    foregroundColor: onButton,
                    padding: const EdgeInsets.symmetric(horizontal: 20),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(28)),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(reverse ? Icons.trending_down : Icons.gavel, color: onButton, size: 20),
                      const SizedBox(width: 8),
                      Text(
                        ended ? 'ปิดประมูลแล้ว' : (reverse ? 'เสนอราคา' : 'ลงประมูล'),
                        style: TextStyle(color: onButton, fontSize: 16, fontWeight: FontWeight.bold),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
