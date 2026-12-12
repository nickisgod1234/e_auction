import 'package:e_auction/views/first_page/request_otp_page/pin_login_page.dart';
import 'package:e_auction/views/first_page/request_otp_page/set_pin_page.dart';
import 'package:e_auction/core/app_log.dart';
import 'package:e_auction/core/biometric_lock.dart';
import 'package:flutter/material.dart';
import 'package:e_auction/theme/bid_palette.dart';
import 'package:e_auction/theme/theme_controller.dart';
import 'theme_picker_page.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:e_auction/services/auth_service/cm_auth_service.dart';
import 'package:e_auction/services/consent_service.dart';
import 'package:e_auction/services/notification_settings_service.dart';
import 'package:e_auction/core/cm_api.dart';
import 'package:e_auction/core/legal_links.dart';
import 'package:e_auction/views/first_page/setting_page/delete_account_dialog.dart';
import 'package:e_auction/core/app_error.dart';
import 'package:e_auction/services/auth_service/auth_service.dart';
import 'package:e_auction/views/config/config_prod.dart';
import 'package:e_auction/views/first_page/setting_page/profile_avatar_card.dart';
import 'package:e_auction/views/first_page/setting_page/email_settings_page.dart';
import 'package:e_auction/views/first_page/setting_page/device_sessions_page.dart';

/// ตั้งค่าบัญชี
///
/// [embedded] = แสดงเป็นแท็บในหน้าแรก (แตะ "ตั้งค่า" บนแถบล่าง) แถบล่างยังอยู่ ไม่มีปุ่มย้อนกลับ
class SettingPage extends StatefulWidget {
  const SettingPage({super.key, this.embedded = false});

  final bool embedded;

  @override
  _SettingPageState createState() => _SettingPageState();
}

class _SettingPageState extends State<SettingPage> with WidgetsBindingObserver {
  bool _isConsentGiven = false;
  bool _isLoggedIn = false;
  // ล็อกด้วย Face ID / ลายนิ้วมือ (BIO · ทาง cm-api) แสดงเฉพาะเครื่องที่สแกนได้
  bool _bioAvailable = false;
  bool _bioEnabled = false;
  String _bioLabel = 'Face ID / ลายนิ้วมือ';
  // อีเมลของบัญชี (EM · ทาง cm-api) แสดงสถานะยืนยัน
  String _email = '';
  bool _emailVerified = false;
  // รับข่าวสาร/โปรโมชัน (MK · ทาง cm-api · opt-out ค่าเริ่มต้นเปิด ตั้งแต่ 8 ธ.ค. 2026)
  bool _marketing = true;
  bool _marketingBusy = false;
  // สรุปประมูลใหม่รายวัน (DN · ทาง cm-api · ไม่ใช่การตลาด ค่าเริ่มต้นเปิด)
  bool _dailyNew = true;
  bool _dailyNewBusy = false;
  late AuthService _authService;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _authService = AuthService(baseUrl: Config.apiUrlotpsever);
    _checkLoginAndLoadData();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      // When app is resumed, check login status again to ensure UI is up to date
      _checkLoginAndLoadData();
    }
  }

  Future<void> _checkLoginAndLoadData() async {
    SharedPreferences prefs = await SharedPreferences.getInstance();
    String? token = prefs.getString('token');
    String? userId = prefs.getString('id');

    AppLog.d('--- [Settings Page] Checking Data ---');
    AppLog.d('Token from prefs: $token');
    AppLog.d('UserID from prefs: $userId');

    final bool loggedIn = userId != null && userId.isNotEmpty;

    String? fullName;

    if (loggedIn) {
      // If logged in, get user data from SharedPreferences
      fullName = prefs.getString('fullname');

      AppLog.d('FullName from prefs: $fullName');
    }

    var bioAvailable = false;
    var bioEnabled = false;
    var bioLabel = _bioLabel;
    if (loggedIn && CmApi.enabled) {
      final lock = BiometricLock.instance;
      bioAvailable = await lock.isAvailable();
      if (bioAvailable) {
        bioEnabled = await lock.isEnabled();
        bioLabel = await lock.label();
      }
    }

    final email = await CmAuthService.savedEmail();
    final marketing = await const ConsentService().marketingOptIn();
    final dailyNew = await const NotificationSettingsService().dailyNewCached();

    if (mounted) {
      setState(() {
        _email = email.email;
        _marketing = marketing;
        _dailyNew = dailyNew;
        _emailVerified = email.verified;
        _isLoggedIn = loggedIn;
        _isConsentGiven = prefs.getBool('userConsent') ?? loggedIn;
        _bioAvailable = bioAvailable;
        _bioEnabled = bioEnabled;
        _bioLabel = bioLabel;
      });
    }
    if (loggedIn && CmApi.enabled) _refreshNotificationSettings();
  }

  /// อ่านค่าล่าสุดจากเซิร์ฟเวอร์ (รับข่าวสาร + สรุปรายวัน) · ไม่สำเร็จใช้ค่าในเครื่องต่อเงียบๆ
  Future<void> _refreshNotificationSettings() async {
    try {
      final s = await const NotificationSettingsService().load();
      if (!mounted || _marketingBusy || _dailyNewBusy) return;
      setState(() {
        _dailyNew = s.dailyNew;
        _marketing = s.marketingOptIn;
      });
    } catch (error) {
      AppLog.w('อ่านค่าแจ้งเตือนจากเซิร์ฟเวอร์ไม่ได้: $error');
    }
  }

  /// สวิตช์สรุปประมูลใหม่รายวัน · ส่งเซิร์ฟเวอร์ก่อน ไม่สำเร็จคืนค่าเดิมและแจ้งข้อความ
  Future<void> _toggleDailyNew(bool value) async {
    setState(() {
      _dailyNew = value;
      _dailyNewBusy = true;
    });
    try {
      final saved = await const NotificationSettingsService().setDailyNew(value);
      if (!mounted) return;
      setState(() => _dailyNew = saved.dailyNew);
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text(saved.dailyNew ? 'เปิดสรุปประมูลใหม่รายวันแล้ว' : 'ปิดสรุปประมูลใหม่รายวันแล้ว'),
      ));
    } catch (error) {
      if (!mounted) return;
      setState(() => _dailyNew = !value);
      showAppError(context, error);
    } finally {
      if (mounted) setState(() => _dailyNewBusy = false);
    }
  }

  /// สวิตช์รับข่าวสาร/โปรโมชัน · ส่งเซิร์ฟเวอร์ก่อน ไม่สำเร็จคืนค่าเดิมและแจ้งข้อความ
  Future<void> _toggleMarketing(bool value) async {
    setState(() {
      _marketing = value;
      _marketingBusy = true;
    });
    try {
      final saved = await const ConsentService().setMarketing(value);
      if (!mounted) return;
      setState(() => _marketing = saved);
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text(saved ? 'เปิดรับข่าวสารและโปรโมชันแล้ว' : 'ปิดรับข่าวสารและโปรโมชันแล้ว'),
      ));
    } catch (error) {
      if (!mounted) return;
      setState(() => _marketing = !value);
      showAppError(context, error);
    } finally {
      if (mounted) setState(() => _marketingBusy = false);
    }
  }

  /// สวิตช์ล็อกด้วย Face ID / ลายนิ้วมือ · เปิดต้องสแกนผ่านก่อน 1 ครั้ง
  Future<void> _toggleBiometric(bool value) async {
    final lock = BiometricLock.instance;
    if (value && !await lock.authenticate('ยืนยันเพื่อเปิดใช้ $_bioLabel')) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text('สแกน $_bioLabel ไม่ผ่าน ยังไม่ได้เปิดใช้'),
      ));
      return;
    }
    await lock.setEnabled(value);
    if (!mounted) return;
    setState(() => _bioEnabled = value);
  }

  void _saveConsentStatus(bool value) async {
    SharedPreferences prefs = await SharedPreferences.getInstance();
    await prefs.setBool('userConsent', value);
    if (!mounted) return;
    setState(() {
      _isConsentGiven = value;
    });

    if (!value) {
      // ถอนความยินยอม = บันทึกการถอนบนเซิร์ฟเวอร์ (ทาง cm-api) แล้วออกจากระบบ
      await const ConsentService().decline();
      if (!mounted) return;

      setState(() {
        _isLoggedIn = false;
      });

      if (mounted) {
        Navigator.of(context).pushAndRemoveUntil(
          MaterialPageRoute(builder: (context) => loginEntryPage()),
          (Route<dynamic> route) => false,
        );
      }
    }
  }

  void _deleteAccount() async {
    SharedPreferences prefs = await SharedPreferences.getInstance();
    if (!mounted) return;
    String? userId = prefs.getString('id');
    String? phoneNumber = prefs.getString('phone');

    if (!_isLoggedIn || userId == null || userId.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text('ไม่พบข้อมูลการล็อกอิน กรุณาล็อกอินใหม่'),
      ));
      return;
    }

    if (CmApi.enabled) {
      // cm-api: ลบบัญชีด้วย token (บัญชีทดสอบก็ทางเดียวกัน เซิร์ฟเวอร์จัดการเอง)
      try {
        await const CmAuthService().deleteAccount();
      } catch (error) {
        if (mounted) showAppError(context, error);
        return;
      }
      if (!mounted) return;
      setState(() {
        _isLoggedIn = false;
      });
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text('บัญชีถูกลบเรียบร้อยแล้ว'),
        backgroundColor: context.bp.ok,
      ));
      Navigator.of(context).pushAndRemoveUntil(
        MaterialPageRoute(builder: (context) => loginEntryPage()),
        (Route<dynamic> route) => false,
      );
      return;
    }

    // สำหรับ Apple test account (demo) ให้ล้างข้อมูลและเด้งไปหน้า login โดยไม่เรียก API
    if (userId == 'APPLE_TEST_ID' || phoneNumber == '0001112345') {
      await const CmAuthService().signOut();
      if (!mounted) return;
      setState(() {
        _isLoggedIn = false;
      });

      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text('ออกจากระบบเรียบร้อยแล้ว'),
        backgroundColor: context.bp.ok,
      ));

      if (mounted) {
        Navigator.of(context).pushAndRemoveUntil(
          MaterialPageRoute(builder: (context) => loginEntryPage()),
          (Route<dynamic> route) => false,
        );
      }
      return;
    }

    final response = await _authService.deleteUser(customerId: userId);

    if (response != null && response['success'] == true) {
      await const CmAuthService().signOut();
      if (!mounted) return;
      setState(() {
        _isLoggedIn = false;
      });

      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text('บัญชีถูกลบเรียบร้อยแล้ว'),
        backgroundColor: context.bp.ok,
      ));

      if (mounted) {
        Navigator.of(context).pushAndRemoveUntil(
          MaterialPageRoute(builder: (context) => loginEntryPage()),
          (Route<dynamic> route) => false,
        );
      }
    } else {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text(response?['message'] ?? 'ไม่สามารถลบบัญชีได้ กรุณาลองใหม่'),
        backgroundColor: context.bp.bad,
      ));
    }
  }

  void _showDeleteConfirmationDialog() {
    showDialog(
      context: context,
      builder: (BuildContext context) => DeleteAccountConfirmDialog(onConfirm: _deleteAccount),
    );
  }

  void _showRevokeConsentDialog() {
    showDialog(
      context: context,
      builder: (BuildContext context) {
        return AlertDialog(
          title: Text('ยืนยันการยกเลิกการยินยอม'),
          content: Text(
              'การยกเลิกการยินยอมจะทำให้คุณออกจากระบบและล้างข้อมูลทั้งหมดที่จัดเก็บไว้ คุณต้องการดำเนินการต่อหรือไม่?'),
          actions: <Widget>[
            TextButton(
              child: Text('ยกเลิก'),
              onPressed: () {
                Navigator.of(context).pop();
              },
            ),
            TextButton(
              child: Text('ยืนยัน', style: TextStyle(color: context.bp.bad)),
              onPressed: () {
                Navigator.of(context).pop();
                _saveConsentStatus(false);
              },
            ),
          ],
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        automaticallyImplyLeading: !widget.embedded,
        title: Text('ตั้งค่าบัญชี'),
      ),
      body: Padding(
        padding: const EdgeInsets.all(16.0),
        child: ListView(
          children: [
            // รูปโปรไฟล์ (AV · ทาง cm-api) เพิ่ม/เปลี่ยน/ลบ
            if (_isLoggedIn && CmApi.enabled) ...[
              const ProfileAvatarCard(),
              SizedBox(height: 16),
            ],
            // Consent Switch
            Card(
              child: ListTile(
                leading: Icon(Icons.privacy_tip_outlined, color: context.bp.text),
                title: Text('ยินยอมในการเก็บข้อมูล',
                    style: TextStyle(fontWeight: FontWeight.bold, color: context.bp.text)),
                subtitle: Text(_isConsentGiven ? 'ยินยอมให้เก็บข้อมูลแล้ว' : 'ยังไม่ได้ให้ความยินยอม',
                    style: TextStyle(color: context.bp.muted)),
                trailing: Switch(
                  value: _isConsentGiven,
                  onChanged: (bool newValue) {
                    if (!newValue) {
                      _showRevokeConsentDialog();
                    } else {
                      _saveConsentStatus(newValue);
                    }
                  },
                ),
              ),
            ),
            SizedBox(height: 16),
            // เปลี่ยน PIN (CP · เฉพาะทาง cm-api ที่ login ด้วยเบอร์ + PIN)
            if (_isLoggedIn && CmApi.enabled) ...[
              Card(
                child: ListTile(
                  leading: Icon(Icons.pin_outlined, color: context.bp.text),
                  title: Text('เปลี่ยน PIN', style: TextStyle(color: context.bp.text, fontWeight: FontWeight.bold)),
                  subtitle: Text('PIN 6 หลักที่ใช้เข้าสู่ระบบ', style: TextStyle(color: context.bp.muted)),
                  onTap: () => Navigator.of(context)
                      .push(MaterialPageRoute(builder: (context) => const SetPinPage(mode: SetPinMode.change))),
                  contentPadding: EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                ),
              ),
              SizedBox(height: 16),
            ],
            // รับข่าวสาร/โปรโมชัน (MK · ทาง cm-api · opt-out: ค่าเริ่มต้นเปิดตามข้อตกลงการใช้งาน กดปิดเองได้) · แจ้งเตือนจำเป็นยังได้ตามปกติ
            if (_isLoggedIn && CmApi.enabled) ...[
              Card(
                key: const ValueKey('setting_marketing'),
                child: ListTile(
                  leading: Icon(Icons.campaign_outlined, color: context.bp.text),
                  title: Text('รับข่าวสารและโปรโมชัน',
                      style: TextStyle(color: context.bp.text, fontWeight: FontWeight.bold)),
                  subtitle: Text(
                      _marketing
                          ? 'เปิดอยู่ · รับแจ้งเตือนโปรโมชันและกิจกรรม (ค่าเริ่มต้นตามข้อตกลงการใช้งาน ปิดได้ทุกเมื่อ)'
                          : 'ปิดอยู่ · ยังได้แจ้งเตือนผลประมูล การอนุมัติ และข้อความตามปกติ',
                      style: TextStyle(color: context.bp.muted)),
                  trailing: Switch(value: _marketing, onChanged: _marketingBusy ? null : _toggleMarketing),
                  contentPadding: EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                ),
              ),
              SizedBox(height: 16),
              // สรุปประมูลใหม่รายวัน (DN · แยกจากรับข่าวสาร · ปิดรับข่าวสารแล้วยังได้สรุปนี้)
              Card(
                key: const ValueKey('setting_daily_new'),
                child: ListTile(
                  leading: Icon(Icons.today_outlined, color: context.bp.text),
                  title: Text('สรุปประมูลใหม่รายวัน',
                      style: TextStyle(color: context.bp.text, fontWeight: FontWeight.bold)),
                  subtitle: Text(
                      _dailyNew
                          ? 'เปิดอยู่ · แจ้งวันละครั้งเมื่อมีประมูลใหม่'
                          : 'ปิดอยู่ · ไม่รับสรุปประมูลใหม่รายวัน',
                      style: TextStyle(color: context.bp.muted)),
                  trailing: Switch(value: _dailyNew, onChanged: _dailyNewBusy ? null : _toggleDailyNew),
                  contentPadding: EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                ),
              ),
              SizedBox(height: 16),
            ],
            // อีเมลของฉัน (EM · ทาง cm-api) เพิ่ม/เปลี่ยน แล้วยืนยันด้วยรหัส 6 หลัก
            if (_isLoggedIn && CmApi.enabled) ...[
              Card(
                key: const ValueKey('setting_email_menu'),
                child: ListTile(
                  leading: Icon(_emailVerified ? Icons.mark_email_read_outlined : Icons.alternate_email,
                      color: context.bp.text),
                  title: Text('อีเมลของฉัน', style: TextStyle(color: context.bp.text, fontWeight: FontWeight.bold)),
                  subtitle: Text(
                      _email.isEmpty
                          ? 'ยังไม่มีอีเมล · เพิ่มไว้ใช้เข้าสู่ระบบและกู้ PIN'
                          : _emailVerified
                              ? '$_email · ยืนยันแล้ว'
                              : '$_email · ยังไม่ยืนยัน',
                      style: TextStyle(color: _email.isNotEmpty && !_emailVerified ? context.bp.warn : context.bp.muted)),
                  trailing: Icon(Icons.chevron_right, color: context.bp.faint),
                  onTap: () async {
                    await Navigator.of(context)
                        .push(MaterialPageRoute(builder: (context) => const EmailSettingsPage()));
                    _checkLoginAndLoadData();
                  },
                  contentPadding: EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                ),
              ),
              SizedBox(height: 16),
            ],
            // เครื่องที่เข้าสู่ระบบ (DV · ทาง cm-api) ดู/ยกเลิกเครื่องอื่น และออกจากระบบทุกเครื่อง
            if (_isLoggedIn && CmApi.enabled) ...[
              Card(
                key: const ValueKey('setting_devices_menu'),
                child: ListTile(
                  leading: Icon(Icons.devices_outlined, color: context.bp.text),
                  title: Text('เครื่องที่เข้าสู่ระบบ',
                      style: TextStyle(color: context.bp.text, fontWeight: FontWeight.bold)),
                  subtitle: Text('ดูและออกจากระบบเครื่องอื่น', style: TextStyle(color: context.bp.muted)),
                  trailing: Icon(Icons.chevron_right, color: context.bp.faint),
                  onTap: () => Navigator.of(context)
                      .push(MaterialPageRoute(builder: (context) => const DeviceSessionsPage())),
                  contentPadding: EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                ),
              ),
              SizedBox(height: 16),
            ],
            // ล็อกแอปด้วย Face ID / ลายนิ้วมือ (BIO · ค่าเริ่มต้นปิด)
            if (_isLoggedIn && CmApi.enabled && _bioAvailable) ...[
              Card(
                key: const ValueKey('setting_biometric'),
                child: ListTile(
                  leading: Icon(Icons.fingerprint, color: context.bp.text),
                  title: Text('เข้าแอปด้วย $_bioLabel',
                      style: TextStyle(color: context.bp.text, fontWeight: FontWeight.bold)),
                  subtitle: Text(
                      _bioEnabled ? 'เปิดแอปต้องสแกนก่อน สแกนไม่ผ่านใช้เบอร์ + PIN' : 'ปิดอยู่ · เปิดแอปเข้าได้เลย',
                      style: TextStyle(color: context.bp.muted)),
                  trailing: Switch(
                    value: _bioEnabled,
                    onChanged: _toggleBiometric,
                  ),
                  contentPadding: EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                ),
              ),
              SizedBox(height: 16),
            ],
            // Delete Account
            Card(
              child: ListTile(
                leading: Icon(Icons.delete_forever, color: context.bp.bad),
                title: Text('ลบบัญชี', style: TextStyle(color: context.bp.bad, fontWeight: FontWeight.bold)),
                subtitle: Text(DeleteAccountConfirmDialog.menuSubtitle, style: TextStyle(color: context.bp.muted)),
                onTap: _showDeleteConfirmationDialog,
                contentPadding: EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              ),
            ),
            SizedBox(height: 16),
            // Logout (optional)
            if (_isLoggedIn)
              Card(
                child: ListTile(
                  leading: Icon(Icons.logout, color: context.bp.text),
                  title: Text('ออกจากระบบ', style: TextStyle(color: context.bp.text, fontWeight: FontWeight.bold)),
                  onTap: () async {
                    await const CmAuthService().signOut();
                    if (context.mounted) {
                      Navigator.of(context).pushAndRemoveUntil(
                        MaterialPageRoute(builder: (context) => loginEntryPage()),
                        (Route<dynamic> route) => false,
                      );
                    }
                  },
                  contentPadding: EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                ),
              ),
            SizedBox(height: 16),
            // ธีมของแอป (เลือกเองได้ 4 แบบ หรือใช้ค่าเริ่มต้นที่ผู้ดูแลตั้ง)
            ListenableBuilder(
              listenable: ThemeController.of(context),
              builder: (context, _) => Card(
                key: const ValueKey('setting_theme_menu'),
                child: ListTile(
                  leading: Icon(Icons.palette_outlined, color: context.bp.text),
                  title: Text('ธีมของแอป', style: TextStyle(fontWeight: FontWeight.bold, color: context.bp.text)),
                  subtitle: Text(_themeSubtitle(context), style: TextStyle(color: context.bp.muted)),
                  trailing: Icon(Icons.chevron_right, color: context.bp.faint),
                  onTap: () =>
                      Navigator.of(context).push(MaterialPageRoute(builder: (context) => const ThemePickerPage())),
                  contentPadding: EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                ),
              ),
            ),
            SizedBox(height: 16),
            // เอกสารกฎหมาย (เปิดหน้าเว็บของ cm-api · ดูได้แม้ยังไม่ login)
            for (final (doc, icon) in const [
              (LegalLinks.terms, Icons.description_outlined),
              (LegalLinks.privacy, Icons.policy_outlined),
            ]) ...[
              Card(
                key: ValueKey('setting_legal_$doc'),
                child: ListTile(
                  leading: Icon(icon, color: context.bp.text),
                  title: Text(LegalLinks.labels[doc]!,
                      style: TextStyle(fontWeight: FontWeight.bold, color: context.bp.text)),
                  trailing: Icon(Icons.open_in_new, color: context.bp.faint),
                  onTap: () => LegalLinks.open(context, doc),
                  contentPadding: EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                ),
              ),
              SizedBox(height: 8),
            ],
          ],
        ),
      ),
    );
  }

  /// ข้อความใต้เมนูธีม: ธีมที่ใช้อยู่ และมาจากไหน
  String _themeSubtitle(BuildContext context) {
    final themes = ThemeController.of(context);
    return themes.userChoice == null ? 'ใช้ค่าเริ่มต้นของระบบ (${themes.systemDefault.label})' : themes.effective.label;
  }
}
