import 'dart:async';
import 'package:e_auction/theme/bid_palette.dart';

import 'package:e_auction/core/cm_api.dart';
import 'package:e_auction/core/refresh_policy.dart';
import 'package:e_auction/models/technician_contact.dart';
import 'package:e_auction/services/push_notification_service.dart';
import 'package:e_auction/services/technician_contact_store.dart';
import 'package:e_auction/theme/app_theme.dart';
import 'package:flutter/material.dart';

class TechnicianChatPage extends StatefulWidget {
  final String customerId;
  final String customerName;
  final String technicianOwnerId;
  final String technicianName;

  /// true เมื่อช่างเปิดแชทจากกล่องข้อความของตัวเอง
  final bool asTechnician;

  const TechnicianChatPage({
    super.key,
    required this.customerId,
    required this.customerName,
    required this.technicianOwnerId,
    required this.technicianName,
    this.asTechnician = false,
  });

  @override
  State<TechnicianChatPage> createState() => _TechnicianChatPageState();
}

class _TechnicianChatPageState extends State<TechnicianChatPage> {
  final _controller = TextEditingController();
  final _scroll = ScrollController();
  TechnicianThread? _thread;
  bool _isLoading = true;
  bool _isSending = false;
  /// ทางเดิม: เปิดห้องและโหลดทั้งห้องทุก 4 วิ
  Timer? _poll;

  /// ทาง cm-api: เปิดห้องครั้งเดียว แล้วดึงเฉพาะข้อความใหม่ (after_id) เมื่อได้ push technician_message ของห้องนี้
  /// กลับมาเปิดแอป และสำรองทุก 30 วิเฉพาะตอนหน้าอยู่บนสุด (F1 · เดิม POST /technicians/{id}/thread ทุก 4 วิ)
  RefreshPolicy? _refresh;
  String? _roomId;

  /// token ห้องที่จดไว้กับ PushNotificationService (ล้างเฉพาะของหน้านี้ตอนปิด)
  Object? _roomToken;

  /// ทาง cm-api: id ข้อความล่าสุดที่ "ดึง" มาจากเซิร์ฟเวอร์แล้ว (ใช้เป็น after_id)
  /// ไม่นับข้อความที่เราเพิ่งส่ง เพราะอีกฝ่ายอาจส่งพร้อมกันได้ id น้อยกว่าของเรา
  /// (เดิมใช้ id สูงสุดในรายการ ข้อความของอีกฝ่ายที่ id น้อยกว่าเลยไม่ขึ้นจนกว่าจะเปิดหน้าใหม่ · ผลตรวจ F1)
  int _cursor = 0;

  /// ได้ push/ถึงรอบดึงระหว่างกำลังส่ง: ดึงต่อหลังส่งเสร็จ (เดิมทิ้งไป)
  bool _fetchAfterSend = false;

  String get _senderId => widget.asTechnician
      ? widget.technicianOwnerId
      : widget.customerId;

  @override
  void initState() {
    super.initState();
    _load();
    if (CmApi.enabled) {
      _refresh = RefreshPolicy(
        onRefresh: (_) => _thread == null ? _load(silent: true) : _fetchNew(),
        interval: () => const Duration(seconds: 30),
        isActive: _isOnTop,
        pushes: PushNotificationService.messages,
        pushTypes: const {'technician_message'},
        pushFilter: (data) => _thread != null && data['thread_id'] == _thread!.id,
      )..start();
    } else {
      _poll = Timer.periodic(const Duration(seconds: 4), (_) => _load(silent: true));
    }
  }

  @override
  void dispose() {
    _poll?.cancel();
    _refresh?.dispose();
    final room = _roomId;
    if (room != null) PushNotificationService.leaveRoom('technician_message', room, token: _roomToken);
    _controller.dispose();
    _scroll.dispose();
    super.dispose();
  }

  /// หน้าแชทยังอยู่บนสุด (ไม่มีหน้าอื่นหรือป๊อปอัปทับ)
  bool _isOnTop() => mounted && (ModalRoute.of(context)?.isCurrent ?? true);

  /// จดห้องที่เปิด: push ของห้องนี้ไม่ต้องขึ้นแถบแจ้งเตือน
  void _rememberRoom(TechnicianThread? thread) {
    if (!CmApi.enabled || thread == null || thread.id.isEmpty || thread.id == _roomId) return;
    final old = _roomId;
    if (old != null) PushNotificationService.leaveRoom('technician_message', old, token: _roomToken);
    _roomId = thread.id;
    _roomToken = PushNotificationService.enterRoom('technician_message', thread.id, visible: _isOnTop);
  }

  /// ห้องเดิมต่อด้วยข้อความใหม่ (ข้ามที่มีอยู่แล้ว) · เรียงตาม id เมื่อทุกข้อความมี id ตัวเลข
  /// (ข้อความของอีกฝ่ายที่ส่งพร้อมกันอาจมาถึงหลังข้อความของเรา แต่ id น้อยกว่า)
  TechnicianThread _withMessages(TechnicianThread thread, List<TechnicianMessage> fresh) {
    final known = thread.messages.map((m) => m.id).where((id) => id.isNotEmpty).toSet();
    final add = fresh.where((m) => m.id.isEmpty || !known.contains(m.id)).toList();
    if (add.isEmpty) return thread;
    final merged = [...thread.messages, ...add];
    if (merged.every((m) => int.tryParse(m.id) != null)) {
      merged.sort((a, b) => int.parse(a.id).compareTo(int.parse(b.id)));
    }
    return TechnicianThread(
      id: thread.id,
      customerId: thread.customerId,
      customerName: thread.customerName,
      technicianOwnerId: thread.technicianOwnerId,
      technicianName: thread.technicianName,
      messages: merged,
    );
  }

  /// ทาง cm-api: ดึงเฉพาะข้อความใหม่ด้วย after_id · ไม่สำเร็จเงียบไว้ (รอบหน้าลองใหม่)
  Future<void> _fetchNew() async {
    final thread = _thread;
    if (thread == null || thread.id.isEmpty) return;
    if (_isSending) {
      _fetchAfterSend = true;
      return;
    }
    final fresh = await TechnicianContactStore.newMessages(threadId: thread.id, afterId: _cursor);
    if (!mounted || fresh.isEmpty || _thread?.id != thread.id) return;
    final last = TechnicianContactStore.lastMessageId(fresh);
    if (last > _cursor) _cursor = last;
    final next = _withMessages(_thread!, fresh);
    if (identical(next, _thread)) return;
    setState(() => _thread = next);
    _scrollToEnd();
  }

  Future<void> _load({bool silent = false}) async {
    if (silent && _isSending) return;
    try {
      final thread = await TechnicianContactStore.threadFor(
        customerId: widget.customerId,
        technicianOwnerId: widget.technicianOwnerId,
        asTechnician: widget.asTechnician,
      );
      if (!mounted) return;
      final grew = (thread?.messages.length ?? 0) > (_thread?.messages.length ?? 0);
      _rememberRoom(thread);
      _cursor = TechnicianContactStore.lastMessageId(thread?.messages ?? const []);
      setState(() {
        _thread = thread;
        _isLoading = false;
      });
      if (!silent || grew) _scrollToEnd();
    } catch (error) {
      if (!mounted || silent) return;
      setState(() => _isLoading = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(error.toString().replaceFirst('Exception: ', ''))),
      );
    }
  }

  void _scrollToEnd() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!_scroll.hasClients) return;
      _scroll.jumpTo(_scroll.position.maxScrollExtent);
    });
  }

  Future<void> _send() async {
    final text = _controller.text.trim();
    if (text.isEmpty || _isSending) return;
    setState(() => _isSending = true);
    try {
      // ทาง cm-api ห้องเปิดแล้ว: ส่งในห้องตรงๆ แล้วต่อท้ายรายการ (เดิมเปิดห้อง โหลดทั้งห้อง ส่ง แล้วเปิดและโหลดใหม่อีกรอบ)
      final room = _thread;
      if (CmApi.enabled && room != null && room.id.isNotEmpty) {
        final sent = await TechnicianContactStore.sendInThread(threadId: room.id, text: text);
        if (!mounted) return;
        _controller.clear();
        setState(() => _thread = _withMessages(_thread ?? room, [sent]));
        _scrollToEnd();
        return;
      }
      final thread = await TechnicianContactStore.send(
        customerId: widget.customerId,
        customerName: widget.customerName,
        technicianOwnerId: widget.technicianOwnerId,
        technicianName: widget.technicianName,
        senderId: _senderId,
        text: text,
      );
      if (!mounted) return;
      _controller.clear();
      _rememberRoom(thread);
      setState(() => _thread = thread);
      _scrollToEnd();
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(error.toString().replaceFirst('Exception: ', ''))),
      );
    } finally {
      if (mounted) {
        setState(() => _isSending = false);
        if (_fetchAfterSend) {
          _fetchAfterSend = false;
          unawaited(_refresh?.refreshNow(RefreshReason.push)); // ผ่าน RefreshPolicy ไม่ดึงซ้อนกับรอบอื่น
        }
      }
    }
  }

  Future<void> _review() async {
    var stars = 5;
    final commentController = TextEditingController();
    final saved = await showDialog<bool>(
      context: context,
      builder: (context) {
        return StatefulBuilder(
          builder: (context, setDialogState) {
            return AlertDialog(
              title: const Text('รีวิวงาน'),
              content: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      for (var star = 1; star <= 5; star++)
                        IconButton(
                          onPressed: () => setDialogState(() => stars = star),
                          icon: Icon(
                            star <= stars ? Icons.star : Icons.star_border,
                            color: const Color(0xFFE8A317),
                          ),
                        ),
                    ],
                  ),
                  TextField(
                    controller: commentController,
                    maxLines: 3,
                    decoration: const InputDecoration(
                      labelText: 'ความเห็น (ไม่จำเป็น)',
                    ),
                  ),
                ],
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(context, false),
                  child: const Text('ยกเลิก'),
                ),
                FilledButton(
                  onPressed: () => Navigator.pop(context, true),
                  child: const Text('บันทึก'),
                ),
              ],
            );
          },
        );
      },
    );
    final comment = commentController.text;
    commentController.dispose();
    if (saved != true || !mounted) return;

    try {
      await TechnicianContactStore.saveReview(
        customerId: widget.customerId,
        customerName: widget.customerName,
        technicianOwnerId: widget.technicianOwnerId,
        stars: stars,
        comment: comment,
      );
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(error.toString().replaceFirst('Exception: ', ''))),
      );
      return;
    }
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('บันทึกรีวิวแล้ว')),
    );
  }

  bool get _customerHasWritten {
    final messages = _thread?.messages ?? const <TechnicianMessage>[];
    return messages.any((message) => message.senderId == widget.customerId);
  }

  @override
  Widget build(BuildContext context) {
    final messages = _thread?.messages ?? const <TechnicianMessage>[];
    final title = widget.asTechnician ? widget.customerName : widget.technicianName;
    return Scaffold(
      backgroundColor: context.bp.bg,
      appBar: AppBar(
        title: Text(
          title.isEmpty ? 'แชท' : title,
          style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
        ),
        elevation: 0,
        actions: [
          if (!widget.asTechnician && _customerHasWritten)
            TextButton(
              onPressed: _review,
              child: const Text('รีวิว'),
            ),
        ],
      ),
      body: Column(
        children: [
          Expanded(
            child: _isLoading
                ? const Center(child: CircularProgressIndicator())
                : ListView.builder(
                    controller: _scroll,
                    padding: const EdgeInsets.all(16),
                    itemCount: messages.isEmpty ? 1 : messages.length,
                    itemBuilder: (context, index) {
                      if (messages.isEmpty) {
                        return Text(
                          'ส่งข้อความเพื่อถามรายละเอียดและนัดงาน',
                          textAlign: TextAlign.center,
                          style: TextStyle(color: context.bp.muted),
                        );
                      }
                      final message = messages[index];
                      final mine = message.senderId == _senderId;
                      return Align(
                        alignment: mine ? Alignment.centerRight : Alignment.centerLeft,
                        child: Container(
                          margin: const EdgeInsets.only(bottom: 8),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 8,
                          ),
                          constraints: const BoxConstraints(maxWidth: 280),
                          decoration: BoxDecoration(
                            color: mine
                                ? context.customTheme.primaryColor
                                : context.bp.surface,
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: Text(
                            message.text,
                            style: TextStyle(
                              color: mine ? Colors.white : context.bp.text,
                            ),
                          ),
                        ),
                      );
                    },
                  ),
          ),
          SafeArea(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(12, 8, 12, 12),
              child: Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _controller,
                      decoration: InputDecoration(
                        hintText: 'พิมพ์ข้อความ',
                        filled: true,
                        fillColor: context.bp.surface,
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(8),
                        ),
                      ),
                      onSubmitted: (_) => _send(),
                    ),
                  ),
                  const SizedBox(width: 8),
                  IconButton(
                    onPressed: _isSending ? null : _send,
                    icon: const Icon(Icons.send),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
