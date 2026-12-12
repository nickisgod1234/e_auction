import 'package:flutter/material.dart';
import 'package:e_auction/theme/theme_controller.dart';
import 'package:e_auction/theme/bid_palette.dart';
import 'package:e_auction/core/app_log.dart';
import 'dart:async';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:e_auction/views/config/config_prod.dart';
import 'package:e_auction/utils/format.dart';
import 'package:e_auction/services/product_service.dart';
import 'package:e_auction/views/first_page/widgets/my_auctions_dialogs.dart' as dialogs;
import 'package:e_auction/views/first_page/detail_page/detail_completed.dart';
import 'package:e_auction/services/winner_service.dart';
import 'package:e_auction/views/first_page/widgets/auction_image_widget.dart';


part 'my_auctions_widgets/won_card.dart';

// รูปสินค้าในการ์ดประวัติ: ใช้ AuctionImageWidget ตัวเดียวกับหน้าอื่น (ไม่มีรูป = กรอบสีธีม ไม่ใช่รูป No Image ภาษาอังกฤษ)
Widget _buildAuctionImage(String? imagePath,
    {double? width, double? height, BoxFit fit = BoxFit.cover}) {
  return AuctionImageWidget(
    imagePath: imagePath,
    width: width ?? 80,
    height: height ?? 80,
    fit: fit,
  );
}

// ฟังก์ชันเลือกภาพที่ถูกต้องแบบ async (ใช้ ProductService.convertToAppFormat เหมือนหน้า home)
Future<String> getAuctionImageWithFallback(Map<String, dynamic> auction) async {
  final productService = ProductService(baseUrl: Config.apiUrlAuction);

  try {
    // ดึงข้อมูลจาก getAllQuotations() เหมือนหน้า home
    final allQuotations = await productService.getAllQuotations();
    final quotationId =
        auction['quotation_more_information_id'] ?? auction['id'];

    // หา quotation ที่ตรงกับ ID
    final matchingQuotation = allQuotations?.firstWhere(
      (q) =>
          q['quotation_more_information_id']?.toString() ==
          quotationId.toString(),
      orElse: () => <String, dynamic>{},
    );

    if (matchingQuotation != null && matchingQuotation.isNotEmpty) {
      // ใช้ ProductService.convertToAppFormat เหมือนหน้า home
      final formattedAuctionData =
          productService.convertToAppFormat(matchingQuotation);
      final imageUrl =
          formattedAuctionData['image'] ?? 'assets/images/noimage.jpg';
      return imageUrl;
    } else {
      return 'assets/images/noimage.jpg';
    }
  } catch (e) {
    return 'assets/images/noimage.jpg';
  }
}

// Empty State Widget
Widget buildEmptyState(
    {required IconData icon, required String title, required String subtitle}) {
  return Center(
    child: Container(
      padding: EdgeInsets.all(32),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Container(
            padding: EdgeInsets.all(20),
            decoration: BoxDecoration(
              color: activePalette.surface,
              shape: BoxShape.circle,
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withOpacity(0.05),
                  blurRadius: 10,
                  offset: Offset(0, 2),
                ),
              ],
            ),
            child: Icon(icon, size: 48, color: activePalette.faint),
          ),
          SizedBox(height: 24),
          Text(
            title,
            style: TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.w600,
              color: activePalette.text,
            ),
            textAlign: TextAlign.center,
          ),
          SizedBox(height: 8),
          Text(
            subtitle,
            style: TextStyle(
              fontSize: 14,
              color: activePalette.muted,
            ),
            textAlign: TextAlign.center,
          ),
        ],
      ),
    ),
  );
}

// Active Bid Card Widget
class ActiveBidCard extends StatelessWidget {
  final Map<String, dynamic> auction;
  final VoidCallback onTap;
  final Color Function(String) getStatusColor;
  final String Function(String) getStatusText;
  final bool small;

  const ActiveBidCard({
    super.key,
    required this.auction,
    required this.onTap,
    required this.getStatusColor,
    required this.getStatusText,
    this.small = false,
  });

  @override
  Widget build(BuildContext context) {
    // ตรวจสอบ type ของ auction
    final typeCode = auction['quotation_type_code'] ?? auction['type_code'];
    final isAS03 = typeCode == 'AS03';
    
    return Container(
      margin: EdgeInsets.symmetric(
          horizontal: small ? 8 : 16, vertical: small ? 6 : 8),
      decoration: BoxDecoration(
        color: context.bp.surface,
        borderRadius: BorderRadius.circular(16),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.05),
            blurRadius: 10,
            offset: Offset(0, 2),
          ),
        ],
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: onTap,
        child: Padding(
          padding: EdgeInsets.all(small ? 12 : 16),
          child: Row(
            children: [
              // รูปภาพ
              ClipRRect(
                borderRadius: BorderRadius.circular(12),
                child: FutureBuilder<String>(
                  future: getAuctionImageWithFallback(auction),
                  builder: (context, snapshot) {
                    final imageUrl = snapshot.data ?? 'assets/images/noimage.jpg';
                    return _buildAuctionImage(imageUrl,
                        width: small ? 60 : 80, height: small ? 60 : 80);
                  },
                ),
              ),
              SizedBox(width: 16),
              // ข้อมูล
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // หัวข้อและป้าย
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            auction['title'],
                            style: TextStyle(
                              fontWeight: FontWeight.bold, 
                              fontSize: small ? 14 : 16,
                              color: context.bp.text,
                            ),
                          ),
                        ),
                        if (isAS03)
                          Container(
                            padding: EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                            decoration: BoxDecoration(
                              color: Colors.purple.withOpacity(0.1),
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(color: Colors.purple.withOpacity(0.3)),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(Icons.trending_down, color: Colors.purple, size: 14),
                                SizedBox(width: 4),
                                Text(
                                  'ลดจำนวน',
                                  style: TextStyle(
                                    color: Colors.purple,
                                    fontSize: 11,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ],
                            ),
                          ),
                      ],
                    ),
                    SizedBox(height: 8),
                    // ข้อมูลรายละเอียด
                    if (isAS03) ...[
                      // สำหรับ AS03 แสดงข้อมูลการจอง
                      Text(
                        'จำนวนที่จอง: ${auction['quantity_requested'] ?? auction['myBid'] ?? 0} รายการ',
                        style: TextStyle(fontSize: small ? 12 : 14, color: Colors.purple[700], fontWeight: FontWeight.w500),
                      ),
                      SizedBox(height: 4),
                      Text(
                        'ราคาต่อชิ้น: ${Format.formatCurrency(auction['currentPrice'])}',
                        style: TextStyle(fontSize: small ? 12 : 14, color: context.bp.muted),
                      ),
                      SizedBox(height: 4),
                      Text(
                        'ยอดรวม: ${Format.formatCurrency((auction['quantity_requested'] ?? 0) * (auction['currentPrice'] ?? 0))}',
                        style: TextStyle(fontSize: small ? 12 : 14, fontWeight: FontWeight.w600, color: context.bp.text),
                      ),
                    ] else ...[
                      // สำหรับ auction ปกติ
                      Text(
                        'ราคาที่ฉันเสนอ: ${Format.formatCurrency(auction['myBid'])}',
                        style: TextStyle(fontSize: small ? 12 : 14, color: context.bp.muted),
                      ),
                      SizedBox(height: 4),
                      Text(
                        'ราคาปัจจุบัน: ${Format.formatCurrency(auction['currentPrice'])}',
                        style: TextStyle(fontSize: small ? 12 : 14, color: context.bp.muted),
                      ),
                      SizedBox(height: 4),
                      Text(
                        // ยังไม่รู้อันดับ ไม่แสดง "อันดับที่ -"
                        [
                          '${auction['timeRemaining'] ?? ''}'.trim(),
                          if (!{'', '-', 'null', '0'}.contains('${auction['myBidRank'] ?? ''}'.trim()))
                            'อันดับที่ ${auction['myBidRank']}',
                        ].where((v) => v.isNotEmpty).join(' • '),
                        style: TextStyle(fontSize: small ? 12 : 14, color: context.bp.muted),
                      ),
                    ],
                  ],
                ),
              ),
              SizedBox(width: 12),
              // สถานะ
              Container(
                padding: EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                // ป้ายสถานะ: พื้นอ่อน ตัวอักษรสีสถานะ อ่านได้ทุกธีม
                decoration: BoxDecoration(
                  color: (isAS03 ? context.bp.primary : getStatusColor(auction['status'] ?? 'unknown')).withOpacity(0.14),
                  borderRadius: BorderRadius.circular(16),
                ),
                child: Text(
                  isAS03 ? 'จองแล้ว' : getStatusText(auction['status'] ?? 'unknown'),
                  style: TextStyle(
                    color: isAS03 ? context.bp.primary : getStatusColor(auction['status'] ?? 'unknown'),
                    fontSize: small ? 10 : 12,
                    fontWeight: FontWeight.bold,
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

// Won Auction Card Widget
Future<bool> _isAppleTestAccount() async {
  final prefs = await SharedPreferences.getInstance();
  final userId = prefs.getString('id') ?? '';
  final phoneNumber = prefs.getString('phone') ?? '';

  return userId == 'APPLE_TEST_ID' || phoneNumber == '0001112345';
}

Future<bool> validateWinnerInfo(BuildContext context) async {
  final prefs = await SharedPreferences.getInstance();
  final firstname = prefs.getString('winner_firstname') ?? '';
  final lastname = prefs.getString('winner_lastname') ?? '';
  final phone = prefs.getString('winner_phone') ?? '';
  final address = prefs.getString('winner_address') ?? '';
  final provinceId = prefs.getString('winner_province_id') ?? '';
  final districtId = prefs.getString('winner_district_id') ?? '';
  final subDistrictId = prefs.getString('winner_sub_district_id') ?? '';

  if (firstname.isEmpty ||
      lastname.isEmpty ||
      phone.isEmpty ||
      address.isEmpty ||
      provinceId.isEmpty ||
      districtId.isEmpty ||
      subDistrictId.isEmpty) {
    if (!context.mounted) return false;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('กรุณากรอกข้อมูลผู้ชนะให้ครบถ้วน'),
        backgroundColor: Colors.red,
      ),
    );
    return false;
  }
  
  // ตรวจสอบข้อมูลที่อยู่ใหม่ (ไม่บังคับ แต่แนะนำ)
  final village = prefs.getString('winner_village') ?? '';
  final road = prefs.getString('winner_road') ?? '';
  final postalCode = prefs.getString('winner_postal_code') ?? '';
  
  // แสดงคำแนะนำถ้าข้อมูลที่อยู่ใหม่ไม่ครบ
  if (village.isEmpty || road.isEmpty || postalCode.isEmpty) {
    if (!context.mounted) return true;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('แนะนำให้กรอกข้อมูลที่อยู่เพิ่มเติมเพื่อความสมบูรณ์'),
        backgroundColor: Colors.orange,
        duration: Duration(seconds: 3),
      ),
    );
  }
  
  return true;
}
