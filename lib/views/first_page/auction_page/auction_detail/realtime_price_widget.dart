// ราคาปัจจุบัน + เวลาที่เหลือ + ประวัติเสนอราคาของหน้ารายละเอียดประมูล · แยกจากหน้าหลักใน L2
// ทาง cm-api: ถามสถานะย่อ (state + ETag) ทุก 3 วิเมื่อใกล้ปิด/มีคนเพิ่งเสนอ นอกนั้น 10 วิ ดึงเต็มเฉพาะเมื่อ version เปลี่ยน (F1)
// ทางเดิม: ดึงรายละเอียดเต็มทุก 3 วิแบบเดิม
part of '../auction_detail_view_page.dart';

class RealtimeAuctionPriceWidget extends StatefulWidget {
  final String quotationId;
  final String baseUrl;
  final String? auctionTitle;

  const RealtimeAuctionPriceWidget({
    Key? key,
    required this.quotationId,
    required this.baseUrl,
    this.auctionTitle,
  }) : super(key: key);

  @override
  _RealtimeAuctionPriceWidgetState createState() =>
      _RealtimeAuctionPriceWidgetState();
}

class _RealtimeAuctionPriceWidgetState
    extends State<RealtimeAuctionPriceWidget> with WidgetsBindingObserver {
  Timer? _timer;
  Map<String, dynamic>? _auctionData;
  bool isLoading = true;
  final FlutterLocalNotificationsPlugin _notificationsPlugin =
      FlutterLocalNotificationsPlugin();
  bool _notificationsInitialized = false;
  String? _currentUserId;
  String? _currentUserPhone;
  String? _lastProcessedBidKey;
  bool _hasSeededBidHistory = false;

  /// เวลาที่ดึงราคาสำเร็จล่าสุด (แสดงเป็น อัปเดตล่าสุด)
  DateTime? _lastFetched;

  /// ทาง cm-api: ตัวกำหนดจังหวะ (ปรับช่วง · หยุดเมื่ออยู่เบื้องหลังหรือมีหน้าอื่นทับ · push ปลุกให้ดึงทันที)
  RefreshPolicy? _refresh;

  /// ทาง cm-api: ถามสถานะย่อแล้วบอกว่าต้องดึงเต็มไหม
  late final AuctionStateWatch _watch = AuctionStateWatch(widget.quotationId);

  /// ทาง cm-api: นับถอยหลังบนจอทุกวินาที (ไม่ยิงเซิร์ฟเวอร์ · เดิมจอขยับตามรอบดึงทุก 3 วิ)
  Timer? _clock;

  @override
  void initState() {
    super.initState();
    _initializeNotifications();
    WidgetsBinding.instance.addObserver(this);
    _loadCurrentUser();
    if (CmApi.enabled) {
      _refresh = RefreshPolicy(
        onRefresh: _syncState,
        interval: _nextInterval,
        isActive: () => mounted && (ModalRoute.of(context)?.isCurrent ?? true),
        pushes: PushNotificationService.messages,
        // มีคนเสนอสูงกว่าเรา / ปิดประมูล: ดึงทันที
        pushTypes: const {'outbid', 'auction_closed'},
        pushFilter: (data) => data['auction_id'] == widget.quotationId,
      )..start(immediate: true);
      _startClock();
    } else {
      _loadAuctionData();
      _startTimer();
    }
  }

  bool _loading = false;

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _timer?.cancel();
    _refresh?.dispose();
    _clock?.cancel();
    super.dispose();
  }

  /// แอปอยู่เบื้องหลัง: หยุดดึง · กลับมา: ดึงทันทีแล้วเริ่มใหม่ (ทาง cm-api RefreshPolicy ทำให้ เหลือแค่นาฬิกาบนจอ)
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (_refresh != null) {
      if (state == AppLifecycleState.resumed) {
        _startClock();
      } else if (state == AppLifecycleState.paused) {
        _clock?.cancel();
      }
      return;
    }
    if (state == AppLifecycleState.resumed) {
      _loadAuctionData();
      if (_timer == null || !_timer!.isActive) _startTimer();
    } else if (state == AppLifecycleState.paused) {
      _timer?.cancel();
    }
  }

  void _startClock() {
    _clock?.cancel();
    var shown = _remainingText;
    _clock = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!mounted || _auctionData == null) return;
      final text = _remainingText;
      if (text == shown) return;
      shown = text;
      setState(() {});
    });
  }

  /// ปิดประมูลแล้ว (สถานะย่อหรือเวลาเซิร์ฟเวอร์)
  bool get _ended =>
      _watch.closed || (_auctionData != null && BidService.timeBlock(_auctionData!) == BidBlock.ended);

  /// ช่วงถามรอบถัดไป: ปิดแล้วหยุด · ใกล้ปิด/มีคนเพิ่งเสนอ 3 วิ · นอกนั้น 10 วิ
  Duration? _nextInterval() {
    if (_ended) return null;
    final end = _watch.last?.endsAt ??
        DateTime.tryParse(_auctionData?['auction_end_date']?.toString() ?? '');
    return AuctionStateWatch.interval(endsAt: end, lastBidAt: _lastBidAt);
  }

  /// เวลาเสนอราคาล่าสุด: ที่เห็นระหว่างเปิดหน้า หรือจากประวัติ (เอาที่ใหม่กว่า)
  DateTime? get _lastBidAt {
    final history = _auctionData?['bid_history'];
    final fromHistory = history is List && history.isNotEmpty && history.last is Map
        ? DateTime.tryParse('${(history.last as Map)['bid_time'] ?? ''}')
        : null;
    final seen = _watch.lastBidSeenAt;
    if (fromHistory == null) return seen;
    if (seen == null) return fromHistory;
    return seen.isAfter(fromHistory) ? seen : fromHistory;
  }

  /// ทาง cm-api: ถามสถานะย่อ (ไม่เปลี่ยน = 304 ไม่มีเนื้อหา) ดึงรายละเอียด + ประวัติเต็มเฉพาะเมื่อ version เปลี่ยน
  Future<void> _syncState(RefreshReason reason) async {
    final changed = await _watch.check();
    if (!mounted) return;
    if (changed || _auctionData == null) {
      // ดึงเต็มไม่สำเร็จ: ลืม ETag ที่เพิ่งจด ให้รอบหน้าดึงเต็มอีก (ไม่งั้นได้ 304 แล้วราคาบนจอค้าง)
      if (!await _loadAuctionData()) _watch.reset();
    } else {
      setState(() => _lastFetched = DateTime.now()); // ยืนยันแล้วว่าข้อมูลบนจอยังล่าสุด
    }
  }

  void _startTimer() {
    _timer?.cancel();
    _timer = Timer.periodic(Duration(seconds: 3), (timer) {
      _loadAuctionData();
    });
  }

  // main.dart initialize plugin ไว้แล้ว ห้าม initialize ซ้ำ
  // เพราะจะล้างตัวรับการแตะแจ้งเตือนที่ main ตั้งไว้ (เดิมแค่เปิดหน้านี้ การแตะแจ้งเตือนก็ไม่ไปไหน)
  Future<void> _initializeNotifications() async {
    _notificationsInitialized = true;
  }

  Future<void> _loadCurrentUser() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      _currentUserId = prefs.getString('id');
      _currentUserPhone = prefs.getString('phone_number');
      AppLog.d('🔔 BID_SUCCESS: Loaded current user info (id=$_currentUserId, phone=$_currentUserPhone)');
    } catch (e) {
      AppLog.w('❌ BID_SUCCESS: Failed to load current user info: $e');
    }
  }

  Future<void> _ensureNotificationSetup() async {
    if (!_notificationsInitialized) {
      await _initializeNotifications();
    }

    if ((_currentUserId == null || _currentUserId!.isEmpty) &&
        (_currentUserPhone == null || _currentUserPhone!.isEmpty)) {
      await _loadCurrentUser();
    }
  }

  String _buildBidKey(Map<String, dynamic> bid) {
    final bidId = bid['bid_id']?.toString();
    if (bidId != null && bidId.isNotEmpty) return bidId;

    final bidTime = bid['bid_time']?.toString() ?? '';
    final bidAmount = bid['bid_amount']?.toString() ?? '';
    final bidder =
        bid['bidder_id']?.toString() ?? bid['bidder_name']?.toString() ?? '';
    return '$bidTime|$bidAmount|$bidder';
  }

  bool _isBidFromCurrentUser(Map<String, dynamic> bid) {
    final bidderId = bid['bidder_id']?.toString();
    final bidderName = bid['bidder_name']?.toString();

    if (bidderId != null &&
        bidderId.isNotEmpty &&
        _currentUserId != null &&
        _currentUserId!.isNotEmpty &&
        bidderId == _currentUserId) {
      return true;
    }

    if (bidderName != null &&
        bidderName.isNotEmpty &&
        _currentUserPhone != null &&
        _currentUserPhone!.isNotEmpty &&
        bidderName == _currentUserPhone) {
      return true;
    }

    return false;
  }

  Future<void> _handleBidNotifications(Map<String, dynamic> data) async {
    try {
      final bidHistory = data['bid_history'];
      if (bidHistory == null || bidHistory is! List || bidHistory.isEmpty) {
        return;
      }

      final latestBidRaw = bidHistory.last;
      if (latestBidRaw is! Map<String, dynamic>) {
        return;
      }

      await _ensureNotificationSetup();

      final bidKey = _buildBidKey(latestBidRaw);

      if (!_hasSeededBidHistory) {
        _lastProcessedBidKey = bidKey;
        _hasSeededBidHistory = true;
        return;
      }

      if (bidKey == _lastProcessedBidKey) {
        return;
      }

      if (_isBidFromCurrentUser(latestBidRaw)) {
        _lastProcessedBidKey = bidKey;
        return;
      }

      if (!_notificationsInitialized) {
        AppLog.d('⚠️ BID_SUCCESS: Notifications not initialized, skipping notification');
        _lastProcessedBidKey = bidKey;
        return;
      }

      final productTitle = (widget.auctionTitle != null &&
              widget.auctionTitle!.isNotEmpty)
          ? widget.auctionTitle!
          : data['short_text']?.toString() ??
              data['title']?.toString() ??
              'การประมูล';
      final latestPrice = Format.formatCurrency(latestBidRaw['bid_amount']);
      final bidderName =
          latestBidRaw['bidder_name']?.toString() ?? 'ผู้ร่วมประมูล';

      try {
        await sendBidSuccessNotification(
          _notificationsPlugin,
          productTitle,
          latestPrice,
          bidderName,
        );
        AppLog.d('🎉 BID_SUCCESS: Notification sent for new bid ($bidKey)');
      } catch (e) {
        AppLog.w('❌ BID_SUCCESS: Error sending bid notification: $e');
      }

      _lastProcessedBidKey = bidKey;
    } catch (e) {
      AppLog.w('❌ BID_SUCCESS: Error handling bid notifications: $e');
    }
  }

  /// ดึงราคาล่าสุดผ่าน BidService (ApiClient ตัวเดียว มีเวลารอ ตรวจใบรับรอง)
  /// เดิมสร้างตัวเชื่อมต่อใหม่ที่ไม่ตรวจใบรับรองทุก 3 วิ ไม่เช็ค mounted และพิมพ์เบอร์ผู้ประมูลทุกคนลง log
  /// คืน true เมื่อได้ข้อมูลล่าสุดมาแสดงแล้ว (false = ซ้อนรอบก่อน / ไม่ได้ข้อมูล / เน็ตหลุด)
  Future<bool> _loadAuctionData() async {
    if (_loading) return false; // รอบก่อนยังไม่เสร็จ ไม่ซ้อนคำขอ
    _loading = true;
    try {
      final data = await const BidService().latest(widget.quotationId);
      if (!mounted) return false;
      if (data != null) await _handleBidNotifications(data);
      if (!mounted) return false;
      setState(() {
        _auctionData = data;
        if (data != null) _lastFetched = DateTime.now();
        isLoading = false;
      });
      // ปิดประมูลแล้ว: ไม่ต้องดึงต่อ (ทาง cm-api รอบถัดไปของ RefreshPolicy คืน null เอง)
      if (data != null && BidService.timeBlock(data) == BidBlock.ended) _timer?.cancel();
      return data != null;
    } on AppError {
      if (mounted) setState(() => isLoading = false);
      return false;
    } finally {
      _loading = false;
    }
  }

  /// เวลาที่เหลือ: ใช้ข้อความจากเซิร์ฟเวอร์ถ้ามี (ERP เดิม) ไม่มีก็คำนวณจากวันเริ่ม/สิ้นสุดด้วยเวลาเซิร์ฟเวอร์
  /// (ทาง cm-api ไม่ส่ง remaining_time · เดิมหน้ารายละเอียดจึงไม่มีนับถอยหลังเลย พบจาก test J1 2 ธ.ค. 2026)
  String get _remainingText {
    final fromServer = _auctionData?['remaining_time']?.toString() ?? '';
    if (fromServer.isNotEmpty) return fromServer;
    final end = DateTime.tryParse(_auctionData?['auction_end_date']?.toString() ?? '')?.toLocal();
    if (end == null) return '';
    final start = DateTime.tryParse(_auctionData?['auction_start_date']?.toString() ?? '')?.toLocal() ?? end;
    return TimeCalculator.calculateTimeRemaining(startDate: start, endDate: end, status: '');
  }

  String _formatTime(String? timestamp) {
    if (timestamp == null) return '-';
    try {
      final dateTime = DateTime.parse(timestamp).toLocal();
      final formattedString = dateTime.toString().substring(0, 19);
      return formattedString;
    } catch (e) {
      return '-';
    }
  }

  String _maskPhoneNumber(String? phoneNumber) {
    if (phoneNumber == null || phoneNumber.isEmpty) return 'ไม่ระบุ';

    // ลบ whitespace และตรวจสอบว่าเป็นตัวเลขทั้งหมดหรือไม่
    final cleaned = phoneNumber.trim();
    
    // ตรวจสอบว่าเป็นตัวเลขทั้งหมดหรือไม่
    if (!RegExp(r'^\d+$').hasMatch(cleaned)) {
      // ถ้าไม่ใช่ตัวเลขทั้งหมด ให้แสดงตามปกติ
      return phoneNumber;
    }
    
    // ลบ 0 นำหน้าทั้งหมดที่เกิน 1 ตัว
    // เช่น "000000805944670" -> "805944670" หรือ "0000008059" -> "8059"
    String normalized = cleaned;
    if (cleaned.startsWith('0')) {
      // นับจำนวน 0 นำหน้า
      int leadingZeros = 0;
      for (int i = 0; i < cleaned.length; i++) {
        if (cleaned[i] == '0') {
          leadingZeros++;
        } else {
          break;
        }
      }
      
      // ถ้ามี 0 นำหน้ามากกว่า 1 ตัว ให้ลบออกเหลือแค่ 1 ตัว
      // แต่ถ้าเป็น 0 ทั้งหมด ให้แสดงตามปกติ
      if (leadingZeros > 1 && leadingZeros < cleaned.length) {
        // ลบ 0 นำหน้าทั้งหมด แล้วเพิ่ม 0 กลับไป 1 ตัว (ถ้าความยาวพอ)
        normalized = cleaned.substring(leadingZeros);
        // ถ้า normalized ยังมี 8-9 หลัก ให้เพิ่ม 0 นำหน้า 1 ตัว
        if (normalized.length >= 8 && normalized.length <= 9) {
          normalized = '0$normalized';
        }
      }
    }
    
    // ตรวจสอบว่าเป็นเบอร์โทรศัพท์ (มีตัวเลข 8-10 หลัก)
    // รองรับเบอร์ 8 หลัก (เช่น 80594467), 9 หลัก (เช่น 805944670), และ 10 หลัก (เช่น 0805944670)
    if (normalized.length >= 8 && normalized.length <= 10) {
      if (normalized.length >= 4) {
        // Mask 4 หลักสุดท้าย
        final prefix = normalized.substring(0, normalized.length - 4);
        // ตรวจสอบว่า prefix ไม่ใช่ 0 ทั้งหมด (กรณีข้อมูลผิดปกติ)
        if (RegExp(r'^0+$').hasMatch(prefix)) {
          // ถ้า prefix เป็น 0 ทั้งหมด อาจเป็นข้อมูลผิดปกติ ให้แสดงตามปกติ
          return phoneNumber;
        }
        return '$prefix****';
      } else {
        return '****';
      }
    }

    // ถ้าไม่ใช่เบอร์โทรศัพท์ ให้แสดงตามปกติ
    return phoneNumber;
  }

  void updateAuctionData(Map<String, dynamic> newData) {
    setState(() {
      _auctionData = newData;
      isLoading = false;
    });
  }

  /// แถวสถิติเล็ก (ไอคอน + ข้อความ) ในกล่องสถิติ
  Widget _statItem(IconData icon, String text) {
    final bp = context.bp;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 16, color: bp.primary),
        const SizedBox(width: 6),
        Flexible(
          child: Text(
            text,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(fontSize: 13, color: bp.muted, fontWeight: FontWeight.w500),
          ),
        ),
      ],
    );
  }

  /// เวลาที่ดึงข้อมูลสำเร็จล่าสุด (ชั่วโมง:นาที:วินาที) · cm-api ไม่ส่ง last_updated จึงใช้เวลาที่แอปดึงได้
  String get _lastUpdatedText {
    final fromServer = DateTime.tryParse(_auctionData?['last_updated']?.toString() ?? '')?.toLocal();
    final t = fromServer ?? _lastFetched;
    if (t == null) return 'กำลังโหลด';
    String two(int n) => n.toString().padLeft(2, '0');
    return '${two(t.hour)}:${two(t.minute)}:${two(t.second)} น.';
  }

  @override
  Widget build(BuildContext context) {
    if (isLoading) {
      return Container(
        padding: EdgeInsets.all(16),
        child: Center(child: CircularProgressIndicator()),
      );
    }

    final bp = context.bp;
    final history = (_auctionData?['bid_history'] is List) ? _auctionData!['bid_history'] as List : const [];

    return Container(
      margin: EdgeInsets.symmetric(horizontal: 16),
      padding: EdgeInsets.all(16),
      decoration: bp.cardDecoration(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: bp.primarySoft,
                  borderRadius: BorderRadius.circular(bp.radiusSmall),
                ),
                child: Icon(Icons.trending_up, color: bp.primary, size: 20),
              ),
              SizedBox(width: 12),
              Expanded(
                child: Text(
                  'ราคาประมูล',
                  style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: bp.text),
                ),
              ),
              // ป้ายบอกว่าราคาในกล่องนี้อัปเดตเองทุก 3 วินาที (เดิมเป็นคำว่า Live / Real-time)
              if (BidService.timeBlock(_auctionData ?? const {}) != BidBlock.ended)
                Container(
                  padding: EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                  decoration: BoxDecoration(
                    color: bp.okBg,
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Container(
                        width: 6,
                        height: 6,
                        decoration: BoxDecoration(color: bp.ok, shape: BoxShape.circle),
                      ),
                      SizedBox(width: 5),
                      Text(
                        'อัปเดตอัตโนมัติ',
                        style: TextStyle(fontSize: 11, color: bp.ok, fontWeight: FontWeight.w600),
                      ),
                    ],
                  ),
                ),
            ],
          ),
          SizedBox(height: 16),
          // สรุปข้อมูลการประมูล
          Container(
            padding: EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: bp.surfaceAlt,
              borderRadius: BorderRadius.circular(bp.radiusSmall),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceAround,
              children: [
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('ราคาปัจจุบัน', style: TextStyle(fontSize: 14, color: bp.muted)),
                    SizedBox(height: 4),
                    Text(
                      Format.formatCurrency(_auctionData?['current_price'] ?? 0),
                      style: TextStyle(fontSize: 24, fontWeight: FontWeight.bold, color: bp.price),
                    ),
                  ],
                ),
                Container(width: 1, height: 40, color: bp.line),
                Column(
                  children: [
                    Text('ราคาเริ่มต้น', style: TextStyle(fontSize: 12, color: bp.muted)),
                    SizedBox(height: 4),
                    Text(
                      Format.formatCurrency(_auctionData?['star_price'] ?? 0),
                      style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600, color: bp.text),
                    ),
                  ],
                ),
                Container(width: 1, height: 40, color: bp.line),
                Column(
                  children: [
                    Text('ขั้นต่ำ', style: TextStyle(fontSize: 12, color: bp.muted)),
                    SizedBox(height: 4),
                    Text(
                      Format.formatCurrency(_auctionData?['minimum_increase'] ?? 0),
                      style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600, color: bp.primary),
                    ),
                  ],
                ),
              ],
            ),
          ),
          // เวลาที่เหลือ: แยกเป็นแถวของตัวเองใต้กล่องราคา (ใส่ในคอลัมน์ราคาแล้วล้นจอแคบ เมื่อข้อความยาว เช่น "เหลือ 29 วัน 11 ชม. 7 นาที")
          if (_remainingText.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 8.0),
              child: Container(
                width: double.infinity,
                padding: EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                decoration: BoxDecoration(
                  color: bp.countdownBg,
                  borderRadius: BorderRadius.circular(bp.radiusSmall),
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(Icons.timer, size: 16, color: bp.countdown),
                    SizedBox(width: 6),
                    Flexible(
                      child: Text(
                        _remainingText,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(fontSize: 14, color: bp.countdown, fontWeight: FontWeight.bold),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          SizedBox(height: 12),
          // สถิติการประมูล
          Container(
            padding: EdgeInsets.all(12),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(bp.radiusSmall),
              border: Border.all(color: bp.line),
            ),
            child: Column(
              children: [
                Row(
                  children: [
                    Expanded(child: _statItem(Icons.people, 'ผู้ประมูล ${_auctionData?['number_bidders'] ?? '0'} คน')),
                    Expanded(child: _statItem(Icons.gavel, 'เสนอราคา ${_auctionData?['total_bids'] ?? '0'} ครั้ง')),
                  ],
                ),
                SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(child: _statItem(Icons.access_time, 'อัปเดตล่าสุด $_lastUpdatedText')),
                  ],
                ),
              ],
            ),
          ),
          SizedBox(height: 16),
          if (history.isNotEmpty)
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text('ประวัติการเสนอราคา',
                        style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16, color: bp.text)),
                    Text('${history.length} ครั้ง', style: TextStyle(fontSize: 12, color: bp.muted)),
                  ],
                ),
                SizedBox(height: 8),
                SizedBox(
                  height: 120,
                  child: ListView.builder(
                    itemCount: history.length,
                    itemBuilder: (context, index) {
                      // Reverse index เพื่อให้รายการล่าสุดอยู่บนสุด
                      final bid = history[history.length - 1 - index];
                      final isLatestBid = index == 0;
                      final mine = bid is Map<String, dynamic> && _isBidFromCurrentUser(bid);
                      final time = _formatTime(bid['bid_time']);

                      return Container(
                        margin: EdgeInsets.only(bottom: 4),
                        decoration: BoxDecoration(
                          color: isLatestBid ? bp.primarySoft : Colors.transparent,
                          borderRadius: BorderRadius.circular(bp.radiusSmall),
                          border: isLatestBid ? Border.all(color: bp.primary.withOpacity(0.35)) : null,
                        ),
                        child: ListTile(
                          dense: true,
                          leading: Container(
                            padding: EdgeInsets.all(4),
                            decoration: BoxDecoration(
                              color: isLatestBid ? bp.primary : bp.surfaceAlt,
                              borderRadius: BorderRadius.circular(4),
                            ),
                            child: Icon(Icons.person, size: 16, color: isLatestBid ? bp.onPrimary : bp.muted),
                          ),
                          title: Row(
                            children: [
                              Text(
                                Format.formatCurrency(bid['bid_amount']),
                                style: TextStyle(
                                  fontWeight: isLatestBid ? FontWeight.bold : FontWeight.normal,
                                  color: isLatestBid ? bp.price : bp.text,
                                ),
                              ),
                              if (isLatestBid) ...[
                                SizedBox(width: 8),
                                Container(
                                  padding: EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                  decoration: BoxDecoration(
                                    color: bp.primary,
                                    borderRadius: BorderRadius.circular(10),
                                  ),
                                  child: Text(
                                    'ล่าสุด',
                                    style: TextStyle(color: bp.onPrimary, fontSize: 10, fontWeight: FontWeight.bold),
                                  ),
                                ),
                              ],
                            ],
                          ),
                          // แถวของตัวเองแสดง "คุณ" ไม่แสดงเบอร์
                          subtitle: Text(
                            'โดย: ${mine ? 'คุณ' : _maskPhoneNumber(bid['bidder_name']?.toString())}',
                            style: TextStyle(color: bp.muted),
                          ),
                          trailing: Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            crossAxisAlignment: CrossAxisAlignment.end,
                            children: [
                              Text(
                                time.length >= 19 ? time.substring(11, 19) : time, // แสดงเฉพาะเวลา
                                style: TextStyle(fontSize: 12, color: bp.text),
                              ),
                              Text(
                                time.length >= 10 ? time.substring(0, 10) : time, // แสดงเฉพาะวันที่
                                style: TextStyle(fontSize: 10, color: bp.muted),
                              ),
                            ],
                          ),
                        ),
                      );
                    },
                  ),
                ),
              ],
            ),
        ],
      ),
    );
  }
}
