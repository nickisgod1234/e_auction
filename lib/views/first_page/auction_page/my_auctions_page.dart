import 'package:e_auction/models/winner.dart';
import 'package:e_auction/theme/bid_palette.dart';
import 'package:e_auction/models/bid_record.dart';
import 'package:e_auction/services/auth_service/cm_auth_service.dart';
import 'package:e_auction/core/app_log.dart';
import 'package:e_auction/core/app_error.dart';
import 'package:e_auction/core/cm_api.dart';
import 'package:flutter/material.dart';
import 'package:e_auction/views/first_page/auction_page/auction_detail_view_page.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:e_auction/services/auth_service/auth_service.dart';
import 'package:e_auction/views/config/config_prod.dart';
import 'package:e_auction/views/first_page/widgets/my_auctions_dialogs.dart'
    as dialogs;
import 'package:e_auction/views/first_page/widgets/my_auctions_widgets.dart'
    as widgets;
import 'package:e_auction/utils/format.dart';
import 'package:e_auction/services/user_bid_history_service.dart';
import 'package:e_auction/services/winner_service.dart';
import 'package:e_auction/services/product_service.dart';
import 'dart:async';
import 'package:e_auction/views/first_page/auction_page/quantity_reduction_auctions_page.dart';

part 'my_auctions/loaders.dart';
part 'my_auctions/winner_form.dart';
part 'my_auctions/profile_dialog.dart';

class MyAuctionsPage extends StatefulWidget {
  /// ฝังในแท็บสินค้าของฉัน จึงไม่ต้องมีแถบด้านบนและปุ่มย้อนกลับซ้ำ
  final bool embedded;

  const MyAuctionsPage({super.key, this.embedded = false});

  @override
  State<MyAuctionsPage> createState() => _MyAuctionsPageState();
}

class _MyAuctionsPageState extends State<MyAuctionsPage>
    with SingleTickerProviderStateMixin {
  late TabController _tabController;

  // Auth service instance
  late AuthService _authService;

  // Address data for zip code lookup
  List<Map<String, dynamic>> addressData = [];

  // Form controllers for winner information
  final Map<String, TextEditingController> _controllers = {
    'firstname': TextEditingController(),
    'lastname': TextEditingController(),
    'phone': TextEditingController(),
    'address': TextEditingController(),
    'taxNumber': TextEditingController(),
    'email': TextEditingController(),
    'provinceId': TextEditingController(),
    'districtId': TextEditingController(),
    'subDistrictId': TextEditingController(),
    'sub': TextEditingController(),
    'zipCode': TextEditingController(),
    // ข้อมูลที่อยู่ใหม่
    'village': TextEditingController(),
    'road': TextEditingController(),
    'postalCode': TextEditingController(),
    'country': TextEditingController(),
  };

  // User's auction history from API
  List<BidRecord> _activeBids = [];
  bool _isLoadingActiveBids = true;

  // User's won auctions from API
  List<Winner> _wonAuctions = [];
  bool _isLoadingWonAuctions = true;

  /// ให้ส่วนที่แยกไป part file (extension) สั่งวาดใหม่ได้ (setState ใช้ได้เฉพาะในคลาส)
  void _update(VoidCallback fn) => setState(fn);

  @override
  void initState() {
    super.initState();
    AppLog.d('🔍 DEBUG: MyAuctionsPage initState called');
    
    _tabController = TabController(length: 2, vsync: this);
    _tabController.addListener(() {
      setState(() {});
    });
    _authService = AuthService(baseUrl: Config.apiUrlotpsever);
    
    // Debug: ตรวจสอบ user ID ใน SharedPreferences
    SharedPreferences.getInstance().then((prefs) {
      final userId = prefs.getString('id') ?? '';
      final name = prefs.getString('name') ?? '';
      final email = prefs.getString('email') ?? '';
      final phone = prefs.getString('phone') ?? '';
      
      AppLog.d('🔍 DEBUG: SharedPreferences data:');
      AppLog.d('🔍 DEBUG: - User ID: "$userId"');
      AppLog.d('🔍 DEBUG: - Name: "$name"');
      AppLog.d('🔍 DEBUG: - Email: "$email"');
      AppLog.d('🔍 DEBUG: - Phone: "$phone"');
    });
    
    _loadAddressData();
    _loadUserBidHistory();
    _loadUserWonAuctions();

    // ปิดการ auto check และประกาศผู้ชนะอัตโนมัติ (เพราะสินค้ามีเยอะ)
    // _checkAndAnnounceAllEndedAuctions();
  }

  Future<void> _loadAddressData() async {
    try {
      final data = await _authService.getAddressData();
      if (mounted) {
        setState(() {
          addressData = data;
        });
      }
    } catch (e) {
      // fallback: do nothing, addressData will be empty
    }
  }

  /// โหลดรายการประมูลของฉันทั้ง 2 ส่วนใหม่ (ใช้กับปุ่มลองใหม่)
  void _reloadLists() {
    _loadUserBidHistory();
    _loadUserWonAuctions();
  }

  @override
  void dispose() {
    _tabController.dispose();
    _controllers.forEach((key, controller) => controller.dispose());
    super.dispose();
  }

  // Helper functions that are still needed
  /// สีสถานะจากธีม (ใช้เป็นตัวอักษรบนพื้นอ่อนของป้าย)
  Color _getStatusColor(String status) {
    final bp = context.bp;
    switch (status) {
      case 'winning':
      case 'won':
        return bp.ok;
      case 'active':
        return bp.primary;
      case 'outbid':
        return bp.warn;
      case 'lost':
        return bp.bad;
      default:
        return bp.muted;
    }
  }

  String _getStatusText(String status) => MyBidStatus.fromCode(status).label;

  void _showValidationError(String message) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        backgroundColor: Colors.red,
        duration: const Duration(seconds: 3),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    // Filter lists for each tab using 'auction_end_date' or fallback to 'auction_end_time'
    // ยังไม่ปิด (เวลาเซิร์ฟเวอร์ · เดิมใช้นาฬิกาเครื่อง)
    final List<BidRecord> filteredActiveBids = _activeBids.where((bid) => !bid.hasEndedAt()).toList();
    // For won tab, use only _wonAuctions from WinnerService
    final List<Winner> filteredWonAuctions = _wonAuctions.where((w) => w.hasEndedAt()).toList();

    final body = Column(
        children: [
          // Modern Tab Bar
          Container(
            margin: EdgeInsets.all(16),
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
            child: Row(
              children: [
                Expanded(
                  child: TabBar(
              controller: _tabController,
              // แท็บที่เลือกใช้สีหลักของธีม (เดิมพื้นเทาดูเหมือนปุ่มกดไม่ได้ · รายงานไล่ใช้แอปข้อ 11)
              labelColor: context.bp.onPrimary,
              unselectedLabelColor: context.bp.muted,
              indicator: BoxDecoration(
                color: context.bp.primary,
                borderRadius: BorderRadius.circular(12),
              ),
              indicatorSize: TabBarIndicatorSize.tab,
              dividerColor: Colors.transparent,
              tabs: [
                Tab(
                  child: Container(
                    padding: EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                    child: Text(
                      'กำลังประมูล\n${filteredActiveBids.length}',
                      textAlign: TextAlign.center,
                      style:
                          TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
                    ),
                  ),
                ),
                Tab(
                  child: Container(
                    padding: EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                    child: Text(
                      'ชนะ\n${filteredWonAuctions.length}',
                      textAlign: TextAlign.center,
                      style:
                          TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
                    ),
                  ),
                ),
              ],
                  ),
                ),
                if (widget.embedded)
                  IconButton(
                    icon: const Icon(Icons.refresh, size: 20),
                    onPressed: () {
                      _loadUserBidHistory();
                      _loadUserWonAuctions();
                    },
                  ),
              ],
            ),
          ),
          Expanded(
            child: TabBarView(
              controller: _tabController,
              children: [
                // Active Bids Tab
                _isLoadingActiveBids
                    ? Center(child: CircularProgressIndicator())
                    : filteredActiveBids.isEmpty
                        ? widgets.buildEmptyState(
                            icon: Icons.gavel,
                            title: 'ไม่มีรายการที่กำลังประมูล',
                            subtitle: 'คุณยังไม่ได้เข้าร่วมการประมูลใดๆ',
                          )
                        : ListView.builder(
                            padding: EdgeInsets.symmetric(horizontal: 8),
                            itemCount: filteredActiveBids.length,
                            itemBuilder: (context, index) {
                              // การ์ดยังรับ Map (ย้ายตอนรวม my_auctions_widget(s) ใน L2)
                              final auction = filteredActiveBids[index].toMap();
                              final prefs = SharedPreferences.getInstance();
                              return FutureBuilder<SharedPreferences>(
                                future: prefs,
                                builder: (context, snapshot) {
                                  if (!snapshot.hasData) {
                                    auction['myBidRank'] = '-';
                                    return widgets.ActiveBidCard(
                                      auction: auction,
                                      onTap: () async {
                                        // ตรวจสอบ type ของ auction
                                        final typeCode =
                                            auction['quotation_type_code'] ??
                                                auction['type_code'];
                                        final quantityRequested =
                                            auction['quantity_requested'] ?? 0;
                                        final auctionType =
                                            auction['quotation_type_code'] ??
                                                '';
                                        final quantityDiscountEnabled = auction[
                                                'quantity_discount_enabled'] ??
                                            '';

                                        // เช็คว่าเป็น AS03 หรือไม่ (ใช้ข้อมูลจาก API)
                                        final isAS03 = typeCode == 'AS03' ||
                                            auctionType ==
                                                'quantity_discount' ||
                                            (quantityDiscountEnabled == 't' &&
                                                quantityRequested > 0);

                                        if (isAS03) {
                                          // สำหรับ AS03 ไปหน้า quantity reduction
                                          final productService = ProductService(
                                              baseUrl: Config.apiUrlAuction);
                                          final quotationId = auction[
                                                  'quotation_more_information_id'] ??
                                              auction['id'];

                                          // ดึงข้อมูลล่าสุดจาก API
                                          final allQuotations =
                                              await productService
                                                  .getAllQuotations();
                                          if (!context.mounted) return;
                                          final matchingQuotation =
                                              allQuotations?.firstWhere(
                                            (q) =>
                                                q['quotation_more_information_id']
                                                    ?.toString() ==
                                                quotationId.toString(),
                                            orElse: () => <String, dynamic>{},
                                          );

                                          if (matchingQuotation != null &&
                                              matchingQuotation.isNotEmpty) {
                                            // ใช้ข้อมูลจาก getAllQuotations() และเพิ่ม type_code
                                            final formattedAuctionData =
                                                productService
                                                    .convertToAppFormat(
                                                        matchingQuotation);
                                            // เพิ่ม type_code เพื่อให้หน้า quantity reduction รู้ว่าเป็น AS03
                                            formattedAuctionData[
                                                'quotation_type_code'] = 'AS03';
                                            formattedAuctionData['type_code'] =
                                                'AS03';

                                            // นำทางไปยัง QuantityReductionAuctionsPage
                                            Navigator.push(
                                              context,
                                              MaterialPageRoute(
                                                builder: (context) =>
                                                    QuantityReductionAuctionsPage(),
                                              ),
                                            );
                                          } else {
                                            // Fallback: ใช้ข้อมูลเดิมและเพิ่ม type_code
                                            final fallbackData =
                                                Map<String, dynamic>.from(
                                                    auction);
                                            fallbackData[
                                                'quotation_type_code'] = 'AS03';
                                            fallbackData['type_code'] = 'AS03';

                                            Navigator.push(
                                              context,
                                              MaterialPageRoute(
                                                builder: (context) =>
                                                    QuantityReductionAuctionsPage(),
                                              ),
                                            );
                                          }
                                        } else {
                                          // สำหรับ auction ปกติ ใช้ logic เดิม
                                          final productService = ProductService(
                                              baseUrl: Config.apiUrlAuction);
                                          final quotationId = auction[
                                                  'quotation_more_information_id'] ??
                                              auction['id'];
                                          // ดึงข้อมูลล่าสุดจาก API (เหมือนหน้า home)
                                          final auctionData =
                                              await productService
                                                  .getAuctionProductById(
                                                      quotationId.toString());
                                          if (!context.mounted) return;
                                          // แปลงข้อมูลให้อยู่ในรูปแบบเดียวกับหน้า home
                                          final formattedAuctionData =
                                              productService.convertToAppFormat(
                                                  auctionData ?? {});
                                          Navigator.push(
                                            context,
                                            MaterialPageRoute(
                                              builder: (context) =>
                                                  AuctionDetailViewPage(
                                                      auctionData:
                                                          formattedAuctionData),
                                            ),
                                          );
                                        }
                                      },
                                      getStatusColor: _getStatusColor,
                                      getStatusText: _getStatusText,
                                      small: true,
                                    );
                                  }
                                  final userId =
                                      snapshot.data!.getString('id') ?? '';
                                  return FutureBuilder<List<dynamic>>(
                                    future:
                                        UserBidHistoryService.getUserBidRanking(
                                            auction['id'].toString()),
                                    builder: (context, rankSnapshot) {
                                      if (rankSnapshot.connectionState ==
                                          ConnectionState.waiting) {
                                        auction['myBidRank'] = '-';
                                      } else if (rankSnapshot.hasData) {
                                        final userRanks = rankSnapshot.data!
                                            .where((e) =>
                                                e['bidder_id'].toString() ==
                                                userId.toString())
                                            .toList();
                                        if (userRanks.isNotEmpty) {
                                          final latest = userRanks.first;
                                          auction['myBidRank'] =
                                              latest['rank']?.toString() ?? '-';
                                        } else {
                                          auction['myBidRank'] = '-';
                                        }
                                      } else {
                                        auction['myBidRank'] = '-';
                                      }
                                      return widgets.ActiveBidCard(
                                        auction: auction,
                                        onTap: () async {
                                          // ตรวจสอบ type ของ auction
                                          final typeCode =
                                              auction['quotation_type_code'] ??
                                                  auction['type_code'];
                                          final quantityRequested =
                                              auction['quantity_requested'] ??
                                                  0;
                                          final auctionType =
                                              auction['auction_type'] ?? '';
                                          final quantityDiscountEnabled = auction[
                                                  'quantity_discount_enabled'] ??
                                              '';

                                          // เช็คว่าเป็น AS03 หรือไม่ (ใช้ข้อมูลจาก API)
                                          final isAS03 = typeCode == 'AS03' ||
                                              auctionType ==
                                                  'quantity_discount' ||
                                              (quantityDiscountEnabled == 't' &&
                                                  quantityRequested > 0);

                                          if (isAS03) {
                                            // สำหรับ AS03 ไปหน้า quantity reduction
                                            final productService =
                                                ProductService(
                                                    baseUrl:
                                                        Config.apiUrlAuction);
                                            final quotationId = auction[
                                                    'quotation_more_information_id'] ??
                                                auction['id'];

                                            // ดึงข้อมูลจาก getAllQuotations() เหมือนหน้า home
                                            final allQuotations =
                                                await productService
                                                    .getAllQuotations();
                                            if (!context.mounted) return;

                                            // หา quotation ที่ตรงกับ ID
                                            final matchingQuotation =
                                                allQuotations?.firstWhere(
                                              (q) =>
                                                  q['quotation_more_information_id']
                                                      ?.toString() ==
                                                  quotationId.toString(),
                                              orElse: () => <String, dynamic>{},
                                            );

                                            if (matchingQuotation != null &&
                                                matchingQuotation.isNotEmpty) {
                                              // ใช้ข้อมูลจาก getAllQuotations() และเพิ่ม type_code
                                              final formattedAuctionData =
                                                  productService
                                                      .convertToAppFormat(
                                                          matchingQuotation);
                                              // เพิ่ม type_code เพื่อให้หน้า quantity reduction รู้ว่าเป็น AS03
                                              formattedAuctionData[
                                                      'quotation_type_code'] =
                                                  'AS03';
                                              formattedAuctionData[
                                                  'type_code'] = 'AS03';

                                              Navigator.push(
                                                context,
                                                MaterialPageRoute(
                                                  builder: (context) =>
                                                      QuantityReductionAuctionsPage(),
                                                ),
                                              );
                                            } else {
                                              // Fallback: ใช้ข้อมูลเดิมและเพิ่ม type_code
                                              final fallbackData =
                                                  Map<String, dynamic>.from(
                                                      auction);
                                              fallbackData[
                                                      'quotation_type_code'] =
                                                  'AS03';
                                              fallbackData['type_code'] =
                                                  'AS03';

                                              Navigator.push(
                                                context,
                                                MaterialPageRoute(
                                                  builder: (context) =>
                                                      QuantityReductionAuctionsPage(),
                                                ),
                                              );
                                            }
                                          } else {
                                            // สำหรับ auction ปกติ ใช้ logic เดิม
                                            // ใช้ ProductService ในการจัดการรูปภาพ
                                            final productService =
                                                ProductService(
                                                    baseUrl:
                                                        Config.apiUrlAuction);

                                            // ดึงข้อมูลจาก getAllQuotations() เหมือนหน้า home
                                            final allQuotations =
                                                await productService
                                                    .getAllQuotations();
                                            if (!context.mounted) return;
                                            final quotationId = auction[
                                                    'quotation_more_information_id'] ??
                                                auction['id'];

                                            // หา quotation ที่ตรงกับ ID
                                            final matchingQuotation =
                                                allQuotations?.firstWhere(
                                              (q) =>
                                                  q['quotation_more_information_id']
                                                      ?.toString() ==
                                                  quotationId.toString(),
                                              orElse: () => <String, dynamic>{},
                                            );

                                            if (matchingQuotation != null &&
                                                matchingQuotation.isNotEmpty) {
                                              // ใช้ข้อมูลจาก getAllQuotations() เหมือนหน้า home
                                              final formattedAuctionData =
                                                  productService
                                                      .convertToAppFormat(
                                                          matchingQuotation);

                                              Navigator.push(
                                                context,
                                                MaterialPageRoute(
                                                  builder: (context) =>
                                                      AuctionDetailViewPage(
                                                          auctionData:
                                                              formattedAuctionData),
                                                ),
                                              );
                                            } else {
                                              // Fallback: ใช้ข้อมูลเดิม
                                              Navigator.push(
                                                context,
                                                MaterialPageRoute(
                                                  builder: (context) =>
                                                      AuctionDetailViewPage(
                                                          auctionData: auction),
                                                ),
                                              );
                                            }
                                          }
                                        },
                                        getStatusColor: _getStatusColor,
                                        getStatusText: _getStatusText,
                                        small: true,
                                      );
                                    },
                                  );
                                },
                              );
                            },
                          ),
                // Won Auctions Tab
                _isLoadingWonAuctions
                    ? Center(child: CircularProgressIndicator())
                    : filteredWonAuctions.isEmpty
                        ? widgets.buildEmptyState(
                            icon: Icons.emoji_events,
                            title: 'ยังไม่มีรายการที่ชนะ',
                            subtitle: 'เข้าร่วมการประมูลเพื่อมีโอกาสชนะ',
                          )
                        : ListView.builder(
                            padding: EdgeInsets.symmetric(horizontal: 8),
                            itemCount: filteredWonAuctions.length,
                            itemBuilder: (context, index) {
                              return widgets.buildWonAuctionCard(
                                  context,
                                  filteredWonAuctions[index].toMap(),
                                  _hasWinnerInfo,
                                  _loadProfileAndShowDialog);
                            },
                          ),
              ],
            ),
          ),
        ],
      );

    if (widget.embedded) {
      return body;
    }

    return Scaffold(
      backgroundColor: context.bp.bg,
      appBar: AppBar(
        title: Text(
          'รายการประมูลของฉัน',
          style: TextStyle(
            color: context.bp.onHeader,
            fontSize: 20,
          ),
        ),
        elevation: 0,
        shadowColor: Colors.transparent,
        leading: const BackButton(),
        actions: [
          IconButton(
            icon: Icon(Icons.refresh, color: context.bp.onHeader, size: 20),
            onPressed: () {
              _loadUserBidHistory();
              _loadUserWonAuctions();
            },
          ),
        ],
      ),
      body: body,
    );
  }

}
