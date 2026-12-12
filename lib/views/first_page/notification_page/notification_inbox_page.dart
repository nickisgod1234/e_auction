// กล่องแจ้งเตือน (ทาง cm-api · กล่อง IB IL IR IA ของ flow ขั้น 9)
// เปิดจากกระดิ่งบนหน้าแรก · แตะรายการ = อ่านแล้ว + ไปหน้าที่เกี่ยวข้องด้วยตัวพาไปหน้าเดียวกับ push ([PushRouter])
import 'package:flutter/material.dart';

import 'package:e_auction/core/app_error.dart';
import 'package:e_auction/core/app_log.dart';
import 'package:e_auction/services/notification_inbox_service.dart';
import 'package:e_auction/services/push_router.dart';
import 'package:e_auction/theme/bid_palette.dart';

class NotificationInboxPage extends StatefulWidget {
  const NotificationInboxPage({super.key, this.service = const NotificationInboxService()});

  final NotificationInboxService service;

  @override
  State<NotificationInboxPage> createState() => _NotificationInboxPageState();
}

class _NotificationInboxPageState extends State<NotificationInboxPage> {
  final List<InboxNotification> _items = [];
  final ScrollController _scroll = ScrollController();
  bool _loading = true;
  bool _loadingMore = false;
  bool _hasMore = false;
  int _page = 1;
  Object? _error;

  @override
  void initState() {
    super.initState();
    _scroll.addListener(_onScroll);
    _load();
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  void _onScroll() {
    if (_hasMore && !_loadingMore && _scroll.position.extentAfter < 300) _loadMore();
  }

  /// IL: โหลดหน้าแรกใหม่ (ดึงลงรีเฟรชก็มาที่นี่)
  /// ดึงลงรีเฟรชไม่เปลี่ยนทั้งหน้าเป็นวงโหลด (เดิมรายการว่างจะหายไประหว่างโหลด) · ปุ่มลองใหม่ส่ง spinner = true
  Future<void> _load({bool spinner = false}) async {
    setState(() {
      if (spinner) _loading = true;
      _error = null;
    });
    try {
      final rows = await widget.service.list(page: 1);
      await widget.service.refreshUnread();
      if (!mounted) return;
      setState(() {
        _items
          ..clear()
          ..addAll(rows);
        _page = 1;
        _hasMore = rows.length >= NotificationInboxService.perPage;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() => _error = error);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _loadMore() async {
    setState(() => _loadingMore = true);
    try {
      final rows = await widget.service.list(page: _page + 1);
      if (!mounted) return;
      setState(() {
        _page++;
        _items.addAll(rows.where((r) => _items.every((i) => i.id != r.id)));
        _hasMore = rows.length >= NotificationInboxService.perPage;
      });
    } catch (error) {
      if (mounted) showAppError(context, error);
    } finally {
      if (mounted) setState(() => _loadingMore = false);
    }
  }

  /// IR: แตะรายการ → อ่านแล้ว (ไม่รอ) → ไปหน้าที่เกี่ยวข้อง
  Future<void> _open(InboxNotification n) async {
    if (!n.read) {
      setState(() {
        final i = _items.indexWhere((e) => e.id == n.id);
        if (i >= 0) _items[i] = n.markedRead();
      });
      widget.service.markRead(n.id).catchError((Object error) {
        AppLog.w('ทำเครื่องหมายอ่านแล้วไม่สำเร็จ: $error');
      });
    }
    final opened = await PushRouter.open(n.data);
    if (!opened && mounted && n.body.isNotEmpty) {
      // แจ้งเตือนที่ไม่มีหน้าให้ไป (เช่น ข่าวสาร) แสดงข้อความเต็ม
      await showDialog<void>(
        context: context,
        builder: (context) => AlertDialog(
          title: Text(n.title.isEmpty ? 'การแจ้งเตือน' : n.title),
          content: Text(n.body),
          actions: [TextButton(onPressed: () => Navigator.of(context).pop(), child: const Text('ปิด'))],
        ),
      );
    }
  }

  /// IA: อ่านทั้งหมด
  Future<void> _readAll() async {
    try {
      await widget.service.markAllRead();
      if (!mounted) return;
      setState(() {
        for (var i = 0; i < _items.length; i++) {
          _items[i] = _items[i].markedRead();
        }
      });
    } catch (error) {
      if (mounted) showAppError(context, error);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('การแจ้งเตือน'),
        actions: [
          ValueListenableBuilder<int>(
            valueListenable: NotificationInboxService.unread,
            builder: (context, unread, _) => IconButton(
              tooltip: 'อ่านทั้งหมด',
              onPressed: unread > 0 || _items.any((e) => !e.read) ? _readAll : null,
              icon: const Icon(Icons.done_all),
            ),
          ),
        ],
      ),
      body: _body(context),
    );
  }

  Widget _body(BuildContext context) {
    final bp = context.bp;
    if (_loading) return const Center(child: CircularProgressIndicator());
    if (_error != null && _items.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Icon(Icons.cloud_off, size: 48, color: bp.muted),
            const SizedBox(height: 12),
            Text(AppError.from(_error!).message, textAlign: TextAlign.center, style: TextStyle(color: bp.text)),
            const SizedBox(height: 12),
            ElevatedButton(onPressed: () => _load(spinner: true), child: const Text('ลองใหม่')),
          ]),
        ),
      );
    }
    return RefreshIndicator(
      onRefresh: _load,
      child: _items.isEmpty
          ? ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              children: [
                const SizedBox(height: 120),
                Icon(Icons.notifications_none, size: 64, color: bp.faint),
                const SizedBox(height: 12),
                Text('ยังไม่มีการแจ้งเตือน', textAlign: TextAlign.center, style: TextStyle(color: bp.text, fontSize: 16)),
                const SizedBox(height: 4),
                Text('ผลประมูล การอนุมัติสินค้า และข้อความจะแสดงที่นี่',
                    textAlign: TextAlign.center, style: TextStyle(color: bp.muted)),
              ],
            )
          : ListView.separated(
              controller: _scroll,
              physics: const AlwaysScrollableScrollPhysics(),
              itemCount: _items.length + (_hasMore ? 1 : 0),
              separatorBuilder: (_, __) => Divider(height: 1, color: bp.line),
              itemBuilder: (context, i) {
                if (i >= _items.length) {
                  return const Padding(
                    padding: EdgeInsets.all(16),
                    child: Center(child: CircularProgressIndicator()),
                  );
                }
                return _tile(context, _items[i]);
              },
            ),
    );
  }

  Widget _tile(BuildContext context, InboxNotification n) {
    final bp = context.bp;
    final (icon, color) = _look(context, n.type);
    return Material(
      color: n.read ? Colors.transparent : bp.primarySoft,
      child: ListTile(
        key: ValueKey('inbox-${n.id}'),
        onTap: () => _open(n),
        leading: CircleAvatar(
          backgroundColor: color.withValues(alpha: .15),
          child: Icon(icon, color: color, size: 22),
        ),
        title: Text(n.title,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(color: bp.text, fontWeight: n.read ? FontWeight.normal : FontWeight.bold)),
        subtitle: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          if (n.body.isNotEmpty)
            Text(n.body, maxLines: 2, overflow: TextOverflow.ellipsis, style: TextStyle(color: bp.muted)),
          const SizedBox(height: 2),
          Text(n.timeLabel(), style: TextStyle(color: bp.faint, fontSize: 12)),
        ]),
        trailing: n.read
            ? null
            : Container(
                key: ValueKey('inbox-unread-${n.id}'),
                width: 10,
                height: 10,
                decoration: BoxDecoration(color: bp.accent, shape: BoxShape.circle),
              ),
      ),
    );
  }

  (IconData, Color) _look(BuildContext context, String type) {
    final bp = context.bp;
    return switch (type) {
      'won' => (Icons.emoji_events, bp.won),
      'outbid' => (Icons.trending_up, bp.warn),
      'near_expiry' => (Icons.timer_outlined, bp.countdown),
      'auction_closed' || 'reservation_result' => (Icons.gavel, bp.primary),
      'result_cancelled' => (Icons.cancel_outlined, bp.bad),
      'result_restored' => (Icons.undo, bp.ok),
      'product_approved' => (Icons.check_circle_outline, bp.ok),
      'product_rejected' => (Icons.highlight_off, bp.bad),
      'chat_message' || 'technician_message' => (Icons.chat_bubble_outline, bp.primary),
      'coupon_received' => (Icons.local_offer_outlined, bp.accent),
      'campaign' || 'promotion' => (Icons.campaign_outlined, bp.accent),
      _ => (Icons.notifications_none, bp.muted),
    };
  }
}
