import 'package:flutter/material.dart';
import 'package:e_auction/theme/bid_palette.dart';
import 'package:e_auction/core/app_error.dart';
import 'package:e_auction/core/app_log.dart';
import 'package:e_auction/core/cm_api.dart';
import 'package:e_auction/core/refresh_policy.dart';
import 'package:e_auction/services/push_notification_service.dart';
import 'package:e_auction/theme/app_theme.dart';
import 'package:e_auction/models/chat_models.dart';
import 'package:e_auction/services/chat_service.dart';
import 'package:e_auction/utils/user_data_manager.dart';
import 'dart:async';
import 'package:url_launcher/url_launcher.dart';

part 'chat/chat_parts.dart';

/// แชทกับเจ้าหน้าที่
///
/// [embedded] = แสดงเป็นแท็บในหน้าแรก (แตะ "แชท" บนแถบล่าง) แถบล่างยังอยู่ ไม่มีปุ่มย้อนกลับ
/// หน้าแรกสร้างหน้านี้ใหม่ทุกครั้งที่เลือกแท็บ จึงโหลดห้องเมื่อเลือกแท็บ และหยุดดึงข้อความเมื่อออกจากแท็บ
class ChatPage extends StatefulWidget {
  const ChatPage({super.key, this.embedded = false});

  final bool embedded;

  @override
  State<ChatPage> createState() => _ChatPageState();
}

class _ChatPageState extends State<ChatPage> {
  final TextEditingController _messageController = TextEditingController();
  final ScrollController _scrollController = ScrollController();
  
  List<ChatMessage> _messages = [];
  ChatSession? _currentSession;
  ChatAdmin? _currentAdmin;
  int? _customerId; // ดึงจาก SharedPreferences 'id' key
  bool _isLoading = false;
  bool _isSending = false;
  bool _isPolling = false; // เพิ่ม flag สำหรับป้องกัน polling ซ้ำ
  bool _isInChatScreen = true; // เพิ่ม flag สำหรับตรวจสอบว่าอยู่ในหน้าแชทหรือไม่
  Timer? _pollingTimer;

  /// ทาง cm-api: ดึงเมื่อได้ push ของห้องนี้ · กลับมาเปิดแอป · สำรองทุก 30 วิเฉพาะตอนหน้าอยู่บนสุด (F1 · เดิมดึงทุก 5 วิ)
  RefreshPolicy? _refresh;

  /// ทาง cm-api: id ข้อความล่าสุดที่ "ดึง" มาจากเซิร์ฟเวอร์แล้ว (after_id ของการดึงตาม push)
  /// ไม่นับข้อความที่เราเพิ่งส่ง เพราะอีกฝ่ายอาจส่งพร้อมกันได้ id น้อยกว่าของเรา (ผลตรวจ F1)
  int _fetchedId = 0;
  int? _roomId;

  /// token ห้องที่จดไว้กับ PushNotificationService (ล้างเฉพาะของหน้านี้ตอนปิด)
  Object? _roomToken;
  
  /// งานที่รอเซิร์ฟเวอร์ (โหลดแชท ส่งข้อความ ดึงรอบใหม่) อาจเสร็จหลังผู้ใช้ออกจากหน้าแล้ว: ข้าม setState เมื่อหน้าปิดไปแล้ว
  /// (เดิม iOS ขึ้น setState() called after dispose เมื่อกดย้อนกลับระหว่างโหลดแชท · device test J1 5 ธ.ค. 2026)
  @override
  void setState(VoidCallback fn) {
    if (mounted) super.setState(fn);
  }

  @override
  void initState() {
    super.initState();
 
    _initializeChat();
    // ไม่เริ่ม polling ที่นี่ เพราะจะเริ่มหลังจากโหลดข้อความเสร็จ
  }

  // เริ่มต้นการแชท
  Future<void> _initializeChat() async {
    setState(() => _isLoading = true);
    
    try {
      // ดึง customer_id จาก SharedPreferences ที่บันทึกจากการล็อกอิน
      await _loadUserData();
      
      if (_customerId != null) {
        AppLog.d('DEBUG: Customer ID loaded: $_customerId');
        
        // ตรวจสอบว่าเป็น demo account หรือไม่
        if (_customerId == 999) {
          // ใช้ demo mode สำหรับ Apple Store testing
          _createDemoSession();
          await _loadDemoMessages();
        } else {
          // ใช้ production mode
          await _createOrGetSession();
          await _loadMessages();
          // Mark messages as read เมื่อเข้าหน้าแชท
          await _markMessagesAsRead();
        }
        
        // เริ่ม polling หลังจากโหลดข้อความเสร็จ
        _startPolling();
      } else {
        AppLog.w('ERROR: Customer ID is null');
        _showErrorSnackBar('ไม่พบข้อมูลผู้ใช้ กรุณาล็อกอินใหม่');
      }
    } catch (e) {
      AppLog.w('ERROR: Exception in _initializeChat: $e');
      _showErrorSnackBar('เกิดข้อผิดพลาดในการเริ่มต้นแชท: ${AppError.from(e).message}');
    } finally {
      setState(() => _isLoading = false);
    }
  }

  // ดึงข้อมูลผู้ใช้จาก SharedPreferences
  Future<void> _loadUserData() async {
    try {
      // ตรวจสอบว่าผู้ใช้ล็อกอินแล้วหรือไม่
      final isLoggedIn = await UserDataManager.isLoggedIn();
      if (!isLoggedIn) {
    
        return;
      }

      // ดึง customer_id
      final customerId = await UserDataManager.getCustomerID();
      if (customerId != null) {
        setState(() {
          _customerId = customerId;
        });
     
        
          // ดึงข้อมูลเพิ่มเติม
          // final phoneNumber = await UserDataManager.getPhoneNumber();
          // final name = await UserDataManager.getName();
     
      } else {
      
      }
    } catch (e) {
    
    }
  }

  // สร้าง demo session สำหรับ Apple Store testing
  void _createDemoSession() {
    setState(() {
      _currentSession = ChatSession(
        id: 999,
        customerId: 999,
        adminId: 1,
        status: 'active',
        createdAt: DateTime.now(),
        updatedAt: DateTime.now(),
        lastMessageAt: DateTime.now(),
      );
    });
    AppLog.d('DEBUG: Demo session created with ID: ${_currentSession?.id}');
  }

  // โหลดข้อความ demo สำหรับ Apple Store testing
  Future<void> _loadDemoMessages() async {
    setState(() {
      _messages = [
        ChatMessage(
          id: 1,
          sessionId: 999,
          senderType: 'admin',
          senderId: 1,
          message: 'สวัสดีครับ ยินดีต้อนรับสู่ระบบประมูลออนไลน์',
          messageType: 'text',
          isRead: true,
          isMine: false,
          createdAt: DateTime.now().subtract(Duration(minutes: 5)),
        ),
        ChatMessage(
          id: 2,
          sessionId: 999,
          senderType: 'customer',
          senderId: 999,
          message: 'สวัสดีครับ ผมสนใจจะเข้าร่วมประมูล',
          messageType: 'text',
          isRead: true,
          isMine: true,
          createdAt: DateTime.now().subtract(Duration(minutes: 3)),
        ),
        ChatMessage(
          id: 3,
          sessionId: 999,
          senderType: 'admin',
          senderId: 1,
          message: 'ยินดีครับ หากมีคำถามใดๆ สามารถสอบถามได้เลยครับ',
          messageType: 'text',
          isRead: true,
          isMine: false,
          createdAt: DateTime.now().subtract(Duration(minutes: 1)),
        ),
      ];
    });
    AppLog.d('DEBUG: Demo messages loaded: ${_messages.length} messages');
  }

  // สร้างหรือดึงข้อมูลการสนทนา (สำหรับ production)
  Future<void> _createOrGetSession() async {
    final response = await ChatService.createOrGetSession(customerId: _customerId!);
    if (response.success && response.data != null) {
      setState(() {
        _currentSession = ChatSession.fromJson(response.data!);
      });
    } else {
      _showErrorSnackBar(response.message);
    }
  }

  // ดึงข้อมูล admin (ไม่ใช้แล้ว เพราะไม่มี API)
  // Future<void> _loadAdminInfo() async {
  //   // API ไม่มีแล้ว
  // }

  // ดึงข้อความทั้งหมด
  Future<void> _loadMessages() async {
    if (_currentSession != null && _customerId != null) {
     
      final response = await ChatService.getMessages(
        sessionId: _currentSession!.id,
        customerId: _customerId!,
      );
      if (response.success && response.data != null) {
        _fetchedId = ChatService.lastMessageId(response.data!);
        setState(() {
          // ล้างข้อความเก่าและโหลดใหม่ทั้งหมด
          _messages = response.data!;
        });
        _scrollToBottom();
      
      } else {
      
        _showErrorSnackBar(response.message);
      }
    }
  }

  // ส่งข้อความ
  Future<void> _sendMessage() async {
    if (_messageController.text.trim().isEmpty || _isSending || _currentSession == null || _customerId == null) {
      return;
    }

    setState(() => _isSending = true);
    
    final messageText = _messageController.text.trim();
    _messageController.clear();
    
    // ตรวจสอบว่าเป็น demo account หรือไม่
    if (_customerId == 999) {
      // Demo mode สำหรับ Apple Store testing
      final newMessage = ChatMessage(
        id: _messages.length + 1,
        sessionId: _currentSession!.id,
        senderType: 'customer',
        senderId: _customerId!,
        message: messageText,
        messageType: 'text',
        isRead: false,
        isMine: true,
        createdAt: DateTime.now(),
      );
      
      setState(() {
        _messages.add(newMessage);
      });
      _scrollToBottom();
      
      // จำลองการตอบกลับจาก admin หลังจาก 2 วินาที
      Future.delayed(Duration(seconds: 2), () {
        if (mounted) {
          final adminReply = ChatMessage(
            id: _messages.length + 1,
            sessionId: _currentSession!.id,
            senderType: 'admin',
            senderId: 1,
            message: 'ขอบคุณสำหรับข้อความครับ จะติดต่อกลับไปในไม่ช้า',
            messageType: 'text',
            isRead: true,
            isMine: false,
            createdAt: DateTime.now(),
          );
          
          setState(() {
            _messages.add(adminReply);
          });
          _scrollToBottom();
        }
      });
      
      setState(() => _isSending = false);
      return;
    }

    // Production mode
    try {
      final response = await ChatService.sendMessage(
        sessionId: _currentSession!.id,
        customerId: _customerId!,
        message: messageText,
      );

      if (response.success && response.data != null) {
        // สร้าง ChatMessage object จาก response
        final newMessage = ChatMessage.fromJson(response.data!);
        
        // ตรวจสอบว่าข้อความนี้ยังไม่มีในรายการ
        final messageExists = _messages.any((msg) => msg.id == newMessage.id);
        if (!messageExists) {
          setState(() {
            _messages.add(newMessage);
          });
          _scrollToBottom();
        }
      } else {
        _showErrorSnackBar(response.message);
        // คืนข้อความกลับไปในช่องพิมพ์
        _messageController.text = messageText;
      }
    } catch (e) {
      _showErrorSnackBar('เกิดข้อผิดพลาดในการส่งข้อความ: ${AppError.from(e).message}');
      _messageController.text = messageText;
    }

    setState(() => _isSending = false);
  }

  // เริ่ม polling สำหรับข้อความใหม่
  void _startPolling() {
    // หยุด polling เก่าก่อน (ถ้ามี)
    _pollingTimer?.cancel();
    // ออกจากหน้าไปก่อนโหลดเสร็จ: ไม่เริ่มดึงข้อความ (ไม่งั้น timer ค้างหลัง dispose)
    if (!mounted) return;
    
    // สำหรับ demo account ไม่ต้อง polling
    if (_customerId == 999) {
      AppLog.d('DEBUG: Demo account - skipping polling');
      return;
    }

    if (CmApi.enabled) {
      _startRefreshPolicy();
      return;
    }
    
    _pollingTimer = Timer.periodic(Duration(seconds: 5), (timer) {
      _checkNewMessages();
    });
    AppLog.d('DEBUG: Polling started for production account');
  }

  /// หน้าแชทยังอยู่บนสุด (ไม่มีหน้าอื่นหรือป๊อปอัปทับ)
  bool _isOnTop() => mounted && (ModalRoute.of(context)?.isCurrent ?? true);

  /// ทาง cm-api: จดห้องที่เปิด (push ของห้องนี้ไม่ขึ้นแถบแจ้งเตือน) แล้วให้ RefreshPolicy คุมจังหวะดึง
  void _startRefreshPolicy() {
    final session = _currentSession;
    if (session == null) return;
    _refresh?.dispose();
    final oldRoom = _roomId;
    final oldToken = _roomToken;
    if (oldRoom != null && oldToken != null) PushNotificationService.leaveRoom('chat_message', oldRoom, token: oldToken);
    _roomId = session.id;
    _roomToken = PushNotificationService.enterRoom('chat_message', session.id, visible: _isOnTop);
    _refresh = RefreshPolicy(
      onRefresh: _syncMessages,
      interval: () => const Duration(seconds: 30),
      isActive: _isOnTop,
      pushes: PushNotificationService.messages,
      pushTypes: const {'chat_message'},
      pushFilter: (data) => data['session_id'] == '${session.id}',
    )..start();
  }

  /// ทาง cm-api: ได้ push ของห้องนี้ = ดึงเฉพาะข้อความใหม่ด้วย after_id
  /// ครบ 30 วิ / กลับมาเปิดแอป = โหลดล่าสุด 50 ข้อความ (ได้สถานะอ่านแล้วของข้อความเราด้วย)
  /// มีข้อความใหม่จากเจ้าหน้าที่ = ทำเครื่องหมายอ่านแล้ว · ไม่สำเร็จเงียบไว้ (รอบหน้าลองใหม่)
  Future<void> _syncMessages(RefreshReason reason) async {
    final session = _currentSession;
    final customerId = _customerId;
    if (session == null || customerId == null || !mounted) return;
    final incremental = reason == RefreshReason.push;
    final response = incremental
        ? await ChatService.getMessagesAfter(sessionId: session.id, afterId: _fetchedId)
        : await ChatService.getMessages(sessionId: session.id, customerId: customerId);
    if (!mounted || !response.success || response.data == null) return;
    final last = ChatService.lastMessageId(response.data!);
    if (!incremental || last > _fetchedId) _fetchedId = last;
    final known = _messages.map((m) => m.id).toSet();
    final fresh = response.data!.where((m) => !known.contains(m.id)).toList();
    if (incremental && fresh.isEmpty) return;
    setState(() {
      if (incremental) {
        _messages.addAll(fresh);
        _messages.sort((a, b) => a.id.compareTo(b.id)); // ข้อความที่ส่งพร้อมกันอาจมาถึงหลังข้อความของเรา
      } else {
        _messages = response.data!;
      }
    });
    if (fresh.isEmpty) return;
    _scrollToBottom();
    if (fresh.any((m) => m.isFromAdmin)) await _markMessagesAsRead();
  }

  // ตรวจสอบข้อความใหม่ (ทางเดิม)
  Future<void> _checkNewMessages() async {
    if (_currentSession == null || _customerId == null || _isPolling) {
    
      return;
    }

    _isPolling = true;
   
    
    try {
      final response = await ChatService.checkNewMessages(
        sessionId: _currentSession!.id,
        customerId: _customerId!,
        since: _messages.isNotEmpty ? _messages.last.createdAt.toIso8601String() : null,
      );

   

      if (response.success && response.data != null && response.data!.isNotEmpty) {
        // ตรวจสอบว่าข้อความใหม่ไม่ซ้ำกับที่มีอยู่
        final existingMessageIds = _messages.map((m) => m.id).toSet();
        final newMessages = response.data!.where((msg) => !existingMessageIds.contains(msg.id)).toList();
        
         
        
        if (newMessages.isNotEmpty) {
          setState(() {
            _messages.addAll(newMessages);
          });
          _scrollToBottom();
       
          
          // Mark messages as read ทันทีเมื่อได้ข้อความใหม่
        
          await _markMessagesAsRead();
          
          // Refresh ข้อความเพื่อแสดงสถานะ is_read ที่อัปเดตแล้ว
      
          await _loadMessages();
        } else {
          // ไม่มีข้อความใหม่ แต่ยังต้องดึงสถานะ read ที่อัปเดต
        
          await _loadMessages();
        }
      }
    } finally {
      _isPolling = false;
    }
  }

  // เลื่อนไปข้อความล่าสุด
  void _scrollToBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scrollController.hasClients) {
        _scrollController.animateTo(
          _scrollController.position.maxScrollExtent,
          duration: Duration(milliseconds: 300),
          curve: Curves.easeOut,
        );
      }
    });
  }

  // แสดงข้อความ error
  void _showErrorSnackBar(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        backgroundColor: context.bp.bad,
      ),
    );
  }

  /// เมนู โหลดข้อความใหม่ (ไม่ต้องรอรอบดึงอัตโนมัติ)
  Future<void> _refreshMessages() async {
    try {
      if (_customerId == 999) {
        await _loadDemoMessages();
      } else {
        await _loadMessages();
      }
    } catch (e) {
      _showErrorSnackBar('โหลดข้อความไม่สำเร็จ: ${AppError.from(e).message}');
    }
  }

  /// เมนู ติดต่อทาง LINE (บัญชีทางการเดียวกับปุ่มติดต่อในหน้าแรก)
  Future<void> _openLine() async {
    final uri = Uri.parse('https://line.me/R/ti/p/@770psqfc');
    try {
      final ok = await launchUrl(uri, mode: LaunchMode.externalApplication);
      if (!ok) _showErrorSnackBar('เปิด LINE ไม่ได้ กรุณาลองใหม่');
    } catch (_) {
      _showErrorSnackBar('เปิด LINE ไม่ได้ กรุณาลองใหม่');
    }
  }

  // สร้าง Welcome Banner สำหรับแสดงข้อมูลเวลาเปิดบริการ
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        automaticallyImplyLeading: !widget.embedded,
        // สีแถบหัวตามธีม (เดิมตั้งสีหลักกับตัวอักษรขาวตายตัว ต่างจากหน้าอื่น · รายงานไล่ใช้แอปข้อ 15)
        title: Row(
          children: [
            CircleAvatar(
              radius: 18,
              backgroundColor: context.bp.onHeader.withOpacity(0.15),
              child: Icon(
                Icons.support_agent,
                color: context.bp.onHeader,
                size: 20,
              ),
            ),
            SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    _customerId == 999 ? 'Demo - เจ้าหน้าที่บริการลูกค้า' : (_currentAdmin?.adminName ?? 'เจ้าหน้าที่บริการลูกค้า'),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.bold,
                      color: context.bp.onHeader,
                    ),
                  ),
                  Row(
                    children: [
                      Container(
                        width: 7,
                        height: 7,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          // ออนไลน์ = จุดเขียว · รอตอบ = จุดสีเดียวกับตัวอักษรแถบหัว (อ่านออกบนแถบหัวทุกธีม)
                          color: _currentSession?.adminId != null ? context.bp.ok : context.bp.onHeader.withOpacity(0.6),
                        ),
                      ),
                      SizedBox(width: 5),
                      Text(
                        _customerId == 999 ? 'โหมดสาธิต' : (_currentSession?.adminId != null ? 'ออนไลน์' : 'รอการตอบกลับ'),
                        style: TextStyle(
                          fontSize: 12,
                          color: context.bp.onHeader.withOpacity(0.85),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
        actions: [
          // เมนูเพิ่มเติม (เดิมกดแล้วไม่เกิดอะไร · รายงานไล่ใช้แอปข้อ 2)
          PopupMenuButton<String>(
            icon: Icon(Icons.more_vert, color: context.bp.onHeader),
            tooltip: 'เมนูแชท',
            onSelected: (v) {
              if (v == 'refresh') _refreshMessages();
              if (v == 'line') _openLine();
            },
            itemBuilder: (context) => [
              PopupMenuItem(
                value: 'refresh',
                child: ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: Icon(Icons.refresh, color: context.bp.primary),
                  title: Text('โหลดข้อความใหม่'),
                ),
              ),
              PopupMenuItem(
                value: 'line',
                child: ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: Icon(Icons.chat_bubble_outline, color: context.bp.primary),
                  title: Text('ติดต่อทาง LINE'),
                ),
              ),
            ],
          ),
        ],
      ),
      body: _isLoading
          ? Center(
              child: CircularProgressIndicator(
                color: context.bp.primary,
              ),
            )
          : Column(
              children: [
                // Welcome Banner
                _buildWelcomeBanner(),
                // Chat messages
                // ห้องยังไม่มีข้อความ: บอกว่าพิมพ์ถามได้เลย
                if (_messages.isEmpty)
                  Expanded(
                    child: Center(
                      child: Padding(
                        padding: EdgeInsets.symmetric(horizontal: 32),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(Icons.forum_outlined, size: 48, color: context.bp.faint),
                            SizedBox(height: 12),
                            Text(
                              'ยังไม่มีข้อความ\nพิมพ์คำถามด้านล่างเพื่อเริ่มคุยกับเจ้าหน้าที่ได้เลย',
                              textAlign: TextAlign.center,
                              style: TextStyle(color: context.bp.muted, height: 1.5),
                            ),
                          ],
                        ),
                      ),
                    ),
                  )
                else
                Expanded(
                  child: ListView.builder(
                    controller: _scrollController,
                    padding: EdgeInsets.all(16),
                    itemCount: _messages.length,
                    itemBuilder: (context, index) {
                      final message = _messages[index];
                      return _buildMessageBubble(message);
                    },
                  ),
                ),
          // Message input
          Container(
            padding: EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: context.bp.surface,
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withOpacity(0.08),
                  spreadRadius: 1,
                  blurRadius: 5,
                  offset: Offset(0, -2),
                ),
              ],
            ),
            child: Row(
              children: [
                Expanded(
                  child: Container(
                    decoration: BoxDecoration(
                      color: context.bp.bg,
                      borderRadius: BorderRadius.circular(25),
                      border: Border.all(color: context.bp.line),
                    ),
                    child: TextField(
                      controller: _messageController,
                      decoration: InputDecoration(
                        hintText: 'พิมพ์ข้อความ...',
                        // กรอบอยู่ที่กล่องด้านนอกแล้ว ไม่ใช้กรอบของธีมซ้อน
                        border: InputBorder.none,
                        enabledBorder: InputBorder.none,
                        focusedBorder: InputBorder.none,
                        filled: false,
                        contentPadding: EdgeInsets.symmetric(
                          horizontal: 20,
                          vertical: 12,
                        ),
                      ),
                      maxLines: null,
                      textInputAction: TextInputAction.send,
                      onSubmitted: (_) {
                        if (!_isSending) {
                          _sendMessage();
                        }
                      },
                    ),
                  ),
                ),
                SizedBox(width: 8),
                GestureDetector(
                  onTap: _isSending ? null : _sendMessage,
                  child: Container(
                    padding: EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: _isSending
                          ? context.bp.faint
                          : context.bp.primary,
                      shape: BoxShape.circle,
                    ),
                    child: _isSending
                        ? SizedBox(
                            width: 20,
                            height: 20,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: context.bp.onPrimary,
                            ),
                          )
                        : Icon(
                            Icons.send,
                            color: context.bp.onPrimary,
                            size: 20,
                          ),
                  ),
                ),
              ],
            ),
          ),
          SizedBox(height: 20),
        ],
      ),
    );
  }

  Future<void> _markMessagesAsRead() async {
    if (!_isInChatScreen || _currentSession == null || _customerId == null) {
      
      return;
    }
    
  
    try {
      final response = await ChatService.markMessagesAsRead(
        sessionId: _currentSession!.id,
        recipientType: 'customer',
        recipientId: _customerId!,
      );
      
      if (response.success) {
     
      } else {
    
      }
    } catch (e) {
    
    }
  }

  @override
  void dispose() {
    _isInChatScreen = false; // ออกจากหน้าแชท
    _messageController.dispose();
    _scrollController.dispose();
    _pollingTimer?.cancel();
    _refresh?.dispose();
    final room = _roomId;
    if (room != null) PushNotificationService.leaveRoom('chat_message', room, token: _roomToken);
    super.dispose();
  }
}
