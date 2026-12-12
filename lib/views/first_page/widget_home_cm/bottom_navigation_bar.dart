import 'dart:async';
import 'package:e_auction/theme/bid_palette.dart';

import 'package:flutter/material.dart';
import 'package:e_auction/theme/app_theme.dart';
import 'package:e_auction/services/chat_unread_service.dart';
import 'package:e_auction/utils/user_data_manager.dart';
import 'package:e_auction/core/app_error.dart';
import 'package:e_auction/core/cm_api.dart';
import 'package:e_auction/core/refresh_policy.dart';
import 'package:e_auction/services/push_notification_service.dart';
import 'package:e_auction/services/auth_service/cm_auth_service.dart';

class CustomBottomNavigationBar extends StatefulWidget {
  final int currentIndex;
  final Function(int) onItemTapped;

  const CustomBottomNavigationBar({
    super.key,
    required this.currentIndex,
    required this.onItemTapped,
  });

  @override
  State<CustomBottomNavigationBar> createState() =>
      _CustomBottomNavigationBarState();
}

class _CustomBottomNavigationBarState extends State<CustomBottomNavigationBar>
    with WidgetsBindingObserver {
  /// ทางเดิม: ไม่มี push จึงต้อง poll เพื่อให้ badge อัปเดตเอง
  static const Duration _pollInterval = Duration(seconds: 30);

  /// ทาง cm-api: นับใหม่เมื่อได้ push chat_message · กลับมาเปิดแอป · สำรองทุก 2 นาที (F1 · เดิมทุก 30 วิ)
  static const Duration _cmFallback = Duration(minutes: 2);

  bool _isAdmin = false;
  int _unreadCount = 0;
  Timer? _pollingTimer;
  RefreshPolicy? _refresh;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _initialize();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _pollingTimer?.cancel();
    _refresh?.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // ทาง cm-api RefreshPolicy ดึงให้ตอนกลับมาเปิดแล้ว
    if (state == AppLifecycleState.resumed && _refresh == null) {
      _refreshUnreadCount();
    }
  }

  Future<void> _initialize() async {
    final isAdmin = await UserDataManager.isAdmin();
    if (!mounted) return;

    setState(() {
      _isAdmin = isAdmin;
    });

    // badge ของ admin นับจาก session ของลูกค้าหลายคน ยังไม่รองรับในเฟสนี้
    if (isAdmin) return;

    await _refreshUnreadCount();
    if (!mounted) return;
    if (CmApi.enabled) {
      _refresh = RefreshPolicy(
        onRefresh: (_) => _refreshUnreadCount(),
        interval: () => _cmFallback,
        isActive: () => mounted && (ModalRoute.of(context)?.isCurrent ?? true),
        pushes: PushNotificationService.messages,
        pushTypes: const {'chat_message'},
        // ข้อความของห้องที่เปิดอยู่บนจอ: หน้าแชทดึงแล้วทำเครื่องหมายอ่านเอง ถ้านับพร้อมกันอาจได้ 1 แล้วค้าง (ผลตรวจ F1)
        pushFilter: (data) => !PushNotificationService.isOpenRoom(data),
      )..start();
      return;
    }
    _pollingTimer = Timer.periodic(_pollInterval, (_) {
      _refreshUnreadCount();
    });
  }

  Future<void> _refreshUnreadCount() async {
    if (_isAdmin) return;

    final count = await ChatUnreadService.getUnreadCount();
    if (!mounted || count == _unreadCount) return;

    setState(() {
      _unreadCount = count;
    });
  }

  @override
  void didUpdateWidget(CustomBottomNavigationBar oldWidget) {
    super.didUpdateWidget(oldWidget);
    // ออกจากแท็บแชทแล้วนับใหม่ เพราะหน้าแชท mark read ให้แล้ว
    if (oldWidget.currentIndex == chatTab && widget.currentIndex != chatTab) {
      _refreshUnreadCount();
    }
  }

  /// ลำดับเมนู แชท/แอดมิน บนแถบล่าง
  static const int chatTab = 4;

  /// แตะแชท/แอดมิน: แอดมินถามสิทธิ์จากเซิร์ฟเวอร์ก่อน ไม่เชื่อค่าในเครื่อง (B2) · ไม่มีสิทธิ์แล้วไม่เปลี่ยนแท็บ
  Future<bool> _canOpenChatTab(BuildContext context) async {
    if (!(_isAdmin && CmApi.enabled)) return true;
    try {
      final stillAdmin = await const CmAuthService().isAdminOnServer();
      if (!context.mounted) return false;
      if (!stillAdmin) {
        setState(() => _isAdmin = false);
        ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('บัญชีนี้ไม่มีสิทธิ์ผู้ดูแลแล้ว')));
        return false;
      }
      return true;
    } catch (error) {
      if (context.mounted) showAppError(context, error);
      return false;
    }
  }

  /// ทุกเมนูเป็นแท็บในหน้าแรก (แตะแล้วเนื้อหาเปลี่ยนในหน้าเดิม แถบล่างอยู่ตลอด) หน้าแรกเป็นคนสลับเนื้อหา
  /// ทางเข้าอื่น (แจ้งเตือน ลิงก์จากหน้าอื่น) ยังเปิดหน้าเหล่านี้เป็นหน้าใหม่ได้เหมือนเดิม
  Future<void> _onBarTap(int index) async {
    if (index == chatTab && !await _canOpenChatTab(context)) return;
    if (!mounted) return;
    widget.onItemTapped(index);
  }

  Widget _buildChatIcon() {
    if (_unreadCount <= 0) {
      return const Icon(Icons.chat);
    }

    return Stack(
      clipBehavior: Clip.none,
      children: [
        const Icon(Icons.chat),
        Positioned(
          right: -6,
          top: -4,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 2),
            constraints: const BoxConstraints(minWidth: 18),
            decoration: BoxDecoration(
              color: context.bp.bad,
              borderRadius: BorderRadius.circular(9),
              border: Border.all(color: context.bp.surface, width: 1.5),
            ),
            child: Text(
              _unreadCount > 99 ? '99+' : '$_unreadCount',
              textAlign: TextAlign.center,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 10,
                fontWeight: FontWeight.bold,
              ),
            ),
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    // ใช้ viewPadding (ขอบล่างของจอจริง) ให้ตรงกับที่ BottomNavigationBar ใช้ข้างใน · เดิมใช้ padding ซึ่ง Android
    // ตั้งเป็น 0 ตอนคีย์บอร์ดขึ้นแล้วคืนค่าหลังคีย์บอร์ดปิด แถบล่างจึงขยับใต้นิ้วตอนแตะครั้งแรกหลังปิดคีย์บอร์ด
    // (รายงานไล่ใช้แอป: แตะแถบล่างหลังปิดคีย์บอร์ดไม่ติด) ตอนนี้ตำแหน่งคงที่ไม่ว่าคีย์บอร์ดเปิดหรือปิด
    final bottomInset = MediaQuery.viewPaddingOf(context).bottom;
    return Padding(
      padding: EdgeInsets.fromLTRB(12, 0, 12, bottomInset > 0 ? 8 : 12),
      child: Material(
        color: context.bp.surface,
        elevation: 8,
        shadowColor: Colors.black26,
        borderRadius: BorderRadius.circular(16),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(16),
          child: BottomNavigationBar(
            currentIndex: widget.currentIndex,
            onTap: _onBarTap,
            type: BottomNavigationBarType.fixed,
            backgroundColor: context.bp.surface,
            selectedItemColor: context.bp.navOn,
            unselectedItemColor: context.bp.faint,
            selectedFontSize: 11,
            unselectedFontSize: 10,
            iconSize: 22,
            elevation: 0,
            items: [
              const BottomNavigationBarItem(
                icon: Icon(Icons.home),
                label: 'หน้าแรก',
              ),
              // ชื่อสั้นให้พอดี 6 ช่อง (เดิม "เพิ่มสินค้าประมูล" ถูกตัด · รายงานไล่ใช้แอปข้อ 12) ชื่อเต็มอยู่ใน tooltip
              const BottomNavigationBarItem(
                icon: Icon(Icons.add_business),
                label: 'ลงขาย',
                tooltip: 'เพิ่มสินค้าประมูล',
              ),
              const BottomNavigationBarItem(
                icon: Icon(Icons.handyman_outlined),
                label: 'บริการ',
              ),
              const BottomNavigationBarItem(
                icon: Icon(Icons.inventory_2),
                label: 'ของฉัน',
                tooltip: 'สินค้าของฉัน',
              ),
              BottomNavigationBarItem(
                icon: _buildChatIcon(),
                label: _isAdmin ? 'แอดมิน' : 'แชท',
                tooltip: _isAdmin ? 'แดชบอร์ดแอดมิน' : 'แชทกับเจ้าหน้าที่',
              ),
              const BottomNavigationBarItem(
                icon: Icon(Icons.settings),
                label: 'ตั้งค่า',
              ),
            ],
          ),
        ),
      ),
    );
  }
}
