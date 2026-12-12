import 'package:flutter/material.dart';
import 'package:e_auction/services/chat_service.dart';
import 'package:e_auction/utils/user_data_manager.dart';
import 'package:e_auction/views/first_page/admin_chat_page/admin_chat_page.dart';
import 'package:e_auction/services/technician_profile_store.dart';
import 'package:e_auction/views/first_page/admin_dashboard/product_approval_page.dart';
import 'package:e_auction/views/first_page/admin_dashboard/technician_approval_page.dart';
import 'package:e_auction/views/first_page/admin_dashboard/chat_management_page.dart';
import 'package:e_auction/views/first_page/admin_dashboard/user_management_page.dart';
import 'package:e_auction/views/first_page/admin_dashboard/winner_management_page.dart';
import 'dart:async';
import 'package:e_auction/core/cm_api.dart';
import 'package:e_auction/core/refresh_policy.dart';
import 'package:e_auction/services/push_notification_service.dart';
import 'package:e_auction/theme/bid_palette.dart';
import 'package:e_auction/views/first_page/admin_dashboard/admin_theme_settings_page.dart';
import 'package:e_auction/views/first_page/admin_dashboard/admin_accounts_page.dart';
import 'package:e_auction/views/first_page/admin_dashboard/admin_unresolved_seller_page.dart';
import 'package:e_auction/views/first_page/admin_dashboard/admin_coupons_page.dart';
import 'package:e_auction/views/first_page/admin_dashboard/admin_campaigns_page.dart';
import 'package:e_auction/views/first_page/admin_dashboard/admin_system_page.dart';
import 'package:e_auction/views/first_page/admin_dashboard/admin_integrations_page.dart';
import 'package:e_auction/views/first_page/admin_dashboard/admin_logs_page.dart';
import 'package:e_auction/views/first_page/admin_dashboard/admin_system_config_page.dart';
import 'package:e_auction/core/session.dart';

/// แดชบอร์ดแอดมิน
///
/// [embedded] = แสดงเป็นแท็บในหน้าแรก (แอดมินแตะ "แอดมิน" บนแถบล่าง) แถบล่างยังอยู่ ไม่มีปุ่มย้อนกลับ
class AdminDashboard extends StatefulWidget {
  const AdminDashboard({super.key, this.embedded = false});

  final bool embedded;

  @override
  State<AdminDashboard> createState() => _AdminDashboardState();
}

class _AdminDashboardState extends State<AdminDashboard> {
  int? _adminId;
  List<Map<String, dynamic>> _pendingSessions = [];
  List<Map<String, dynamic>> _mySessions = [];
  Timer? _pollingTimer;

  /// ทาง cm-api: ดึงห้องแชทใหม่เมื่อได้ push chat_message · กลับมาเปิดแอป · สำรองทุก 30 วิเฉพาะตอนหน้าอยู่บนสุด
  /// (F1 · เดิมดึงทุก 10 วิ แม้มีหน้าอื่นทับหรือแอปอยู่เบื้องหลัง)
  RefreshPolicy? _refresh;
  bool _isLoading = false;
  int _pendingTechnicians = 0;

  /// superadmin เห็นเมนูตั้งค่าอีเมล SMS Push ERP (เซิร์ฟเวอร์ตรวจสิทธิ์ซ้ำ แอดมินปกติได้ 403)
  bool _superAdmin = false;

  @override
  void initState() {
    super.initState();
    _loadData();
    _startPolling();
  }

  Future<void> _loadData() async {
    setState(() => _isLoading = true);
    
    // ดึง admin ID จาก SharedPreferences
    _adminId = await UserDataManager.getCustomerID();
    _superAdmin = (await Session.current())?.isSuperAdmin ?? false;
    
    try {
      final profiles = await TechnicianProfileStore.loadAll();
      if (!mounted) return;
      _pendingTechnicians =
          profiles.where((profile) => profile.status == 0).length;
    } catch (_) {
      _pendingTechnicians = 0;
    }

    if (_adminId != null) {
      await _loadAllSessions();
      if (!mounted) return;
    } else {
      _showErrorSnackBar('ไม่พบข้อมูล Admin');
    }
    
    setState(() => _isLoading = false);
  }

  Future<void> _loadAllSessions() async {
    if (_adminId == null) return;
    
    // ดึง pending sessions (ทั้งหมดที่รอตอบกลับ) - ไม่ต้องแก้
    final pendingResponse = await ChatService.getPendingSessions();
    if (!mounted) return;
    if (pendingResponse.success && pendingResponse.data != null) {
      setState(() {
        _pendingSessions = pendingResponse.data!;
      });
    }
    
    // ดึง sessions ที่ admin คนนี้รับผิดชอบเท่านั้น (เฉพาะกำลังสนทนา)
    final mySessionsResponse = await ChatService.getMySessions(
      adminId: _adminId!,
      status: 'active',
    );
    if (!mounted) return;
    if (mySessionsResponse.success && mySessionsResponse.data != null) {
      setState(() {
        _mySessions = mySessionsResponse.data!;
      });
    }
  }

  void _startPolling() {
    if (CmApi.enabled) {
      _refresh = RefreshPolicy(
        onRefresh: (_) => _loadAllSessions(),
        interval: () => const Duration(seconds: 30),
        isActive: () => mounted && (ModalRoute.of(context)?.isCurrent ?? true),
        pushes: PushNotificationService.messages,
        pushTypes: const {'chat_message'},
      )..start();
      return;
    }
    _pollingTimer = Timer.periodic(Duration(seconds: 10), (timer) async {
      await _loadAllSessions();
    });
  }

  Future<void> _assignSession(int sessionId) async {
    if (_adminId == null) return;
    
    final response = await ChatService.assignAdmin(
      sessionId: sessionId,
      adminId: _adminId!,
    );
    if (!mounted) return;
    
    if (response.success) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('รับผิดชอบการสนทนาสำเร็จ'),
          backgroundColor: context.bp.ok,
        ),
      );
      await _loadData();
    } else {
      _showErrorSnackBar('ไม่สามารถรับผิดชอบการสนทนาได้: ${response.message}');
    }
  }

  /// คืน Future ที่เสร็จเมื่อปิดหน้าแชท (หน้าจัดการแชทรอเพื่อดึงรายการใหม่)
  Future<void> _openChat(int sessionId, String customerName) {
    // ลบ unread count เมื่อกดเข้าอ่าน
    setState(() {
      final sessionIndex = _mySessions.indexWhere((session) => session['id'] == sessionId);
      if (sessionIndex != -1) {
        _mySessions[sessionIndex]['unread_count'] = 0;
      }
    });

    return Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) => AdminChatPage(
          sessionId: sessionId,
          adminId: _adminId!,
          customerName: customerName,
        ),
      ),
    ).then((_) {
      // เมื่อกลับมาจากหน้า chat ให้รีเฟรชข้อมูล
      _loadAllSessions();
    });
  }

  void _showErrorSnackBar(String message) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        backgroundColor: context.bp.bad,
      ),
    );
  }

  /// หัวข้อกลุ่มเมนู
  Widget _section(String title) => Padding(
        padding: const EdgeInsets.fromLTRB(4, 16, 4, 6),
        child: Text(title,
            style: TextStyle(fontSize: 13, fontWeight: FontWeight.bold, color: context.bp.muted, letterSpacing: .3)),
      );

  /// เมนู 1 แถว (จอมือถือ: แถวเต็มกว้าง อ่านง่ายกว่าตารางการ์ด 2 คอลัมน์)
  Widget _menu({
    required IconData icon,
    required String title,
    required String subtitle,
    required Color color,
    required VoidCallback onTap,
    String? badge,
  }) {
    return Card(
      margin: const EdgeInsets.only(bottom: 8),
      child: ListTile(
        key: ValueKey('admin-menu-$title'),
        onTap: onTap,
        leading: Container(
          padding: const EdgeInsets.all(8),
          decoration: BoxDecoration(color: color.withValues(alpha: .12), shape: BoxShape.circle),
          child: Icon(icon, color: color, size: 22),
        ),
        title: Text(title, style: TextStyle(fontWeight: FontWeight.bold, color: context.bp.text)),
        subtitle: Text(subtitle,
            maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 12, color: context.bp.muted)),
        trailing: Row(mainAxisSize: MainAxisSize.min, children: [
          if (badge != null)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
              decoration: BoxDecoration(color: context.bp.bad, borderRadius: BorderRadius.circular(10)),
              child: Text(badge, style: const TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.bold)),
            ),
          Icon(Icons.chevron_right, color: context.bp.faint),
        ]),
      ),
    );
  }

  void _push(Widget page) => Navigator.push(context, MaterialPageRoute(builder: (_) => page));

  void _openChatManagement() {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) => ChatManagementPage(
          pendingSessions: _pendingSessions,
          mySessions: _mySessions,
          adminId: _adminId!,
          onAssignSession: _assignSession,
          onOpenChat: _openChat,
          onRefresh: _refreshData,
        ),
      ),
    ).then((_) {
      // ทาง cm-api แดชบอร์ดหยุดดึงระหว่างมีหน้าจัดการแชททับ: กลับมาแล้วดึงทันที
      if (mounted && CmApi.enabled) _loadAllSessions();
    });
  }

  void _openTechnicianApproval() {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) => const TechnicianApprovalPage(),
      ),
    ).then((_) => _loadData());
  }

  void _openProductApproval() {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) => ProductApprovalPage(),
      ),
    );
  }

  void _openUserManagement() {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) => UserManagementPage(),
      ),
    );
  }

  void _openWinnerManagement() {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) => WinnerManagementPage(),
      ),
    );
  }

  /// ตั้งธีมเริ่มต้นของแอป (มีเฉพาะทาง cm-api · ทางเดิมไม่มี backend จึงซ่อนเมนู)
  void _openSettings() {
    Navigator.push(
      context,
      MaterialPageRoute(builder: (context) => const AdminThemeSettingsPage()),
    );
  }

  Future<void> _refreshData() async {
    setState(() => _isLoading = true);
    await _loadAllSessions();
    if (!mounted) return;
    setState(() => _isLoading = false);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        automaticallyImplyLeading: !widget.embedded,
        title: Text('แดชบอร์ดแอดมิน'),
        actions: [
          IconButton(
            onPressed: _refreshData,
            icon: Icon(Icons.refresh),
          ),
        ],
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : RefreshIndicator(
              onRefresh: _loadData,
              child: ListView(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
                children: [
                  _section('งานประจำวัน'),
                  _menu(
                    icon: Icons.chat,
                    title: 'การแชท',
                    subtitle: 'รอ: ${_pendingSessions.length} | กำลัง: ${_mySessions.length}',
                    color: Colors.blue,
                    badge: _pendingSessions.isEmpty ? null : '${_pendingSessions.length}',
                    onTap: _openChatManagement,
                  ),
                  _menu(
                    icon: Icons.approval,
                    title: 'อนุมัติสินค้า',
                    subtitle: 'จัดการการอนุมัติ',
                    color: Colors.green,
                    onTap: _openProductApproval,
                  ),
                  _menu(
                    icon: Icons.handyman_outlined,
                    title: 'อนุมัติช่าง',
                    subtitle: 'รออนุมัติ $_pendingTechnicians',
                    color: Colors.teal,
                    badge: _pendingTechnicians > 0 ? '$_pendingTechnicians' : null,
                    onTap: _openTechnicianApproval,
                  ),
                  _menu(
                    icon: Icons.emoji_events,
                    title: 'ตรวจสอบผู้ชนะ',
                    subtitle: CmApi.enabled ? 'ผู้ชนะ เลขเอกสาร ERP ยกเลิกผล' : 'ดูรายการผู้ชนะ',
                    color: Colors.amber,
                    onTap: _openWinnerManagement,
                  ),
                  _section('สมาชิกและสินค้า'),
                  if (CmApi.enabled)
                    _menu(
                      icon: Icons.manage_accounts_outlined,
                      title: 'สมาชิก',
                      subtitle: 'ค้น ระงับ ปลดล็อก PIN ตั้งแอดมิน',
                      color: Colors.indigo,
                      onTap: () => _push(const AdminAccountsPage()),
                    ),
                  _menu(
                    icon: Icons.people,
                    title: 'สถิติผู้ใช้งาน',
                    subtitle: 'จำนวนผู้ใช้และสมัครใหม่รายวัน',
                    color: Colors.purple,
                    onTap: _openUserManagement,
                  ),
                  if (CmApi.enabled)
                    _menu(
                      icon: Icons.person_off_outlined,
                      title: 'สินค้าไม่ทราบผู้ขาย',
                      subtitle: 'สินค้าเดิมที่นำเข้า ตั้งผู้ขายด้วยเลขสมาชิก',
                      color: Colors.brown,
                      onTap: () => _push(const AdminUnresolvedSellerPage()),
                    ),
                  ..._extraMenus(),
                ],
              ),
            ),
    );
  }

  /// เมนูที่มีเฉพาะทาง cm-api (ทางเดิมไม่มี backend ของเรื่องนี้ จึงซ่อน)
  List<Widget> _extraMenus() {
    if (!CmApi.enabled) return const [];
    return [
      _section('การตลาด'),
      _menu(
        icon: Icons.local_offer_outlined,
        title: 'คูปอง',
        subtitle: 'สร้าง เปิด/ปิดแจก แจกให้สมาชิก คูปองที่ออกแล้ว',
        color: Colors.deepOrange,
        onTap: () => _push(const AdminCouponsPage()),
      ),
      _menu(
        icon: Icons.campaign_outlined,
        title: 'แคมเปญ push',
        subtitle: 'ส่งข่าวสารถึงสมาชิก (ยกเว้นคนที่ปิดรับ) ตั้งเวลาได้',
        color: Colors.pink,
        onTap: () => _push(const AdminCampaignsPage()),
      ),
      _section('ตั้งค่า'),
      _menu(
        icon: Icons.tune,
        title: 'ตั้งค่าระบบ',
        subtitle: 'เปิด/ปิดบริการ หยุดส่ง SMS เวอร์ชันแอป',
        color: Colors.blueGrey,
        onTap: () => _push(const AdminSystemPage()),
      ),
      // ค่าที่เคยต้องแก้ .env ตอนติดตั้งลูกค้าใหม่ (เฉพาะ superadmin)
      if (_superAdmin)
        _menu(
          icon: Icons.settings_suggest_outlined,
          title: AdminSystemConfigPage.title,
          subtitle: 'ค่าที่เคยต้องแก้ .env และชื่อบริษัท · เฉพาะ superadmin',
          color: Colors.deepPurple,
          onTap: () => _push(const AdminSystemConfigPage()),
        ),
      _menu(
        icon: Icons.hub_outlined,
        title: 'ระบบที่เชื่อมต่อ',
        subtitle: 'สถานะส่งข้อมูลให้ ERP ส่งใหม่ตอนนี้',
        color: Colors.teal,
        onTap: () => _push(const AdminIntegrationsPage()),
      ),
      _menu(
        icon: Icons.receipt_long_outlined,
        title: 'บันทึกระบบ',
        subtitle: 'การทำงานแอดมิน ผลนำเข้า log จากแอป push API',
        color: Colors.blueGrey,
        onTap: () => _push(const AdminLogsPage()),
      ),
      _menu(
        icon: Icons.palette_outlined,
        title: 'ตั้งธีมเริ่มต้นของแอป',
        subtitle: 'หน้าตาแอปของผู้ใช้ทุกคน',
        color: context.bp.accent,
        onTap: _openSettings,
      ),
    ];
  }

  @override
  void dispose() {
    _pollingTimer?.cancel();
    _refresh?.dispose();
    super.dispose();
  }
}
