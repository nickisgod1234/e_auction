import 'package:e_auction/services/notification_permission.dart';
import 'package:e_auction/theme/bid_palette.dart';
import 'package:flutter/material.dart';

/// ถามสิทธิ์แจ้งเตือนตามจังหวะ (ข้อ N1)
/// หน้าจอเรียกแค่ฟังก์ชันนี้ การตัดสินใจทั้งหมดอยู่ใน [NotificationPermission]
Future<void> maybeAskNotification(BuildContext context, AskMoment moment) async {
  final permission = NotificationPermission.instance;
  final action = await permission.whatToDo(moment);
  if (!context.mounted) return;

  switch (action) {
    case AskAction.none:
      return;
    case AskAction.explain:
      await permission.markExplained();
      if (!context.mounted) return;
      final want = await showModalBottomSheet<bool>(
        context: context,
        isScrollControlled: true,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
        ),
        builder: (_) => const NotificationExplainSheet(),
      );
      if (want == true) await permission.request();
    case AskAction.remindSettings:
      await permission.markBidReminded();
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: const Text(
              'การแจ้งเตือนปิดอยู่ คุณจะไม่รู้เมื่อใกล้ปิดประมูลหรือประกาศผู้ชนะ'),
          duration: const Duration(seconds: 6),
          action: SnackBarAction(
            label: 'เปิดใน Settings',
            onPressed: permission.openSettings,
          ),
        ),
      );
  }
}

/// หน้าอธิบายก่อนป๊อปอัปของระบบ บอกว่าจะเตือนเรื่องอะไร
/// ปิดด้วย true = ผู้ใช้กดเปิดแจ้งเตือน
class NotificationExplainSheet extends StatelessWidget {
  const NotificationExplainSheet({super.key});

  static const _items = [
    (Icons.timer_outlined, 'ใกล้ปิดประมูล', 'เตือนก่อนหมดเวลา จะได้ไม่พลาดเสนอราคา'),
    (Icons.emoji_events_outlined, 'ประกาศผู้ชนะ', 'รู้ผลทันทีเมื่อการประมูลที่คุณร่วมจบลง'),
    (Icons.inventory_2_outlined, 'ผลอนุมัติสินค้า', 'แจ้งเมื่อสินค้าที่คุณลงขายได้รับการอนุมัติ'),
  ];

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    // จอเตี้ยหรือแนวนอนให้เลื่อนได้ ไม่งั้นปุ่มตกขอบจอ
    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(24, 24, 24, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Icon(Icons.notifications_active_outlined,
                size: 48, color: theme.colorScheme.primary),
            const SizedBox(height: 12),
            Text(
              'เปิดการแจ้งเตือนไหม',
              textAlign: TextAlign.center,
              style: theme.textTheme.titleLarge
                  ?.copyWith(fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 8),
            Text(
              'BidDee จะเตือนเฉพาะเรื่องสำคัญของคุณ',
              textAlign: TextAlign.center,
              style: theme.textTheme.bodyMedium?.copyWith(color: context.bp.muted),
            ),
            const SizedBox(height: 20),
            for (final (icon, title, detail) in _items)
              Padding(
                padding: const EdgeInsets.only(bottom: 14),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Icon(icon, color: theme.colorScheme.primary),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(title,
                              style: const TextStyle(fontWeight: FontWeight.w600)),
                          Text(detail, style: TextStyle(color: context.bp.muted)),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            const SizedBox(height: 8),
            ElevatedButton(
              onPressed: () => Navigator.of(context).pop(true),
              style: ElevatedButton.styleFrom(
                padding: const EdgeInsets.symmetric(vertical: 14),
              ),
              child: const Text('เปิดแจ้งเตือน'),
            ),
            TextButton(
              onPressed: () => Navigator.of(context).pop(false),
              child: const Text('ไว้ทีหลัง'),
            ),
          ],
        ),
      ),
    );
  }
}

/// แถบบนหน้าแรกเมื่อแจ้งเตือนถูกปิด พร้อมปุ่มไป Settings
/// เช็คใหม่ทุกครั้งที่กลับเข้าแอป เผื่อผู้ใช้เพิ่งไปเปิดใน Settings
class NotificationOffBanner extends StatefulWidget {
  const NotificationOffBanner({super.key});

  @override
  State<NotificationOffBanner> createState() => _NotificationOffBannerState();
}

class _NotificationOffBannerState extends State<NotificationOffBanner>
    with WidgetsBindingObserver {
  final _permission = NotificationPermission.instance;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _permission.status();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _permission.status();
  }

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<NotifyStatus?>(
      valueListenable: _permission.latest,
      builder: (context, status, _) {
        if (status != NotifyStatus.denied) return const SizedBox.shrink();
        return Material(
          // แถบเตือนใช้พื้น/สีเตือนของธีม (ธีมมืดเดิมเป็นแถบส้มอ่อนสว่างจ้า)
          color: context.bp.warnBg,
          child: InkWell(
            onTap: _permission.openSettings,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              child: Row(
                children: [
                  Icon(Icons.notifications_off_outlined, color: context.bp.warn, size: 20),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'การแจ้งเตือนปิดอยู่ อาจพลาดเตือนใกล้ปิดประมูล',
                      style: TextStyle(color: context.bp.text, fontSize: 13),
                    ),
                  ),
                  TextButton(
                    onPressed: _permission.openSettings,
                    child: const Text('เปิด'),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}
