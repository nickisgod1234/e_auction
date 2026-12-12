import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:e_auction/theme/bid_palette.dart';
import 'package:e_auction/core/app_error.dart';
import 'package:e_auction/core/app_log.dart';
import 'package:e_auction/core/cm_api.dart';
import 'package:e_auction/services/winner_cm.dart' show WinnerActions, WinnerHistory;
import 'package:e_auction/services/winner_service.dart';
import 'package:e_auction/views/first_page/admin_dashboard/admin_widgets.dart' show adminDate, promptAdminText;
import 'package:e_auction/utils/format.dart';
import 'package:e_auction/views/first_page/widgets/auction_image_widget.dart';
import 'package:intl/intl.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'dart:convert';
import 'package:e_auction/views/config/config_prod.dart';
import 'package:e_auction/core/app_url.dart';

part 'winner_management/winner_details.dart';
part 'winner_management/cards.dart';
part 'winner_management/result_actions.dart';

class WinnerManagementPage extends StatefulWidget {
  const WinnerManagementPage({super.key});

  @override
  State<WinnerManagementPage> createState() => _WinnerManagementPageState();
}

class _WinnerManagementPageState extends State<WinnerManagementPage> with SingleTickerProviderStateMixin {
  List<Map<String, dynamic>> _winners = [];
  List<Map<String, dynamic>> _pendingAuctions = [];
  // ผลที่ยกเลิกแล้ว (เฉพาะทาง cm-api · แท็บที่ 3)
  List<Map<String, dynamic>> _cancelled = [];
  bool _isLoadingCancelled = false;
  bool _isLoading = false;
  bool _isLoadingPending = false;
  String _searchQuery = '';
  String _pendingSearchQuery = '';
  late TabController _tabController;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: CmApi.enabled ? 3 : 2, vsync: this);
    _loadWinners();
    _loadPendingAuctions();
    _loadCancelled();
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  Future<void> _loadPendingAuctions() async {
    setState(() => _isLoadingPending = true);
    
    try {
      final auctions = await WinnerService.getEndedAuctionsWithoutWinner();
      if (!mounted) return;
      
      // แปลงข้อมูลเป็นรูปแบบที่ใช้ในแอป
      final convertedAuctions = auctions.map((auction) {
        final images = _parseQuotationImages(auction['quotation_image']);
        return {
          ...auction,
          'images': images,
          'title': auction['short_text'] ?? 
                   auction['quotation_description'] ?? 
                   'ไม่ระบุชื่อสินค้า',
          'description': auction['short_text'] ?? 
                        auction['quotation_description'] ?? 
                        'ไม่มีคำอธิบาย',
        };
      }).toList();
      
      setState(() {
        _pendingAuctions = convertedAuctions;
      });
    } catch (e) {
      if (!mounted) return;
      AppLog.w('Error loading pending auctions: $e');
      _showErrorSnackBar('เกิดข้อผิดพลาดในการโหลดข้อมูล: ${AppError.from(e).message}');
      setState(() {
        _pendingAuctions = [];
      });
    } finally {
      if (mounted) setState(() => _isLoadingPending = false);
    }
  }

  /// แท็บ "ยกเลิกแล้ว" (ทาง cm-api เท่านั้น)
  Future<void> _loadCancelled() async {
    if (!CmApi.enabled) return;
    setState(() => _isLoadingCancelled = true);
    try {
      final rows = await WinnerService.getCancelledWinners();
      if (!mounted) return;
      setState(() => _cancelled = rows);
    } catch (e) {
      if (!mounted) return;
      _showErrorSnackBar('เกิดข้อผิดพลาดในการโหลดข้อมูล: ${AppError.from(e).message}');
    } finally {
      if (mounted) setState(() => _isLoadingCancelled = false);
    }
  }

  /// ยกเลิกผลประมูล (ทาง cm-api): ถามเหตุผล + ยืนยัน → ส่งเซิร์ฟเวอร์ → โหลดใหม่ · คืนผลหรือประกาศผู้เสนอถัดไปได้ภายหลัง
  Future<void> _cancelResult(Map<String, dynamic> winner) async {
    final resultId = int.tryParse('${winner['resultId'] ?? ''}');
    if (resultId == null) return;
    final reason = TextEditingController();
    String? error;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setLocal) => AlertDialog(
          title: const Text('ยกเลิกผลประมูล'),
          content: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('${winner['title'] ?? ''}\nระบบแจ้งผู้ชนะ ส่งให้ ERP ยกเลิกเอกสาร และคืนคูปองที่ใช้กับประมูลนี้ · '
                'คืนผลให้ผู้ชนะเดิมหรือประกาศผู้เสนอถัดไปได้ภายหลังที่แท็บยกเลิกแล้ว',
                style: TextStyle(color: context.bp.muted)),
            const SizedBox(height: 12),
            TextField(
              key: const ValueKey('cancel-reason'),
              controller: reason,
              maxLength: 500,
              maxLines: 2,
              decoration: InputDecoration(labelText: 'เหตุผล (อย่างน้อย 3 ตัวอักษร)', errorText: error),
            ),
          ]),
          actions: [
            TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('ไม่ยกเลิก')),
            TextButton(
              style: TextButton.styleFrom(foregroundColor: context.bp.bad),
              onPressed: () {
                if (reason.text.trim().length < 3) {
                  setLocal(() => error = 'กรุณาใส่เหตุผลอย่างน้อย 3 ตัวอักษร');
                  return;
                }
                Navigator.pop(context, true);
              },
              child: const Text('ยืนยันยกเลิกผล'),
            ),
          ],
        ),
      ),
    );
    if (confirmed != true || !mounted) return;
    await _runResultAction(() => WinnerService.cancelResult(resultId, reason.text), 'ยกเลิกผลประมูลแล้ว');
  }

  Future<void> _announceWinner(String auctionId) async {
    try {
      // ดึง user ID จาก SharedPreferences (ใช้ admin ID)
      final prefs = await SharedPreferences.getInstance();
      if (!mounted) return;
      final userId = prefs.getString('id') ?? '';
      
      if (userId.isEmpty) {
        _showErrorSnackBar('ไม่พบข้อมูลผู้ใช้');
        return;
      }

      // แสดง loading dialog
      showDialog(
        context: context,
        barrierDismissible: false,
        builder: (context) => Center(
          child: Card(
            child: Padding(
              padding: EdgeInsets.all(20),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  CircularProgressIndicator(),
                  SizedBox(height: 16),
                  Text('กำลังประกาศผู้ชนะ...'),
                ],
              ),
            ),
          ),
        ),
      );

      final result = await WinnerService.triggerAnnounceWinner(auctionId, userId);
      if (!mounted) return;
      
      // ปิด loading dialog
      Navigator.pop(context);

      if (result['status'] == 'success') {
        _showSuccessSnackBar('ประกาศผู้ชนะสำเร็จ');
        // รีเฟรชข้อมูล
        await _loadWinners();
        await _loadPendingAuctions();
      } else {
        _showErrorSnackBar('ไม่สามารถประกาศผู้ชนะได้: ${result['message'] ?? 'Unknown error'}');
      }
    } catch (e) {
      if (!mounted) return;
      // ปิด loading dialog ถ้ายังเปิดอยู่
      if (Navigator.canPop(context)) {
        Navigator.pop(context);
      }
      _showErrorSnackBar('เกิดข้อผิดพลาด: ${AppError.from(e).message}');
    }
  }

  void _showSuccessSnackBar(String message) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        backgroundColor: context.bp.ok,
      ),
    );
  }

  Future<void> _loadWinners() async {
    setState(() => _isLoading = true);
    
    try {
      final result = await WinnerService.getAllWinners();
      if (!mounted) return;
      List<dynamic> winnersList = [];
      
      // ดึงข้อมูลจาก result - getAllWinners() จะ return Map<String, dynamic>
      if (result.containsKey('data') && result['data'] != null) {
        final data = result['data'];
        if (data is List) {
          winnersList = data;
        }
      } else if (result.containsKey('status') && result['status'] == 'success' && result['data'] != null) {
        final data = result['data'];
        if (data is List) {
          winnersList = data;
        }
      }
      
      // กรองเฉพาะ status = "announced"
      final announcedWinners = winnersList.where((winner) {
        final status = winner['status']?.toString() ?? '';
        return status.toLowerCase() == 'announced';
      }).toList();
      
      // แปลงข้อมูลเป็นรูปแบบที่ใช้ในแอป และเพิ่มรูปภาพ
      final convertedWinners = WinnerService.convertWinnersToAppFormat(announcedWinners);
      
      // เพิ่มรูปภาพให้แต่ละ winner จาก raw data
      for (int i = 0; i < convertedWinners.length && i < announcedWinners.length; i++) {
        final rawWinner = announcedWinners[i];
        final images = _parseQuotationImages(rawWinner['quotation_image']);
        convertedWinners[i]['images'] = images;
        convertedWinners[i]['quotation_image'] = rawWinner['quotation_image']; // เก็บ raw data ไว้ด้วย
      }
      
      setState(() {
        _winners = convertedWinners;
      });
    } catch (e) {
      if (!mounted) return;
      AppLog.w('Error loading winners: $e');
      _showErrorSnackBar('เกิดข้อผิดพลาดในการโหลดข้อมูล: ${AppError.from(e).message}');
      setState(() {
        _winners = [];
      });
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  void _showErrorSnackBar(String message) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        backgroundColor: context.bp.bad,
      ),
    );
  }

  List<Map<String, dynamic>> get _filteredWinners {
    var filtered = _winners;

    // กรองตามคำค้นหา
    if (_searchQuery.isNotEmpty) {
      final query = _searchQuery.toLowerCase();
      filtered = filtered.where((winner) {
        final description = winner['description']?.toString().toLowerCase() ?? 
                           winner['title']?.toString().toLowerCase() ?? '';
        final winnerName = winner['winnerBidderName']?.toString().toLowerCase() ?? 
                          winner['winnerName']?.toString().toLowerCase() ?? '';
        final auctionId = winner['auctionId']?.toString().toLowerCase() ?? '';
        
        return description.contains(query) ||
               winnerName.contains(query) ||
               auctionId.contains(query);
      }).toList();
    }

    return filtered;
  }

  List<Map<String, dynamic>> get _filteredPendingAuctions {
    var filtered = _pendingAuctions;

    // กรองตามคำค้นหา
    if (_pendingSearchQuery.isNotEmpty) {
      final query = _pendingSearchQuery.toLowerCase();
      filtered = filtered.where((auction) {
        final description = auction['description']?.toString().toLowerCase() ?? 
                           auction['title']?.toString().toLowerCase() ?? '';
        final auctionId = auction['id']?.toString().toLowerCase() ?? 
                         auction['quotation_sequence']?.toString().toLowerCase() ?? '';
        
        return description.contains(query) ||
               auctionId.contains(query);
      }).toList();
    }

    return filtered;
  }

  String _formatDateTime(String? dateTime) {
    if (dateTime == null || dateTime.isEmpty) {
      return 'ไม่ระบุ';
    }
    
    try {
      final dt = DateTime.parse(dateTime);
      return DateFormat('dd/MM/yyyy HH:mm', 'th').format(dt);
    } catch (e) {
      return dateTime;
    }
  }

  // Parse quotation_image array และสร้าง URL สำหรับรูปภาพ
  List<String> _parseQuotationImages(dynamic quotationImage) {
    List<String> imageUrls = [];
    
    if (quotationImage == null) {
      return imageUrls;
    }
    
    try {
      dynamic imageData = quotationImage;
      
      // ถ้าเป็น String ให้ลอง parse เป็น JSON
      if (imageData is String) {
        String imageString = imageData.trim();
        
        // ลบ quotes นอกสุดถ้ามี
        if (imageString.startsWith('"') && imageString.endsWith('"')) {
          imageString = imageString.substring(1, imageString.length - 1);
          imageString = imageString.replaceAll('\\"', '"').replaceAll('\\\\', '\\');
        }
        
        // ลอง parse JSON หลายครั้ง
        if (imageString.startsWith('[') && imageString.endsWith(']')) {
          dynamic parsed = imageString;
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
          imageData = parsed;
        }
      }
      
      // ถ้าเป็น List ให้แปลงเป็น URL
      if (imageData is List) {
        int count = 0;
        for (var img in imageData) {
          if (count >= 5) break; // ไม่เกิน 5 ภาพ
          
          if (img != null && img.toString().isNotEmpty) {
            String imgName = img.toString()
                .replaceAll('"', '')
                .replaceAll('\\', '')
                .trim();
            
            if (imgName.isNotEmpty) {
              final imageUrl = _buildImageUrl(imgName);
              if (imageUrl != 'assets/images/noimage.jpg' || imageUrls.isEmpty) {
                imageUrls.add(imageUrl);
                count++;
              }
            }
          }
        }
      }
    } catch (e) {
      AppLog.w('Error parsing quotation_image: $e');
    }
    
    // ถ้าไม่มีรูปเลย ให้ใช้ noimage.jpg
    if (imageUrls.isEmpty) {
      imageUrls.add('assets/images/noimage.jpg');
    }
    
    return imageUrls;
  }

  // สร้าง URL สำหรับรูปภาพ
  String _buildImageUrl(String imageName) {
    if (imageName.isEmpty || 
        imageName == '[]' || 
        imageName == 'assets/images/noimage.jpg' ||
        imageName.startsWith('http://') ||
        imageName.startsWith('https://') ||
        imageName.startsWith('assets/')) {
      return imageName;
    }
    
    // ตรวจสอบนามสกุลไฟล์
    final validExtensions = ['.jpg', '.jpeg', '.png', '.gif', '.webp'];
    final hasValidExtension = validExtensions.any((ext) => 
        imageName.toLowerCase().endsWith(ext));
    
    if (!hasValidExtension) {
      return 'assets/images/noimage.jpg';
    }
    
    // สร้าง URL
    if (imageName.startsWith('http')) return AppUrl.secure(imageName); // cm-api ส่ง URL เต็ม
    String baseUrl = 'https://cm-mecustomers.com/${Config.erpCloudmate}/modules/sales/uploads/quotation/$imageName';
    
    
    return baseUrl;
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text('ตรวจสอบผู้ชนะ'),
        actions: [
          IconButton(
            icon: Icon(Icons.refresh),
            onPressed: () {
              _loadWinners();
              _loadPendingAuctions();
              _loadCancelled();
            },
          ),
        ],
        // แท็บบนหัวสีธีม: สีตัวอักษรตามหัว (สีตั้งต้นของธีมเป็นสีหลัก แท็บจมหายไปกับหัวสีฟ้า)
        bottom: TabBar(
          controller: _tabController,
          labelColor: context.bp.onHeader,
          unselectedLabelColor: context.bp.onHeader.withValues(alpha: .7),
          indicatorColor: context.bp.accent,
          tabs: [
            Tab(
              icon: Icon(Icons.emoji_events),
              text: 'ประกาศแล้ว (${_winners.length})',
            ),
            Tab(
              icon: Icon(Icons.pending_actions),
              text: 'รอประกาศ (${_pendingAuctions.length})',
            ),
            if (CmApi.enabled)
              Tab(
                icon: Icon(Icons.cancel_outlined),
                text: 'ยกเลิกแล้ว (${_cancelled.length})',
              ),
          ],
          isScrollable: CmApi.enabled,
        ),
      ),
      body: TabBarView(
        controller: _tabController,
        children: [
          // Tab 1: ผู้ชนะที่ประกาศแล้ว
          Column(
            children: [
              // Search and Filter Bar
              Container(
                padding: EdgeInsets.all(16),
                color: context.bp.surface,
                child: Column(
                  children: [
                    // Search Bar
                    TextField(
                      decoration: InputDecoration(
                        hintText: 'ค้นหาด้วยชื่อสินค้า, ชื่อผู้ชนะ, เบอร์โทร, หรือรหัสการประมูล',
                        prefixIcon: Icon(Icons.search),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                        filled: true,
                        fillColor: context.bp.bg,
                      ),
                      onChanged: (value) {
                        setState(() {
                          _searchQuery = value;
                        });
                      },
                    ),
                    SizedBox(height: 12),
                    // Info Text
                    Container(
                      padding: EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: context.bp.primary.withValues(alpha: 0.1),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Row(
                        children: [
                          Icon(Icons.info_outline, color: context.bp.primary, size: 20),
                          SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              'แสดงเฉพาะผู้ชนะที่ประกาศแล้ว (${_winners.length} รายการ)',
                              style: TextStyle(
                                fontSize: 12,
                                color: context.bp.primary,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              
              // Winners List
              Expanded(
                child: _isLoading
                    ? Center(child: CircularProgressIndicator())
                    : _filteredWinners.isEmpty
                        ? Center(
                            child: Column(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                Icon(
                                  Icons.emoji_events_outlined,
                                  size: 64,
                                  color: context.bp.faint,
                                ),
                                SizedBox(height: 16),
                                Text(
                                  'ไม่พบข้อมูลผู้ชนะ',
                                  style: TextStyle(
                                    fontSize: 16,
                                    color: context.bp.muted,
                                  ),
                                ),
                              ],
                            ),
                          )
                        : RefreshIndicator(
                            onRefresh: _loadWinners,
                            child: ListView.builder(
                              padding: EdgeInsets.all(16),
                              itemCount: _filteredWinners.length,
                              itemBuilder: (context, index) {
                                final winner = _filteredWinners[index];
                                return _buildWinnerCard(winner);
                              },
                            ),
                          ),
              ),
            ],
          ),
          // Tab 2: Auction ที่รอประกาศผู้ชนะ
          Column(
            children: [
              // Search and Filter Bar
              Container(
                padding: EdgeInsets.all(16),
                color: context.bp.surface,
                child: Column(
                  children: [
                    // Search Bar
                    TextField(
                      decoration: InputDecoration(
                        hintText: 'ค้นหาด้วยชื่อสินค้าหรือรหัสการประมูล',
                        prefixIcon: Icon(Icons.search),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                        filled: true,
                        fillColor: context.bp.bg,
                      ),
                      onChanged: (value) {
                        setState(() {
                          _pendingSearchQuery = value;
                        });
                      },
                    ),
                    SizedBox(height: 12),
                    // Info Text
                    Container(
                      padding: EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: context.bp.warn.withValues(alpha: 0.1),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Row(
                        children: [
                          Icon(Icons.warning_amber, color: context.bp.warn, size: 20),
                          SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              'การประมูลที่หมดเวลาแล้วแต่ยังไม่ประกาศผู้ชนะ (${_pendingAuctions.length} รายการ)',
                              style: TextStyle(
                                fontSize: 12,
                                color: context.bp.warn,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              
              // Pending Auctions List
              Expanded(
                child: _isLoadingPending
                    ? Center(child: CircularProgressIndicator())
                    : _filteredPendingAuctions.isEmpty
                        ? Center(
                            child: Column(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                Icon(
                                  Icons.check_circle_outline,
                                  size: 64,
                                  color: context.bp.faint,
                                ),
                                SizedBox(height: 16),
                                Text(
                                  'ไม่มีการประมูลที่รอประกาศผู้ชนะ',
                                  style: TextStyle(
                                    fontSize: 16,
                                    color: context.bp.muted,
                                  ),
                                ),
                              ],
                            ),
                          )
                        : RefreshIndicator(
                            onRefresh: _loadPendingAuctions,
                            child: ListView.builder(
                              padding: EdgeInsets.all(16),
                              itemCount: _filteredPendingAuctions.length,
                              itemBuilder: (context, index) {
                                final auction = _filteredPendingAuctions[index];
                                return _buildPendingAuctionCard(auction);
                              },
                            ),
                          ),
              ),
            ],
          ),
          if (CmApi.enabled)
            _isLoadingCancelled
                ? Center(child: CircularProgressIndicator())
                : RefreshIndicator(
                    onRefresh: _loadCancelled,
                    child: _cancelled.isEmpty
                        ? ListView(children: [
                            SizedBox(height: 120),
                            Icon(Icons.check_circle_outline, size: 64, color: context.bp.faint),
                            SizedBox(height: 16),
                            Text('ไม่มีผลประมูลที่ถูกยกเลิก',
                                textAlign: TextAlign.center, style: TextStyle(fontSize: 16, color: context.bp.muted)),
                          ])
                        : ListView.builder(
                            padding: EdgeInsets.all(16),
                            itemCount: _cancelled.length,
                            itemBuilder: (context, index) => _buildWinnerCard(_cancelled[index]),
                          ),
                  ),
        ],
      ),
    );
  }
}
