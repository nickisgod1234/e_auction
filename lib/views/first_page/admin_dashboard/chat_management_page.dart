import 'package:flutter/material.dart';
import 'package:e_auction/theme/bid_palette.dart';
import 'dart:async';
import 'package:e_auction/services/chat_service.dart';
import 'package:e_auction/core/app_error.dart';
import 'package:e_auction/core/cm_api.dart';
import 'package:e_auction/core/refresh_policy.dart';
import 'package:e_auction/services/push_notification_service.dart';

class ChatManagementPage extends StatefulWidget {
  final List<Map<String, dynamic>> pendingSessions;
  final List<Map<String, dynamic>> mySessions;
  final int adminId;
  final Function(int) onAssignSession;
  final Function(int, String) onOpenChat;
  final Future<void> Function() onRefresh;

  const ChatManagementPage({
    super.key,
    required this.pendingSessions,
    required this.mySessions,
    required this.adminId,
    required this.onAssignSession,
    required this.onOpenChat,
    required this.onRefresh,
  });

  @override
  State<ChatManagementPage> createState() => _ChatManagementPageState();
}

class _ChatManagementPageState extends State<ChatManagementPage>
    with SingleTickerProviderStateMixin {
  late TabController _tabController;
  final ScrollController _pendingScrollController = ScrollController();
  final ScrollController _mySessionsScrollController = ScrollController();
  Timer? _pollingTimer;

  /// ทาง cm-api: ดึงเมื่อได้ push chat_message · กลับมาเปิดแอป · สำรองทุก 30 วิเฉพาะตอนหน้าอยู่บนสุด (F1 · เดิมทุก 5 วิ)
  RefreshPolicy? _refresh;
  
  // Local state variables
  List<Map<String, dynamic>> _pendingSessions = [];
  List<Map<String, dynamic>> _mySessions = [];
  Set<int> _assigningSessions = {}; // Track sessions being assigned

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 2, vsync: this);
    
    // กำหนดข้อมูลเริ่มต้นและเรียงลำดับ
    _pendingSessions = _sortPendingSessions(List.from(widget.pendingSessions));
    _mySessions = _sortMySessions(List.from(widget.mySessions));
    
    // เริ่ม polling เพื่อ refresh ข้อมูลอัตโนมัติ
    _startPolling();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text('การแชท'),
        // แท็บบนหัวสีธีม: สีตัวอักษรตามหัว (สีตั้งต้นของธีมเป็นสีหลัก แท็บจมหายไปกับหัวสีฟ้า)
        bottom: TabBar(
          controller: _tabController,
          labelColor: context.bp.onHeader,
          unselectedLabelColor: context.bp.onHeader.withValues(alpha: .7),
          indicatorColor: context.bp.accent,
          tabs: [
            Tab(
              text: 'รอตอบกลับ (${_pendingSessions.length})',
              icon: Icon(Icons.pending_actions),
            ),
            Tab(
              text: 'กำลังสนทนา (${_mySessions.length})',
              icon: Icon(Icons.chat),
            ),
          ],
        ),
        actions: [
          IconButton(
            icon: Icon(Icons.refresh),
            onPressed: () async {
              await _refreshData(showError: true);
              // Restart polling หลังจาก manual refresh
              _startPolling();
            },
          ),
        ],
      ),
      body: TabBarView(
        controller: _tabController,
        children: [
          _buildPendingList(),
          _buildMySessionsList(),
        ],
      ),
    );
  }

  Widget _buildPendingList() {
    if (_pendingSessions.isEmpty) {
      return Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.inbox, size: 64, color: context.bp.muted),
            SizedBox(height: 16),
            Text(
              'ไม่มีการสนทนาที่รอตอบกลับ',
              style: TextStyle(fontSize: 18, color: context.bp.muted),
            ),
          ],
        ),
      );
    }

    return RefreshIndicator(
      onRefresh: () async {
        await _refreshData(showError: true);
        // Restart polling หลังจาก manual refresh
        _startPolling();
      },
      child: ListView.builder(
        controller: _pendingScrollController,
        itemCount: _pendingSessions.length,
        itemBuilder: (context, index) {
          final session = _pendingSessions[index];
          return Card(
            margin: EdgeInsets.all(8),
            child: ListTile(
              leading: CircleAvatar(
                backgroundColor: context.bp.warn,
                child: Text(
                  session['customer_phone']?.substring(0, 1) ?? 'U',
                  style: TextStyle(color: context.bp.onStrong, fontWeight: FontWeight.bold),
                ),
              ),
              title: Text(
                _formatPhoneNumber(session['customer_phone']),
                style: TextStyle(fontWeight: FontWeight.bold),
              ),
              subtitle: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SizedBox(height: 4),
                  Text(
                    session['last_message'] ?? '',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 14),
                  ),
                  SizedBox(height: 4),
                  Row(
                    children: [
                      Icon(Icons.message, size: 16, color: context.bp.muted),
                      SizedBox(width: 4),
                      Text(
                        'ข้อความ: ${session['message_count'] ?? 0}',
                        style: TextStyle(fontSize: 12, color: context.bp.muted),
                      ),
                      SizedBox(width: 16),
                      Icon(Icons.access_time, size: 16, color: context.bp.muted),
                      SizedBox(width: 4),
                      Text(
                        _formatTime(session['created_at']),
                        style: TextStyle(fontSize: 12, color: context.bp.muted),
                      ),
                    ],
                  ),
                ],
              ),
              trailing: ElevatedButton(
                onPressed: _assigningSessions.contains(session['id']) ? null : () async {
                  setState(() {
                    _assigningSessions.add(session['id']);
                  });
                  
                  try {
                    await widget.onAssignSession(session['id']);
                    // อัปเดต local state หลังจากรับ session
                    await _refreshData();
                    
                    // เปลี่ยนไป tab "กำลังสนทนา" หลังจากรับสำเร็จ
                    if (_tabController.index == 0) {
                      _tabController.animateTo(1);
                    }
                    
                    // ไปที่หน้าแชทของคนนั้นทันที
                    _openChat(session['id'], _formatPhoneNumber(session['customer_phone']));
                  } finally {
                    setState(() {
                      _assigningSessions.remove(session['id']);
                    });
                  }
                },
                child: _assigningSessions.contains(session['id']) 
                    ? SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          valueColor: AlwaysStoppedAnimation<Color>(context.bp.onStrong),
                        ),
                      )
                    : Text('รับ'),
                style: ElevatedButton.styleFrom(
                  backgroundColor: context.bp.ok,
                  foregroundColor: context.bp.onStrong,
                ),
              ),
              onTap: () => _openChat(session['id'], _formatPhoneNumber(session['customer_phone'])),
            ),
          );
        },
      ),
    );
  }

  Widget _buildMySessionsList() {
    if (_mySessions.isEmpty) {
      return Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.chat_bubble_outline, size: 64, color: context.bp.muted),
            SizedBox(height: 16),
            Text(
              'ไม่มีการสนทนาที่กำลังดูแล',
              style: TextStyle(fontSize: 18, color: context.bp.muted),
            ),
          ],
        ),
      );
    }

    return RefreshIndicator(
      onRefresh: () async {
        await _refreshData(showError: true);
        // Restart polling หลังจาก manual refresh
        _startPolling();
      },
      child: ListView.builder(
        controller: _mySessionsScrollController,
        itemCount: _mySessions.length,
        itemBuilder: (context, index) {
          final session = _mySessions[index];
          final hasUnread = (session['unread_count'] ?? 0) > 0;

          return Card(
            margin: EdgeInsets.all(8),
            child: ListTile(
              leading: Stack(
                children: [
                  CircleAvatar(
                    backgroundColor: context.bp.primary,
                    child: Text(
                      session['customer_phone']?.substring(0, 1) ?? 'U',
                      style: TextStyle(color: context.bp.onStrong, fontWeight: FontWeight.bold),
                    ),
                  ),
                  if (hasUnread)
                    Positioned(
                      right: 0,
                      top: 0,
                      child: Container(
                        padding: EdgeInsets.all(4),
                        decoration: BoxDecoration(
                          color: context.bp.bad,
                          shape: BoxShape.circle,
                        ),
                        child: Text(
                          '${session['unread_count']}',
                          style: TextStyle(color: context.bp.onStrong, fontSize: 10),
                        ),
                      ),
                    ),
                ],
              ),
              title: Text(
                _formatPhoneNumber(session['customer_phone']),
                style: TextStyle(fontWeight: FontWeight.bold),
              ),
              subtitle: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SizedBox(height: 4),
                  Text(
                    session['last_message'] ?? '',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontWeight: hasUnread ? FontWeight.bold : FontWeight.normal,
                      fontSize: 14,
                    ),
                  ),
                  SizedBox(height: 4),
                  Row(
                    children: [
                      Icon(Icons.access_time, size: 16, color: context.bp.muted),
                      SizedBox(width: 4),
                      Text(
                        _formatTime(session['last_message_at']),
                        style: TextStyle(fontSize: 12, color: context.bp.muted),
                      ),
                      if (hasUnread) ...[
                        SizedBox(width: 16),
                        Icon(Icons.notifications_active, size: 16, color: context.bp.bad),
                        SizedBox(width: 4),
                        Text(
                          'มีข้อความใหม่',
                          style: TextStyle(fontSize: 12, color: context.bp.bad),
                        ),
                      ],
                    ],
                  ),
                ],
              ),
              onTap: () => _openChat(session['id'], _formatPhoneNumber(session['customer_phone'])),
            ),
          );
        },
      ),
    );
  }

  String _formatPhoneNumber(String? phone) {
    if (phone == null || phone.isEmpty) return 'ไม่ระบุเบอร์';
    
    if (phone.startsWith('0')) {
      return phone;
    }
    
    return '0$phone';
  }

  String _formatTime(String? isoTime) {
    if (isoTime == null) return '';
    try {
      final dateTime = DateTime.parse(isoTime).toLocal();
      final now = DateTime.now();
      
      if (dateTime.day == now.day) {
        return '${dateTime.hour.toString().padLeft(2, '0')}:${dateTime.minute.toString().padLeft(2, '0')}';
      } else {
        return '${dateTime.day}/${dateTime.month} ${dateTime.hour.toString().padLeft(2, '0')}:${dateTime.minute.toString().padLeft(2, '0')}';
      }
    } catch (e) {
      return '';
    }
  }

  /// เปิดห้องแชท แล้วดึงรายการใหม่ทันทีเมื่อกลับมา (ทาง cm-api · ในห้องทำเครื่องหมายอ่านแล้ว unread/ข้อความล่าสุดเปลี่ยน
  /// ไม่งั้นค้างได้ถึงรอบ 30 วิ · ผลตรวจ F1)
  Future<void> _openChat(int sessionId, String name) async {
    final opened = widget.onOpenChat(sessionId, name);
    if (opened is Future) await opened;
    if (mounted && CmApi.enabled) unawaited(_refresh?.refreshNow(RefreshReason.manual));
  }

  void _startPolling() {
    // หยุด timer เก่าก่อน (ถ้ามี)
    _pollingTimer?.cancel();
    if (CmApi.enabled) {
      _refresh?.dispose();
      _refresh = RefreshPolicy(
        onRefresh: (_) => _refreshData(),
        interval: () => const Duration(seconds: 30),
        isActive: () => mounted && (ModalRoute.of(context)?.isCurrent ?? true),
        pushes: PushNotificationService.messages,
        pushTypes: const {'chat_message'},
      )..start();
      return;
    }
    
    // เริ่ม timer ใหม่ - refresh ทุก 5 วินาที
    _pollingTimer = Timer.periodic(Duration(seconds: 5), (timer) async {
      if (mounted) {
        await _refreshData();
      } else {
        timer.cancel();
      }
    });
  }

  /// [showError] = แอดมินกดรีเฟรชหรือดึงลงเอง ให้บอกเมื่อโหลดไม่สำเร็จ (ตอนดึงเองทุก 5 วิ เงียบไว้)
  Future<void> _refreshData({bool showError = false}) async {
    try {
      // ดึง pending sessions (ทั้งหมดที่รอตอบกลับ)
      final pendingResponse = await ChatService.getPendingSessions();
      if (pendingResponse.success && pendingResponse.data != null) {
        if (mounted) {
          setState(() {
            _pendingSessions = _sortPendingSessions(pendingResponse.data!);
          });
        }
      }
      
      // ดึง sessions ที่ admin คนนี้รับผิดชอบเท่านั้น (เฉพาะกำลังสนทนา)
      final mySessionsResponse = await ChatService.getMySessions(
        adminId: widget.adminId,
        status: 'active',
      );
      if (mySessionsResponse.success && mySessionsResponse.data != null) {
        if (mounted) {
          setState(() {
            _mySessions = _sortMySessions(mySessionsResponse.data!);
          });
        }
      }
      // T4: service ไม่โยน error แต่ตอบ success=false พร้อมข้อความไทย
      final failed = !pendingResponse.success ? pendingResponse : (!mySessionsResponse.success ? mySessionsResponse : null);
      if (showError && failed != null && mounted) {
        showAppError(context, AppError(AppErrorKind.rejected, serverMessage: failed.message));
      }
      
      // เรียก onRefresh เพื่ออัปเดตข้อมูลใน AdminDashboard ด้วย
      // ทาง cm-api รอบอัตโนมัติไม่เรียก (ดึงชุดเดียวกันซ้ำอีกรอบ) แดชบอร์ดดึงเองตอนกลับไปหน้านั้น · แอดมินกดรีเฟรชเองยังเรียก
      if (!CmApi.enabled || showError) await widget.onRefresh();
    } catch (e) {
    
      // ถ้าเกิดข้อผิดพลาด ให้ใช้ข้อมูลจาก widget
      if (mounted) {
        setState(() {
          _pendingSessions = _sortPendingSessions(List.from(widget.pendingSessions));
          _mySessions = _sortMySessions(List.from(widget.mySessions));
        });
        if (showError) showAppError(context, e, onRetry: () => _refreshData(showError: true));
      }
    }
  }

  void _stopPolling() {
    _pollingTimer?.cancel();
    _pollingTimer = null;
    _refresh?.dispose();
    _refresh = null;
  }

  // เรียงลำดับ pending sessions ให้แชทล่าสุดอยู่บนสุด
  List<Map<String, dynamic>> _sortPendingSessions(List<Map<String, dynamic>> sessions) {
    sessions.sort((a, b) {
      final aTime = a['created_at'] as String?;
      final bTime = b['created_at'] as String?;
      
      if (aTime == null && bTime == null) return 0;
      if (aTime == null) return 1;
      if (bTime == null) return -1;
      
      try {
        final aDateTime = DateTime.parse(aTime);
        final bDateTime = DateTime.parse(bTime);
        return bDateTime.compareTo(aDateTime); // เรียงจากใหม่ไปเก่า
      } catch (e) {
        return 0;
      }
    });
    return sessions;
  }

  // เรียงลำดับ my sessions ให้แชทล่าสุดอยู่บนสุด
  List<Map<String, dynamic>> _sortMySessions(List<Map<String, dynamic>> sessions) {
    sessions.sort((a, b) {
      final aTime = a['last_message_at'] as String?;
      final bTime = b['last_message_at'] as String?;
      
      if (aTime == null && bTime == null) return 0;
      if (aTime == null) return 1;
      if (bTime == null) return -1;
      
      try {
        final aDateTime = DateTime.parse(aTime);
        final bDateTime = DateTime.parse(bTime);
        return bDateTime.compareTo(aDateTime); // เรียงจากใหม่ไปเก่า
      } catch (e) {
        return 0;
      }
    });
    return sessions;
  }

  @override
  void dispose() {
    _stopPolling(); // หยุด polling เมื่อ dispose
    _tabController.dispose();
    _pendingScrollController.dispose();
    _mySessionsScrollController.dispose();
    super.dispose();
  }
}
