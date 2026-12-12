import 'package:flutter/material.dart';
import 'package:e_auction/theme/bid_palette.dart';
import 'package:e_auction/models/auction.dart';
import 'package:e_auction/core/app_log.dart';
import 'package:e_auction/core/cm_api.dart';
import 'package:e_auction/core/refresh_policy.dart';
import 'package:e_auction/services/push_notification_service.dart';
import 'package:e_auction/core/app_error.dart';
import 'package:e_auction/core/server_clock.dart';
import 'package:e_auction/services/bid_service.dart';
import 'package:e_auction/views/first_page/widgets/complete_profile_dialog.dart';
import 'package:e_auction/theme/app_theme.dart';
import 'package:e_auction/utils/format.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:e_auction/services/product_service.dart';
import 'dart:convert';
import 'dart:async';
import 'package:e_auction/views/config/config_prod.dart';
import 'package:e_auction/views/first_page/widgets/auction_image_widget.dart';
import 'package:e_auction/views/first_page/widgets/auction_share.dart';
import 'package:e_auction/views/first_page/widget_home_cm/notification_prompt.dart';
import 'package:e_auction/services/notification_permission.dart';
import 'package:e_auction/core/app_url.dart';

part 'quantity_detail/booking_flow.dart';
part 'quantity_detail/price_box.dart';
part 'quantity_detail/product_sections.dart';

class QuantityReductionAuctionDetailPage extends StatefulWidget {
  final Map<String, dynamic> auctionData;

  QuantityReductionAuctionDetailPage({super.key, required this.auctionData});

  @override
  _QuantityReductionAuctionDetailPageState createState() => _QuantityReductionAuctionDetailPageState();
}

class _QuantityReductionAuctionDetailPageState
    extends State<QuantityReductionAuctionDetailPage> with WidgetsBindingObserver {
  Map<String, dynamic>? _latestAuctionData;

  /// ข้อมูลตอนเปิดหน้า (T5) · ข้อมูลล่าสุดจากเซิร์ฟเวอร์ยังอยู่ใน _latestAuctionData
  late final Auction _auction = Auction.fromApp(widget.auctionData);

  /// ชื่อผู้ขาย (ไม่มี = CloudmateTH แบบเดิม)
  String get _sellerName => _auction.sellerName.isEmpty ? 'CloudmateTH' : _auction.sellerName;
  bool _isJoining = false;
  late ProductService _productService;
  
  // เพิ่มตัวแปรสำหรับ countdown
  bool _isCountdownActive = false;
  int _countdownSeconds = 15;
  Timer? _countdownTimer;
  int? _pendingBookingQuantity;

  // Image gallery state
  int _selectedImageIndex = 0;
  List<String> _imageUrls = [];

  /// ทางเดิม: ดึงจำนวนที่เหลือใหม่ทุก 15 วิ ระหว่างเปิดหน้า (เดิมไม่ดึงเอง ⚠1) · หยุดเมื่ออยู่เบื้องหลังหรือปิดแล้ว
  Timer? _refreshTimer;

  /// ทาง cm-api: ถามสถานะย่อ (state + ETag) ทุก 3 วิเมื่อเหลือ ≤ 5 นาทีหรือมีคนเพิ่งจอง นอกนั้น 10 วิ
  /// ดึงรายละเอียด + ประวัติเต็มเฉพาะเมื่อ version เปลี่ยน · push reservation_result / auction_closed ปลุกให้ถามทันที
  /// หยุดเมื่ออยู่เบื้องหลังหรือมีหน้าอื่นทับ · ปิดรอบแล้วหยุด (F1)
  RefreshPolicy? _refresh;
  late final AuctionStateWatch _watch = AuctionStateWatch(_auction.infoId);

  /// ช่วงถามรอบถัดไป · ปิดรอบแล้ว (จองครบ / หมดเวลา) = หยุด
  Duration? _nextInterval() {
    if (_watch.closed || _isAuctionEnded()) return null;
    final end = _watch.last?.endsAt ??
        DateTime.tryParse(_latestAuctionData?['auction_end_date']?.toString() ?? '') ??
        _auction.endAt;
    final history = _latestAuctionData?['bid_history'];
    DateTime? lastBid = history is List && history.isNotEmpty && history.last is Map
        ? DateTime.tryParse('${(history.last as Map)['bid_time'] ?? ''}')
        : null;
    final seen = _watch.lastBidSeenAt;
    if (seen != null && (lastBid == null || seen.isAfter(lastBid))) lastBid = seen;
    return AuctionStateWatch.interval(endsAt: end, lastBidAt: lastBid);
  }

  /// ทาง cm-api: ถามสถานะย่อ ดึงเต็มเฉพาะเมื่อเปลี่ยน (หรือยังไม่เคยได้ข้อมูล)
  Future<void> _syncState(RefreshReason reason) async {
    final changed = await _watch.check();
    if (!mounted) return;
    if (changed || _latestAuctionData == null) {
      // ดึงเต็มไม่สำเร็จ: ลืม ETag ที่เพิ่งจด ให้รอบหน้าดึงเต็มอีก (ไม่งั้นได้ 304 แล้วจำนวนเหลือบนจอค้าง)
      if (!await _loadLatestData()) _watch.reset();
    } else if (_watch.closed) {
      setState(() {}); // วาดปุ่มเป็นปิดรอบแล้ว
    }
  }

  void _startRefresh() {
    if (CmApi.enabled) {
      _refresh?.dispose();
      _refresh = RefreshPolicy(
        onRefresh: _syncState,
        interval: _nextInterval,
        isActive: () => mounted && (ModalRoute.of(context)?.isCurrent ?? true),
        pushes: PushNotificationService.messages,
        pushTypes: const {'reservation_result', 'auction_closed'},
        pushFilter: (data) => data['auction_id'] == _auction.infoId,
      )..start(immediate: true);
      return;
    }
    _refreshTimer?.cancel();
    _refreshTimer = Timer.periodic(const Duration(seconds: 15), (_) {
      if (!mounted) return;
      if (_isAuctionEnded()) {
        _refreshTimer?.cancel();
        setState(() {});
        return;
      }
      _loadLatestData();
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (_refresh != null) return; // ทาง cm-api RefreshPolicy จัดการเอง
    if (state == AppLifecycleState.resumed) {
      _loadLatestData();
      _startRefresh();
    } else if (state == AppLifecycleState.paused) {
      _refreshTimer?.cancel();
    }
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _startRefresh();
    _productService = ProductService(baseUrl: Config.apiUrlAuction);
    _parseImages();
    // โหลดข้อมูลทันทีเมื่อเปิดหน้า (ทาง cm-api RefreshPolicy ถามสถานะย่อแล้วโหลดให้ตอนเริ่ม)
    if (!CmApi.enabled) _loadLatestData();
    AppLog.d('DEBUG: initState - Loading latest data for AS03');
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _refreshTimer?.cancel();
    _refresh?.dispose();
    _countdownTimer?.cancel();
    super.dispose();
  }

  /// ให้ส่วนที่แยกไป part file (extension) สั่งวาดใหม่ได้ (setState ใช้ได้เฉพาะในคลาส)
  void _update(VoidCallback fn) => setState(fn);

  // Parse images from auctionData
  void _parseImages() {
    _imageUrls = [];
    
    // ใช้ข้อมูลจาก _latestAuctionData ถ้ามี (ข้อมูลล่าสุด) หรือ widget.auctionData (ข้อมูลเริ่มต้น)
    final dataSource = _latestAuctionData ?? widget.auctionData;
    
    // ใช้ images array ที่ parse แล้วจาก product_service
    if (dataSource['images'] != null && dataSource['images'] is List) {
      final imagesList = dataSource['images'] as List;
      if (imagesList.isNotEmpty) {
        for (var img in imagesList) {
          if (img != null && img.toString().isNotEmpty) {
            _imageUrls.add(img.toString());
          }
        }
      }
    }
    
    // ถ้ายังไม่มีรูป ให้ใช้ image เดียว (backward compatibility)
    if (_imageUrls.isEmpty && dataSource['image'] != null) {
      final singleImage = dataSource['image'].toString();
      if (singleImage.isNotEmpty && singleImage != 'assets/images/noimage.jpg') {
        _imageUrls.add(singleImage);
      }
    }
    
    // ถ้ายังไม่มีรูปเลย ให้ parse จาก quotation_image (fallback)
    if (_imageUrls.isEmpty) {
      final quotationImage = dataSource['quotation_image'];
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
          AppLog.w('Error parsing images in quantity_reduction_auction_detail_page: $e');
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
    if (imageName.startsWith('http')) return AppUrl.secure(imageName); // cm-api ส่ง URL เต็ม
    String baseUrl = 'https://cm-mecustomers.com/${Config.erpCloudmate}/modules/sales/uploads/quotation/$imageName';
    
    
    return baseUrl;
  }

  // Helper method to parse any value to double
  double _parseToDouble(dynamic value) {
    if (value == null) return 0.0;
    if (value is double) return value;
    if (value is int) return value.toDouble();
    if (value is String) {
      return double.tryParse(value) ?? 0.0;
    }
    return 0.0;
  }

  int? _safeToInt(dynamic value) {
    if (value == null) return null;
    if (value is int) return value;
    if (value is double) return value.toInt();
    if (value is String) {
      // ลบ whitespace และ quotes
      final cleanValue = value.trim().replaceAll('"', '').replaceAll("'", '');
      AppLog.d('DEBUG: _safeToInt - Original: "$value", Cleaned: "$cleanValue"');
      return int.tryParse(cleanValue);
    }
    return null;
  }

  String _formatBidTime(String bidTime) {
    try {
      final dateTime = DateTime.parse(bidTime);
      final now = ServerClock.now();
      final difference = now.difference(dateTime);

      if (difference.inSeconds < 60) {
        return '${difference.inSeconds} วินาทีที่ผ่านมา';
      } else if (difference.inMinutes < 60) {
        return '${difference.inMinutes} นาทีที่ผ่านมา';
      } else if (difference.inHours < 24) {
        return '${difference.inHours} ชั่วโมงที่ผ่านมา';
      } else {
        return '${difference.inDays} วันที่ผ่านมา';
      }
    } catch (e) {
      return bidTime; // Return original if parsing fails
    }
  }

  /// แชร์ประมูล: คัดลอกข้อความ (ชื่อ ราคาเหมา จำนวนที่เหลือ ทางเข้าแอป) ลงคลิปบอร์ด แบบเดียวกับหน้า AS01/AS02
  Future<void> _shareAuction(double price, int remaining, int total) => AuctionShare.copy(context, [
        'ประมูลแบบลดจำนวน: ${_auction.title}',
        'ราคาชิ้นละ ${Format.formatCurrency(price)}',
        if (total > 0) 'เหลือ $remaining จาก $total รายการ',
      ]);

  @override
  Widget build(BuildContext context) {
    // แปลงข้อมูลให้เป็น type ที่ถูกต้อง
    final currentPriceRaw = _latestAuctionData?['current_price'] ?? _auction.currentPrice;
    final startingPriceRaw = _latestAuctionData?['star_price'] ?? _auction.startingPrice;
    
    // ใช้ข้อมูลจาก ProductService
    int maxQuantity, currentQuantitySold, remainingQuantity;
    
    if (_latestAuctionData != null) {
      // ใช้ข้อมูลจาก ProductService
      maxQuantity = _safeToInt(_latestAuctionData!['max_quantity_available']) ?? 
                   _auction.quantity;
      currentQuantitySold = _safeToInt(_latestAuctionData!['current_quantity_sold']) ?? 0;
      remainingQuantity = maxQuantity - currentQuantitySold;
      
      AppLog.d('DEBUG: ProductService Data - max_quantity_available: ${_latestAuctionData!['max_quantity_available']}, current_quantity_sold: ${_latestAuctionData!['current_quantity_sold']}');
      AppLog.d('DEBUG: Calculated - maxQuantity: $maxQuantity, currentQuantitySold: $currentQuantitySold, remainingQuantity: $remainingQuantity');
      
      // ถ้าไม่มีข้อมูลใน API ให้ใช้ข้อมูลจาก widget
      if (maxQuantity == 0) {
        maxQuantity = _auction.quantity;
        remainingQuantity = maxQuantity;
      }
      if (remainingQuantity < 0) {
        remainingQuantity = 0;
      }
    } else {
      AppLog.d('DEBUG: _latestAuctionData is null, using widget data');
      // ใช้ข้อมูลจาก widget
      maxQuantity = _auction.quantity;
      currentQuantitySold = 0;
      remainingQuantity = maxQuantity;
    }

    // แปลงเป็น double
    final currentPrice = _parseToDouble(currentPriceRaw);
    final startingPrice = _parseToDouble(startingPriceRaw);

    // ระหว่างนับถอยหลังห้ามออกจากหน้าเงียบๆ (เดิมการจองหายโดยไม่บอก ⚠2) ให้เลือกจองเลยหรือยกเลิก
    return PopScope(
      canPop: !_isCountdownActive,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _confirmLeaveDuringCountdown();
      },
      child: Scaffold(
      resizeToAvoidBottomInset: false,
      appBar: AppBar(
        elevation: 0,
        title: Text(
          'ประมูลแบบลดจำนวน',
          style: TextStyle(
            fontSize: 20,
            fontWeight: FontWeight.bold,
            color: context.bp.onHeader,
          ),
        ),
        leading: const BackButton(),
        actions: [
          // ปุ่ม refresh ข้อมูล
          IconButton(
            icon: Icon(Icons.refresh, color: context.bp.onHeader),
            onPressed: () {
              _loadLatestData(showError: true);
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(
                  content: Text('กำลังอัปเดตข้อมูล...'),
                  duration: Duration(seconds: 1),
                  backgroundColor: context.bp.primary,
                ),
              );
            },
            tooltip: 'รีเฟรชข้อมูล',
          ),
          // ปุ่มรีเซทสำหรับทดสอบ
          // IconButton(
          //   icon: const Icon(Icons.restart_alt, color: Colors.orange),
          //   onPressed: () {
          //     _showResetConfirmationDialog();
          //   },
          //   tooltip: 'รีเซทการเข้าร่วม (สำหรับทดสอบ)',
          // ),
          IconButton(
            icon: Icon(Icons.share, color: context.bp.onHeader),
            tooltip: 'แชร์',
            onPressed: () => _shareAuction(currentPrice, remainingQuantity, maxQuantity),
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
            _buildProductInfo(),

            // Basic Info (แสดงข้อมูลพื้นฐานก่อน)
            _buildBasicInfo(currentPrice, startingPrice, maxQuantity, remainingQuantity, currentQuantitySold),

            // Product Details
            // _buildProductDetails(),

            // Item Notes
            _buildItemNotes(),

            // Seller Info
            _buildSellerInfo(),

            // Bottom spacing
            SizedBox(height: 100),
          ],
        ),
      ),
      floatingActionButton: _isCountdownActive 
        ? Container(
            margin: EdgeInsets.only(bottom: 16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                // แสดง countdown และจำนวนที่กำลังจะจอง
                Container(
                  padding: EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                  decoration: BoxDecoration(
                    color: Colors.orange,
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Column(
                    children: [
                      Text(
                        'ยกเลิกได้ใน $_countdownSeconds วินาที',
                        style: TextStyle(
                          color: Colors.white,
                          fontWeight: FontWeight.bold,
                          fontSize: 14,
                        ),
                      ),
                      if (_pendingBookingQuantity != null)
                        Text(
                          'กำลังจอง: $_pendingBookingQuantity รายการ',
                          style: TextStyle(
                            color: Colors.white,
                            fontWeight: FontWeight.w500,
                            fontSize: 12,
                          ),
                        ),
                    ],
                  ),
                ),
                SizedBox(height: 8),
                // ปุ่มยกเลิก
                FloatingActionButton.extended(
                  onPressed: _cancelBooking,
                  backgroundColor: Colors.red,
                  icon: Icon(Icons.cancel),
                  label: Text('ยกเลิกการจอง'),
                ),
              ],
            ),
          )
        : _isAuctionEnded()
            ? Container(
                margin: EdgeInsets.only(bottom: 16),
                child: FloatingActionButton.extended(
                  onPressed: null,
                  backgroundColor: Colors.grey,
                  icon: Icon(Icons.block),
                  label: Text('สิ้นสุดการประมูล'),
                ),
              )
            : FutureBuilder<int>(
                future: _getBookedQuantity(),
                builder: (context, snapshot) {
                  final bookedQuantity = snapshot.data ?? 0;
                  final maxQuantity = _getMaxAvailableQuantity();
                  final hasBooked = bookedQuantity > 0;
                  
                  return Container(
                    margin: EdgeInsets.only(bottom: 16),
                    child: FloatingActionButton.extended(
                      onPressed: _isAuctionEnded() ? null : _showBookingDialog,
                      backgroundColor: _isAuctionEnded() ? Colors.grey : Colors.purple,
                      icon: Icon(hasBooked ? Icons.add_shopping_cart : Icons.book_online),
                      label: Text(
                        _isAuctionEnded()
                            ? 'สิ้นสุดการประมูล'
                            : hasBooked
                                ? 'จองเพิ่ม (จองแล้ว $bookedQuantity รายการ)' 
                                : 'เข้าร่วมการจอง (เหลือ $maxQuantity รายการ)',
                      ),
                    ),
                  );
                },
              ),
    ),
    );
  }

  Future<int> _getBookedQuantity() async {
    // คำนวณจำนวนรวมจาก bid history ของ user นี้ (ไม่ต้องเช็ค _hasJoined เพราะสามารถจองเพิ่มได้)
    if (_latestAuctionData != null && _latestAuctionData!['bid_history'] != null) {
      int totalBookedQuantity = 0;
      final bidHistory = _latestAuctionData!['bid_history'] as List;
      
      // ใช้ bidder_id ที่เก็บไว้ใน SharedPreferences
      final prefs = await SharedPreferences.getInstance();
      final currentUserId = prefs.getString('id') ?? '';
      
      for (var bid in bidHistory) {
        final bidderId = bid['bidder_id']?.toString();
        if (bidderId == currentUserId) { // ใช้ bidder_id ของ user ปัจจุบัน
          final quantityRequested = _safeToInt(bid['quantity_requested']) ?? 0;
          totalBookedQuantity += quantityRequested;
          AppLog.d('DEBUG: Adding bid quantity: $quantityRequested for bidder_id: $bidderId');
        }
      }
      
      AppLog.d('DEBUG: Total booked quantity calculated: $totalBookedQuantity for user: $currentUserId');
      return totalBookedQuantity;
    }
    
    return 0; // ถ้ายังไม่มี bid_history ให้ return 0
  }

  // คำนวณจำนวน MAX ที่สามารถจองได้
  int _getMaxAvailableQuantity() {
    if (_latestAuctionData != null) {
      final maxQuantity = _safeToInt(_latestAuctionData!['max_quantity_available']) ?? 
                         _safeToInt(_latestAuctionData!['remaining_quantity']) ?? 0;
      final currentQuantitySold = _safeToInt(_latestAuctionData!['current_quantity_sold']) ?? 0;
      final remainingQuantity = maxQuantity - currentQuantitySold;
      
      if (remainingQuantity > 0) {
        return remainingQuantity;
      }
    }
    
    // Fallback: ใช้ข้อมูลจาก widget
    return _auction.quantity > 0 ? _auction.quantity : _auction.quantityMax;
  }


  // ตรวจสอบสถานะการประมูล (หมดเวลา หรือ ครบจำนวน)
  bool _isAuctionEnded() {
    // ตรวจสอบว่าครบจำนวนหรือไม่
    if (_latestAuctionData != null) {
      final maxQuantity = _safeToInt(_latestAuctionData!['max_quantity_available']) ?? 0;
      final currentQuantitySold = _safeToInt(_latestAuctionData!['current_quantity_sold']) ?? 0;
      
      if (currentQuantitySold >= maxQuantity && maxQuantity > 0) {
        return true; // ครบจำนวนแล้ว
      }
    }
    
    // ตรวจสอบว่าหมดเวลาหรือไม่
    final endDateStr = _latestAuctionData?['auction_end_date']?.toString() ??
        _auction.endAt?.toIso8601String();
    
    if (endDateStr != null && endDateStr.isNotEmpty) {
      try {
        final endDate = DateTime.parse(endDateStr);
        final now = ServerClock.now();
        if (now.isAfter(endDate)) {
          return true; // หมดเวลาแล้ว
        }
      } catch (e) {
        AppLog.w('DEBUG: Error parsing end date: $e');
      }
    }
    
    return false;
  }

  // รับเหตุผลที่สิ้นสุดการประมูล
  String _getAuctionEndReason() {
    // ตรวจสอบว่าครบจำนวนหรือไม่
    if (_latestAuctionData != null) {
      final maxQuantity = _safeToInt(_latestAuctionData!['max_quantity_available']) ?? 0;
      final currentQuantitySold = _safeToInt(_latestAuctionData!['current_quantity_sold']) ?? 0;
      
      if (currentQuantitySold >= maxQuantity && maxQuantity > 0) {
        return 'สินค้าครบจำนวนแล้ว ($currentQuantitySold/$maxQuantity รายการ)';
      }
    }
    
    // ตรวจสอบว่าหมดเวลาหรือไม่
    final endDateStr = _latestAuctionData?['auction_end_date']?.toString() ??
        _auction.endAt?.toIso8601String();
    
    if (endDateStr != null && endDateStr.isNotEmpty) {
      try {
        final endDate = DateTime.parse(endDateStr);
        final now = ServerClock.now();
        if (now.isAfter(endDate)) {
          return 'หมดเวลาการประมูลแล้ว';
        }
      } catch (e) {
        AppLog.w('DEBUG: Error parsing end date: $e');
      }
    }
    
    return 'สิ้นสุดการประมูล';
  }

}
