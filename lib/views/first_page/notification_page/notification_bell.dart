// กระดิ่งบนแถบหัวหน้าแรก (ทาง cm-api) พร้อมตัวเลขที่ยังไม่อ่าน → กล่องแจ้งเตือน (กล่อง IB ของ flow ขั้น 9)
import 'package:flutter/material.dart';

import 'package:e_auction/services/notification_inbox_service.dart';
import 'package:e_auction/theme/bid_palette.dart';
import 'package:e_auction/views/first_page/notification_page/notification_inbox_page.dart';

class NotificationBell extends StatefulWidget {
  const NotificationBell({super.key, this.service = const NotificationInboxService()});

  final NotificationInboxService service;

  @override
  State<NotificationBell> createState() => _NotificationBellState();
}

class _NotificationBellState extends State<NotificationBell> {
  @override
  void initState() {
    super.initState();
    widget.service.refreshUnread();
  }

  Future<void> _open() async {
    await Navigator.of(context).push(
        MaterialPageRoute(builder: (_) => NotificationInboxPage(service: widget.service)));
    widget.service.refreshUnread();
  }

  @override
  Widget build(BuildContext context) {
    final bp = context.bp;
    return ValueListenableBuilder<int>(
      valueListenable: NotificationInboxService.unread,
      builder: (context, unread, _) => Stack(
        alignment: Alignment.center,
        children: [
          IconButton(
            key: const ValueKey('notification-bell'),
            icon: Icon(unread > 0 ? Icons.notifications : Icons.notifications_none, color: bp.onHeader),
            onPressed: _open,
            tooltip: unread > 0 ? 'การแจ้งเตือน (ยังไม่อ่าน $unread)' : 'การแจ้งเตือน',
          ),
          if (unread > 0)
            Positioned(
              right: 6,
              top: 6,
              child: IgnorePointer(
                child: Container(
                  key: const ValueKey('notification-badge'),
                  padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
                  decoration: BoxDecoration(color: bp.bad, borderRadius: BorderRadius.circular(10)),
                  constraints: const BoxConstraints(minWidth: 18, minHeight: 18),
                  child: Text(
                    unread > 99 ? '99+' : '$unread',
                    style: const TextStyle(color: Colors.white, fontSize: 10, fontWeight: FontWeight.bold),
                    textAlign: TextAlign.center,
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}
