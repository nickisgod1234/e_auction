import 'package:e_auction/views/first_page/notification_page/notification_bell.dart';
import 'package:e_auction/models/auction.dart';
import 'package:e_auction/theme/bid_palette.dart';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:e_auction/views/first_page/widget_home_cm/current_auction_card.dart';
// import 'package:e_auction/views/first_page/widget_home_cm/completed_auction_card.dart';
import 'package:e_auction/views/first_page/widget_home_cm/bottom_navigation_bar.dart';
import 'package:e_auction/views/first_page/setting_page/setting_page.dart';
import 'package:e_auction/theme/app_theme.dart';
import 'package:e_auction/views/first_page/widget_home_cm/marquee_runner.dart';

import 'package:e_auction/views/first_page/request_otp_page/pin_login_page.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:e_auction/services/product_service.dart';
import 'package:e_auction/services/consent_service.dart';
import 'package:e_auction/core/cm_api.dart';
import 'package:e_auction/core/legal_links.dart';
import 'package:e_auction/views/config/config_prod.dart';
import 'package:e_auction/services/notification_permission.dart';
import 'package:e_auction/views/first_page/widget_home_cm/notification_prompt.dart';
import 'package:e_auction/views/first_page/coupon_page/my_coupons_page.dart';
import 'package:e_auction/views/first_page/my_products_page/my_products_page.dart';
import 'package:e_auction/views/first_page/add_auction_page/add_auction_page.dart';
import 'package:e_auction/views/first_page/service_page/service_products_page.dart';
import 'package:e_auction/views/first_page/chat_page/chat_page.dart';
import 'package:e_auction/views/first_page/admin_dashboard/admin_dashboard.dart';
import 'package:e_auction/utils/user_data_manager.dart';
import 'package:e_auction/services/coupon_service.dart';

part 'home/contact_dialog.dart';
part 'home/feed_parts.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  int _selectedIndex = 0;
  bool _isSearching = false;
  final TextEditingController _searchController = TextEditingController();
  String _searchQuery = '';
  bool _pdpaDialogShown = false;

  // ProductService instance
  late ProductService _productService;

  // Data lists
  List<Auction> _currentAuctions = [];
  List<Auction> _upcomingAuctions = [];
  bool _isLoadingCurrent = true;
  bool _isLoadingUpcoming = true;
  int _feedIndex = 0;
  String? _errorMessage;
  
  /// จำนวนคูปองที่ใช้ได้ (ตัวเลขบนไอคอนคูปอง · ทาง cm-api เท่านั้น ทางเดิมไม่มีระบบคูปอง)
  int _activeCouponCount = 0;

  /// ให้ส่วนที่แยกไป part file (extension) สั่งวาดใหม่ได้ (setState ใช้ได้เฉพาะในคลาส)
  void _update(VoidCallback fn) => setState(fn);

  @override
  void initState() {
    super.initState();
    _productService = ProductService(baseUrl: Config.apiUrlAuction);
    _startupPrompts();
    _loadAuctionData();
    _loadCouponCount();
  }

  /// ตัวเลขบนไอคอนคูปอง · ทางเดิมไม่เรียกอะไร · โหลดไม่ได้เป็น 0 ไม่รบกวนหน้าแรก
  Future<void> _loadCouponCount() async {
    if (!CmApi.enabled) return;
    final count = await CouponService.activeCount();
    if (mounted) setState(() => _activeCouponCount = count);
  }

  Future<void> _openCoupons() async {
    await Navigator.push(context, MaterialPageRoute(builder: (_) => const MyCouponsPage()));
    _loadCouponCount();
  }

  /// โหลดรายการประมูลครั้งเดียวแล้วแยกแท็บ (เดิมแต่ละแท็บโหลดรายการก้อนใหญ่เองรวม 2 รอบ)
  Future<void> _loadAuctionData() async {
    setState(() {
      _isLoadingCurrent = true;
      _isLoadingUpcoming = true;
      _errorMessage = null;
    });
    final feed = await _productService.getAuctionFeed();
    if (!mounted) return;
    setState(() {
      _currentAuctions = (feed?.current ?? []).map(_productService.toAuction).toList();
      _upcomingAuctions = (feed?.upcoming ?? []).map(_productService.toAuction).toList();
      _errorMessage = feed == null ? 'ไม่สามารถโหลดข้อมูลการประมูลปัจจุบันได้' : null;
      _isLoadingCurrent = false;
      _isLoadingUpcoming = false;
    });
  }

  Future<void> _refreshData() async {
    await _loadAuctionData();
  }

  /// ป๊อปอัปตอนเข้าหน้าแรก เรียงทีละอัน: PDPA ก่อน แล้วค่อยถามเรื่องแจ้งเตือน (ข้อ N1)
  Future<void> _startupPrompts() async {
    await _checkAndShowPdpaDialog();
    if (!mounted) return;
    await maybeAskNotification(context, AskMoment.afterLogin);
  }

  Future<void> _checkAndShowPdpaDialog() async {
    if (_pdpaDialogShown) return;
    if (!CmApi.enabled) {
      // ทางเดิม: บัญชีทดสอบของ Apple ไม่ต้องเห็น PDPA (ทาง cm-api ให้เซิร์ฟเวอร์ตัดสิน)
      final prefs = await SharedPreferences.getInstance();
      final userId = prefs.getString('id') ?? '';
      final phoneNumber = prefs.getString('phone') ?? '';
      if (userId == 'APPLE_TEST_ID' || phoneNumber == '0001112345') return;
    }
    if (!await const ConsentService().needsConsent()) return;

    _pdpaDialogShown = true;
    // รอหน้าแรกวาดเสร็จก่อน แล้วรอจนผู้ใช้ปิด dialog
    await WidgetsBinding.instance.endOfFrame;
    if (!mounted) return;
    await _showPdpaDialog();
  }

  Future<void> _showPdpaDialog() async {
    await showDialog(
      context: context,
      barrierDismissible: false,
      builder: (dialogContext) {
        return AlertDialog(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
          title: Row(
            children: [
              Icon(Icons.privacy_tip, color: context.bp.text, size: 28),
              SizedBox(width: 8),
              Expanded(
                child: Text(
                  'นโยบายความเป็นส่วนตัว (PDPA)',
                  style: TextStyle(fontWeight: FontWeight.bold, fontSize: 18, color: context.bp.text),
                ),
              ),
            ],
          ),
          // ทาง cm-api: แสดงข้อความสรุปของรุ่นที่ต้องยอมรับใหม่ (เช่น ข้อตกลงรุ่น 1.1 เรื่องรับข่าวสาร) ต่อท้าย
          content: SingleChildScrollView(
            child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
              const Text(
                  'บริษัทฯ จะเก็บรวบรวม ใช้ และเปิดเผยข้อมูลส่วนบุคคลของท่านเพื่อวัตถุประสงค์ในการให้บริการตามที่ท่านร้องขอ โดยท่านสามารถศึกษารายละเอียดเพิ่มเติมได้ในนโยบายความเป็นส่วนตัวของบริษัทฯ'),
              for (final (i, summary) in ConsentService.pendingSummaries.indexed) ...[
                const SizedBox(height: 12),
                Text(summary, key: ValueKey('pdpa_summary_$i'), style: TextStyle(color: context.bp.text)),
              ],
              const SizedBox(height: 12),
              // อ่านฉบับเต็ม (เปิดหน้าเว็บของ cm-api · ที่อยู่จากเซิร์ฟเวอร์ก่อน ไม่มีใช้ค่าเริ่มต้น)
              Text('อ่านฉบับเต็ม', style: TextStyle(fontWeight: FontWeight.bold, color: context.bp.text)),
              TextButton.icon(
                key: const ValueKey('pdpa_read_privacy'),
                onPressed: () => LegalLinks.open(dialogContext, LegalLinks.privacy),
                icon: const Icon(Icons.open_in_new, size: 18),
                label: const Text('นโยบายความเป็นส่วนตัว'),
              ),
              TextButton.icon(
                key: const ValueKey('pdpa_read_terms'),
                onPressed: () => LegalLinks.open(dialogContext, LegalLinks.terms),
                icon: const Icon(Icons.open_in_new, size: 18),
                label: const Text('ข้อตกลงการใช้งาน'),
              ),
            ]),
          ),
          actions: [
            TextButton(
              onPressed: () async {
                // ไม่ยอมรับ = ออกจากระบบจริง (เดิมลบแค่บางค่า เปิดแอปใหม่ก็เข้าได้เอง)
                await const ConsentService().decline();
                if (!mounted) return;
                Navigator.of(context).pushAndRemoveUntil(
                  MaterialPageRoute(builder: (context) => loginEntryPage()),
                  (Route<dynamic> route) => false,
                );
              },
              child: const Text('ไม่ยอมรับ', style: TextStyle(color: Colors.red)),
            ),
            ElevatedButton(
              onPressed: () async {
                Navigator.of(dialogContext).pop();
                await const ConsentService().accept();
              },
              child: const Text('ยอมรับ'),
            ),
          ],
        );
      },
    );
  }

  List<Auction> _getFilteredAuctions(List<Auction> auctions) {
    final query = _searchQuery.toLowerCase();
    return auctions.where((auction) {
      if (query.isNotEmpty && !auction.title.toLowerCase().contains(query)) return false;
      // AS03 หมดเวลาก่อนจองครบจำนวน = ซ่อน (ครบแล้วยังแสดง หน้า detail บอกว่าสิ้นสุด)
      if (auction.type == AuctionType.quantity && auction.hasEndedAt() && !auction.isQuantityFull) return false;
      return true;
    }).toList();
  }

  /// ลำดับเมนูบนแถบล่าง (ตรงกับ CustomBottomNavigationBar)
  static const int _homeTab = 0;
  static const int _addTab = 1;
  static const int _serviceTab = 2;
  static const int _myProductsTab = 3;
  static const int _chatTab = 4;
  static const int _settingsTab = 5;

  /// แท็บแชทของแอดมินเป็นแดชบอร์ดแอดมิน (อ่านตอนแตะ หลังแถบล่างถามสิทธิ์จากเซิร์ฟเวอร์แล้ว)
  bool _chatAsAdmin = false;

  /// เลขรอบของแท็บ "ของฉัน" และ "แชท" เปลี่ยนทุกครั้งที่เลือกแท็บ → สร้างหน้าใหม่ = โหลดรายการ/ห้องล่าสุดทุกครั้ง
  /// (เดิมกลับมาแท็บของฉันหลังลงขายแล้วไม่เห็นสินค้าใหม่)
  int _myProductsRound = 0;
  int _chatRound = 0;

  /// ฟอร์มลงขายสร้างครั้งแรกที่แตะแล้วเก็บไว้ (ซ่อนตอนอยู่แท็บอื่น) สลับแท็บไปมาแล้วข้อมูลที่กรอกยังอยู่
  bool _addTabOpened = false;

  final GlobalKey<ServiceProductsPageState> _serviceKey = GlobalKey<ServiceProductsPageState>();

  /// ทุกเมนูบนแถบล่างเป็นแท็บในหน้าเดียวกัน แตะแล้วเนื้อหาเปลี่ยน แถบล่างอยู่ตลอด ไม่เปิดหน้าใหม่
  /// (เดิม ลงขาย/บริการ/แชท/ตั้งค่า เปิดหน้าใหม่ แถบล่างหาย · รายงานไล่ใช้แอป)
  Future<void> _onItemTapped(int index) async {
    if (index == _chatTab) {
      final asAdmin = await UserDataManager.isAdmin();
      if (!mounted) return;
      _chatAsAdmin = asAdmin;
    }
    setState(() {
      if (index == _homeTab) {
        // แตะหน้าแรก = ล้างการค้นหา
        _searchQuery = '';
        _searchController.clear();
        _isSearching = false;
      }
      if (index == _addTab) _addTabOpened = true;
      if (index == _myProductsTab) _myProductsRound++;
      if (index == _chatTab) _chatRound++;
      _selectedIndex = index;
    });
  }

  /// ลงขายสำเร็จ → ไปแท็บ "ของฉัน" (โหลดรายการใหม่) ให้เห็นสินค้าที่เพิ่งลงซึ่งรออนุมัติ
  void _afterAddAuction() => _onItemTapped(_myProductsTab);

  /// ปุ่มย้อนกลับของ Android ตอนอยู่แท็บอื่น: หน้าบริการในหน้าหมวดกลับหน้ารวมก่อน ที่เหลือกลับแท็บหน้าแรก (ไม่ปิดแอป)
  void _onSystemBack() {
    if (_selectedIndex == _serviceTab && (_serviceKey.currentState?.handleBack() ?? false)) return;
    _onItemTapped(_homeTab);
  }

  /// เนื้อหาของแท็บที่เลือก (ยกเว้นหน้าแรกและลงขาย ซึ่งสร้างใน build)
  Widget _tabPage(int index) {
    switch (index) {
      case _serviceTab:
        return ServiceProductsPage(key: _serviceKey, embedded: true);
      case _myProductsTab:
        return MyProductsPage(key: ValueKey('my-products-$_myProductsRound'), embedded: true);
      case _chatTab:
        return _chatAsAdmin
            ? AdminDashboard(key: ValueKey('admin-$_chatRound'), embedded: true)
            : ChatPage(key: ValueKey('chat-$_chatRound'), embedded: true);
      case _settingsTab:
        return const SettingPage(embedded: true);
      default:
        return const SizedBox.shrink();
    }
  }

  void _toggleSearch() {
    setState(() {
      _isSearching = !_isSearching;
      if (!_isSearching) {
        _searchController.clear();
        _searchQuery = '';
      }
    });
  }

  void _handleSearch(String value) {
    setState(() {
      _searchQuery = value;
    });
  }

  @override
  Widget build(BuildContext context) {
    final filteredCurrentAuctions = _getFilteredAuctions(_currentAuctions);
    final filteredUpcomingAuctions = _getFilteredAuctions(_upcomingAuctions);
    
 

    final onHome = _selectedIndex == _homeTab;

    // ปุ่มย้อนกลับของ Android ตอนอยู่แท็บอื่นกลับแท็บหน้าแรก ไม่ปิดแอป
    return PopScope(
      canPop: onHome,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && !onHome) _onSystemBack();
      },
      child: Scaffold(
      // แท็บอื่นมีแถบหัวของตัวเอง
      appBar: !onHome ? null : AppBar(
        elevation: 0,
        title: _isSearching
            ? _buildSearchField()
            : Text(
                AppTheme.appTitle,
                style: TextStyle(
                  fontSize: 24,
                  fontWeight: FontWeight.bold,
                  color: context.bp.onHeader,
                ),
              ),
        actions: [
          // กระดิ่งกล่องแจ้งเตือนพร้อมตัวเลขที่ยังไม่อ่าน (ทาง cm-api เท่านั้น · ทางเดิมไม่มีระบบนี้)
          if (CmApi.enabled && !_isSearching) const NotificationBell(),
          // ไอคอนคูปองพร้อมตัวเลขที่ใช้ได้ (ข้อ T6 · ทาง cm-api เท่านั้น · ทางเดิมไม่มีระบบคูปองจึงไม่แสดง)
          // ตอนค้นหาซ่อนปุ่มอื่นเหลือแค่ปุ่มปิด ให้ช่องพิมพ์กว้างเต็มแถบหัว
          if (CmApi.enabled && !_isSearching)
            Stack(
              alignment: Alignment.center,
              children: [
                IconButton(
                  icon: Icon(Icons.local_offer, color: context.bp.onHeader),
                  onPressed: _openCoupons,
                  tooltip: 'คูปองของฉัน',
                ),
                if (_activeCouponCount > 0)
                  Positioned(
                    right: 6,
                    top: 6,
                    child: IgnorePointer(
                      child: Container(
                        key: const ValueKey('coupon-badge'),
                        padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
                        decoration: BoxDecoration(color: context.bp.accent, borderRadius: BorderRadius.circular(10)),
                        constraints: const BoxConstraints(minWidth: 18, minHeight: 18),
                        child: Text(
                          _activeCouponCount > 99 ? '99+' : '$_activeCouponCount',
                          style: TextStyle(
                            color: ThemeData.estimateBrightnessForColor(context.bp.accent) == Brightness.dark ? Colors.white : Colors.black,
                            fontSize: 10,
                            fontWeight: FontWeight.bold,
                          ),
                          textAlign: TextAlign.center,
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          // ให้คะแนนแอป (Android) ปุ่มวงกลมแบบเดียวกับปุ่มติดต่อเจ้าหน้าที่ สีตามธีม · ซ่อนตอนค้นหาให้ช่องพิมพ์กว้างพอ (รายงานไล่ใช้แอปข้อ 3)
          if (Platform.isAndroid && !_isSearching)
            IconButton(
              onPressed: _openPlayStore,
              tooltip: 'ให้คะแนนแอพนี้',
              icon: Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: context.bp.onHeader.withValues(alpha: .12),
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Icon(Icons.star_outline_rounded, color: context.bp.onHeader, size: 20),
              ),
            ),
          if (!_isSearching)
          IconButton(
            onPressed: () {
              _showStaffContactDialog(context);
            },
            icon: Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: context.bp.onHeader.withValues(alpha: .12),
                borderRadius: BorderRadius.circular(20),
              ),
              child: Icon(
                Icons.headset_mic,
                color: context.bp.onHeader,
                size: 20,
              ),
            ),
            tooltip: 'ติดต่อเจ้าหน้าที่',
          ),
          IconButton(
            icon: Icon(
              _isSearching ? Icons.close : Icons.search,
              color: context.bp.onHeader,
            ),
            onPressed: _toggleSearch,
          ),
        ],
      ),
      // หน้าแรกให้รายการเลื่อนลอดใต้แถบล่าง · แท็บอื่น (ฟอร์มลงขาย ช่องพิมพ์แชท) วางเนื้อหาเหนือแถบล่าง
      // ตอนคีย์บอร์ดขึ้น เนื้อหาหดเหลือเหนือคีย์บอร์ด แถบล่างอยู่ใต้คีย์บอร์ด จึงไม่บังช่องกรอก/ปุ่มส่ง
      extendBody: onHome,
      body: Stack(
        fit: StackFit.expand,
        children: [
          // ฟอร์มลงขายเก็บไว้ตลอด (Offstage = ไม่วาด ไม่รับการแตะ ไม่นับในการค้นหาของ test) ข้อมูลที่กรอกไม่หาย
          if (_addTabOpened)
            Offstage(
              offstage: _selectedIndex != _addTab,
              child: TickerMode(
                enabled: _selectedIndex == _addTab,
                child: AddAuctionPage(embedded: true, onSubmitted: _afterAddAuction),
              ),
            ),
          if (!onHome && _selectedIndex != _addTab) _tabPage(_selectedIndex),
          if (onHome) RefreshIndicator(
        onRefresh: _refreshData,
        child: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // แจ้งเตือนถูกปิด พร้อมปุ่มไป Settings (ข้อ N1)
              const NotificationOffBanner(),
              // Disclaimer Banner
              Container(
                width: double.infinity,
                color: context.bp.surface,
                height: 36,
                child: Row(
                  children: [
                    SizedBox(width: 8),
                    Icon(Icons.info_outline, color: context.bp.text, size: 20),
                    SizedBox(width: 8),
                    Expanded(
                      child: MarqueeRunner(
                        child: Text(
                          '• บริษัทฯ ขอสงวนสิทธิ์ในการยกเลิกหรือเลื่อนการประมูลโดยไม่ต้องแจ้งเหตุผล   '
                          '• คำตัดสินของคณะกรรมการหรือผู้แทนบริษัทฯ ถือเป็นที่สิ้นสุด   '
                          '• บริษัทฯ ไม่รับผิดชอบต่อความเสียหายหรือข้อพิพาทที่อาจเกิดขึ้นหลังจากการส่งมอบสินค้า',
                          style: TextStyle(
                              color: context.bp.muted,
                              fontWeight: FontWeight.w600,
                              fontSize: 14),
                          maxLines: 1,
                          overflow: TextOverflow.visible,
                        ),
                        millisecondsPerPixel: 20,
                        pauseDuration: Duration(seconds: 1),
                      ),
                    ),
                    SizedBox(width: 8),
                  ],
                ),
              ),
              // Show search results message when searching
              if (_searchQuery.isNotEmpty)
                Padding(
                  padding: EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                  child: Text(
                    'ผลการค้นหาสำหรับ "$_searchQuery"',
                    style: TextStyle(
                      fontSize: 16,
                      color: context.bp.muted,
                      fontStyle: FontStyle.italic,
                    ),
                  ),
                ),

              Padding(
                padding: const EdgeInsets.fromLTRB(12, 8, 12, 4),
                child: Row(
                  children: [
                    _buildFeedTab(0, 'กำลังประมูล'),
                    _buildFeedTab(1, 'กำลังจะมาถึง'),
                  ],
                ),
              ),
              _feedLoading()
                  ? const Padding(
                      padding: EdgeInsets.symmetric(vertical: 48),
                      child: Center(child: CircularProgressIndicator()),
                    )
                  : _feedIndex == 0 && _errorMessage != null
                      ? _buildErrorCard(_errorMessage!)
                      : _feedItems(filteredCurrentAuctions, filteredUpcomingAuctions)
                              .isEmpty
                          ? _buildEmptyCard(
                              // ค้นหาแล้วไม่เจอ บอกตรงๆ (เดิมขึ้นว่าไม่มีรายการประมูล · รายงานไล่ใช้แอปข้อ 9)
                              _searchQuery.trim().isNotEmpty
                                  ? 'ไม่พบผลการค้นหา "${_searchQuery.trim()}"\nลองค้นด้วยคำอื่น หรือดูอีกแท็บ'
                                  : _feedIndex == 0
                                      ? 'ไม่มีรายการประมูลปัจจุบัน'
                                      : 'ไม่มีรายการประมูลที่กำลังจะมาถึง',
                              icon: _searchQuery.trim().isNotEmpty ? Icons.search_off : Icons.inbox_outlined,
                            )
                          : GridView.builder(
                              shrinkWrap: true,
                              physics: const NeverScrollableScrollPhysics(),
                              padding: const EdgeInsets.fromLTRB(8, 8, 8, 8),
                              gridDelegate:
                                  const SliverGridDelegateWithFixedCrossAxisCount(
                                crossAxisCount: 2,
                                mainAxisSpacing: 8,
                                crossAxisSpacing: 8,
                                childAspectRatio: 0.62,
                              ),
                              itemCount: _feedItems(
                                filteredCurrentAuctions,
                                filteredUpcomingAuctions,
                              ).length,
                              itemBuilder: (context, index) {
                                final items = _feedItems(
                                  filteredCurrentAuctions,
                                  filteredUpcomingAuctions,
                                );
                                return CurrentAuctionCard(auction: items[index]);
                              },
                            ),
              const SizedBox(height: 96),
            ],
          ),
        ),
      ),
        ],
      ),
      bottomNavigationBar: CustomBottomNavigationBar(
        currentIndex: _selectedIndex,
        onItemTapped: _onItemTapped,
      ),
    ),
    );
  }
}
