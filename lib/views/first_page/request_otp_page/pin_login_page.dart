// หน้าแรกของทาง cm-api: login ด้วยเบอร์ + PIN 6 หลัก (ขั้น 2 · กล่อง A T BIO ME HP SP C PL PF PK XD)
// หรืออีเมลที่ยืนยันแล้ว + PIN (กล่อง EL) · ลืม PIN ทางอีเมล (EF)
// OTP ใช้แค่ตอนสมัครและลืม PIN เพื่อประหยัด SMS · ทางเดิม (HR-API) ยังใช้ RequestOtpLoginPage
import 'dart:async';
import 'package:e_auction/theme/bid_palette.dart';

import 'package:flutter/material.dart';
import 'package:e_auction/views/first_page/widgets/brand_splash.dart';

import 'package:e_auction/core/app_error.dart';
import 'package:e_auction/core/app_log.dart';
import 'package:e_auction/core/biometric_lock.dart';
import 'package:e_auction/core/cm_api.dart';
import 'package:e_auction/services/auth_service/cm_auth_service.dart';
import 'package:e_auction/theme/app_theme.dart';
import 'package:e_auction/utils/user_data_manager.dart';
import 'package:e_auction/views/first_page/home_screen.dart';
import 'package:e_auction/views/first_page/request_otp_page/email_pin_reset_page.dart';
import 'package:e_auction/views/first_page/request_otp_page/pin_widgets.dart';
import 'package:e_auction/views/first_page/request_otp_page/request_otp_login.dart';
import 'package:e_auction/views/first_page/request_otp_page/set_pin_page.dart';
import 'package:e_auction/widgets/app_version_text.dart';

/// หน้า login ที่ทุกจุดของแอปใช้ (เปิดแอป, ออกจากระบบ, ไม่ยอมรับ PDPA)
/// ทาง cm-api = เบอร์ + PIN · ทางเดิม (build ที่ไม่ได้ใส่ CM_API_BASE) = หน้า OTP เดิม
Widget loginEntryPage() => CmApi.enabled ? const PinLoginPage() : RequestOtpLoginPage();

class PinLoginPage extends StatefulWidget {
  const PinLoginPage({super.key});

  /// ชวนตั้ง PIN ไปแล้วในรอบเปิดแอปนี้ (ถามครั้งเดียวต่อรอบ · ปิดแอปแล้วเปิดใหม่จะถามอีก)
  static bool pinPromptShown = false;

  @override
  State<PinLoginPage> createState() => _PinLoginPageState();
}

class _PinLoginPageState extends State<PinLoginPage> {
  final CmAuthService _auth = const CmAuthService();
  final TextEditingController _phone = TextEditingController();
  final TextEditingController _pin = TextEditingController();
  final TextEditingController _email = TextEditingController();
  bool _useEmail = false; // เข้าด้วยอีเมล + PIN แทนเบอร์

  bool _checking = true; // กำลังตรวจ token ตอนเปิดแอป
  bool _busy = false;
  String? _error;
  String? _notice;
  bool _showForgotHint = false;
  int _lockLeft = 0; // วินาทีที่ยังถูกล็อก (PIN_LOCKED)
  String? _bioLabel; // มีค่า = สแกน Face ID / ลายนิ้วมือไม่ผ่าน มีปุ่มให้ลองใหม่ (token ยังอยู่)
  Timer? _lockTimer;

  @override
  void initState() {
    super.initState();
    _startup();
  }

  @override
  void dispose() {
    _lockTimer?.cancel();
    _phone.dispose();
    _pin.dispose();
    _email.dispose();
    super.dispose();
  }

  /// เปิดแอป: กรอกเบอร์ล่าสุดไว้ให้ แล้วตรวจ token (T → ME)
  Future<void> _startup() async {
    final last = await _auth.lastPhone();
    if (last != null && _phone.text.isEmpty) _phone.text = last;
    final lastEmail = await _auth.lastEmail();
    if (lastEmail != null && _email.text.isEmpty) _email.text = lastEmail;
    _useEmail = lastEmail != null && await _auth.lastUsedEmail();

    final state = await _auth.tokenState();
    if (!mounted) return;
    if (state != true) {
      setState(() {
        _checking = false;
        // อ่านที่เก็บของเครื่องไม่ได้: token อาจยังอยู่ จึงไม่พาไปขอ OTP ให้เข้าด้วย PIN แทน
        if (state == null) _notice = 'อ่านข้อมูลเข้าสู่ระบบในเครื่องไม่ได้ กรุณาเข้าด้วยเบอร์และ PIN';
      });
      return;
    }

    // BIO: เปิดล็อกด้วย Face ID / ลายนิ้วมือไว้ ต้องสแกนผ่านก่อนใช้ token · ไม่ผ่านให้เข้าด้วยเบอร์ + PIN
    if (await BiometricLock.instance.isEnabled()) {
      if (!await _unlockBiometric()) return;
    }
    await _checkAccount();
  }

  /// BIO: สแกนก่อนเข้า · true = ผ่าน · false = อยู่หน้าเบอร์ + PIN (กรอกเบอร์ล่าสุดไว้แล้ว)
  Future<bool> _unlockBiometric() async {
    final lock = BiometricLock.instance;
    final label = await lock.label();
    if (!await lock.isAvailable()) {
      // ปิด Face ID / ลบลายนิ้วมือในเครื่องไปแล้ว: ปิดการล็อก แล้วให้ยืนยันด้วย PIN แทน (ไม่ข้ามด่าน)
      await lock.setEnabled(false);
      if (!mounted) return false;
      setState(() {
        _checking = false;
        _bioLabel = null;
        _notice = 'ใช้ $label ในเครื่องนี้ไม่ได้แล้ว ปิดการล็อกด้วย $label แล้ว กรุณาเข้าด้วยเบอร์และ PIN';
      });
      return false;
    }
    final ok = await lock.authenticate('ยืนยันตัวตนเพื่อเข้า BidDee');
    if (!mounted) return false;
    if (!ok) {
      setState(() {
        _checking = false;
        _bioLabel = label;
        _notice = 'สแกน $label ไม่ผ่าน กดสแกนอีกครั้ง หรือเข้าด้วยเบอร์และ PIN';
      });
    }
    return ok;
  }

  /// กดปุ่มสแกนอีกครั้งจากหน้าเบอร์ + PIN
  Future<void> _retryBiometric() async {
    final ok = await BiometricLock.instance.authenticate('ยืนยันตัวตนเพื่อเข้า BidDee');
    if (!mounted || !ok) return;
    setState(() {
      _checking = true;
      _bioLabel = null;
      _notice = null;
    });
    await _checkAccount();
  }

  /// ME → H1 / X1 / X2 / OFF / HP
  Future<void> _checkAccount() async {
    var hasPin = true;
    try {
      hasPin = await _auth.refreshMe();
    } catch (error) {
      final appError = AppError.from(error);
      final rejected = appError.kind == AppErrorKind.notLoggedIn ||
          appError.code == 'ACCOUNT_DELETED' ||
          appError.code == 'ACCOUNT_SUSPENDED';
      if (rejected) {
        // token หมดอายุ/ถูกเพิกถอน หรือบัญชีถูกลบ/ระงับ: ล้างข้อมูล อยู่หน้า login (X1 / X2)
        await _auth.logout();
        await UserDataManager.clearUserData();
        if (!mounted) return;
        setState(() {
          _checking = false;
          if (appError.kind != AppErrorKind.notLoggedIn) _error = appError.message;
        });
        return;
      }
      // เน็ตไม่ได้หรือเซิร์ฟเวอร์ขัดข้อง: เข้าหน้าแรกด้วยข้อมูลเดิมในเครื่อง (OFF)
      AppLog.w('ตรวจบัญชีตอนเปิดแอปไม่สำเร็จ ใช้ข้อมูลเดิม: ${appError.kind.name}');
    }
    if (!mounted) return;
    // HP: login ค้างอยู่แต่บัญชียังไม่มี PIN → SP ชวนตั้ง (ไม่ต้องขอ OTP) กดข้ามได้ ครั้งเดียวต่อรอบเปิดแอป
    if (!hasPin && !PinLoginPage.pinPromptShown) {
      PinLoginPage.pinPromptShown = true;
      final setNow = await _askSetPin();
      if (!mounted) return;
      if (setNow) {
        Navigator.of(context).pushAndRemoveUntil(
          MaterialPageRoute(builder: (context) => const SetPinPage(mode: SetPinMode.first)),
          (route) => false,
        );
        return;
      }
    }
    _goHome();
  }

  /// SP: ป๊อปอัปชวนตั้ง PIN · true = ไปหน้าตั้ง PIN · false/ปิด = ไว้ทีหลัง
  Future<bool> _askSetPin() async {
    final result = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('ตั้ง PIN ไว้เข้าสู่ระบบ'),
        content: const Text('ตั้ง PIN 6 หลักไว้ ครั้งหน้าเข้าด้วยเบอร์ + PIN ได้เลย ไม่ต้องรอรหัส SMS'),
        actions: [
          TextButton(onPressed: () => Navigator.of(context).pop(false), child: const Text('ไว้ทีหลัง')),
          ElevatedButton(onPressed: () => Navigator.of(context).pop(true), child: const Text('ตั้ง PIN')),
        ],
      ),
    );
    return result == true;
  }

  void _goHome() {
    Navigator.of(context).pushAndRemoveUntil(
      MaterialPageRoute(builder: (context) => HomeScreen()),
      (route) => false,
    );
  }

  /// กด "เข้าสู่ระบบ" (C → PL)
  Future<void> _submit() async {
    FocusScope.of(context).unfocus();
    final phone = _phone.text.trim();
    final email = _email.text.trim();
    final pin = _pin.text.trim();
    if (_useEmail && !CmAuthService.isValidEmail(email)) {
      setState(() => _error = 'กรุณากรอกอีเมลให้ถูกต้อง เช่น name@example.com');
      return;
    }
    if (!_useEmail && !CmAuthService.isValidPhone(phone)) {
      setState(() => _error = 'กรุณากรอกเบอร์มือถือ 10 หลัก (ขึ้นต้นด้วย 06 08 หรือ 09)');
      return;
    }
    if (!RegExp(r'^\d{6}$').hasMatch(pin)) {
      setState(() => _error = 'กรุณากรอก PIN 6 หลัก');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
      _notice = null;
      _showForgotHint = false;
    });
    try {
      if (_useEmail) {
        await _auth.loginWithEmail(email, pin);
      } else {
        await _auth.loginWithPin(phone, pin);
      }
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('เข้าสู่ระบบสำเร็จ')));
      _goHome();
    } catch (error) {
      if (!mounted) return;
      _pin.clear();
      _showError(AppError.from(error));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  /// PF / PK / XD และข้อผิดพลาดอื่น
  void _showError(AppError error) {
    switch (error.code) {
      case 'PIN_INVALID':
        // เซิร์ฟเวอร์ใช้ข้อความเดียวกันทั้งเบอร์ไม่มีบัญชี ยังไม่ตั้ง PIN และ PIN ผิด
        var text = error.message;
        final left = error.attemptsLeft;
        if (left != null && !text.contains('เหลือ')) text = '$text (เหลืออีก $left ครั้ง)';
        setState(() {
          _error = text;
          _showForgotHint = true;
        });
        return;
      case 'PIN_LOCKED':
        setState(() {
          _error = error.message;
          _showForgotHint = true;
        });
        _startLock(error.waitFor ?? const Duration(minutes: 15));
        return;
      case 'VALIDATION_ERROR':
        setState(() => _error = error.fieldError('phone') ??
            error.fieldError('identifier') ??
            error.fieldError('pin') ??
            error.message);
        return;
    }
    // ACCOUNT_SUSPENDED / ACCOUNT_DELETED (XD), ถี่เกิน, เน็ตหลุด: แสดงข้อความ (มีเวลารอก็บอก)
    final wait = error.waitFor;
    setState(() => _error =
        wait == null ? error.message : '${error.message} (ลองใหม่ได้ใน ${wait.inSeconds} วินาที)');
  }

  void _startLock(Duration wait) {
    _lockTimer?.cancel();
    setState(() => _lockLeft = wait.inSeconds);
    _lockTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (!mounted) return timer.cancel();
      setState(() {
        _lockLeft--;
        if (_lockLeft <= 0) {
          _lockLeft = 0;
          _error = null;
          timer.cancel();
        }
      });
    });
  }

  String get _lockText {
    final m = _lockLeft ~/ 60;
    final s = (_lockLeft % 60).toString().padLeft(2, '0');
    return 'ลองใหม่ได้ใน $m:$s นาที หรือกด "ลืม PIN" เพื่อปลดล็อกด้วย${_useEmail ? 'รหัสทางอีเมล' : ' OTP'}';
  }

  /// ลืม PIN: แท็บอีเมล → รหัสทางอีเมล (EF) · แท็บเบอร์ → OTP
  void _forgotPin() {
    if (!_useEmail) return _openOtp(OtpMode.forgotPin);
    final email = _email.text.trim();
    Navigator.of(context).push(MaterialPageRoute(
      builder: (context) => EmailPinResetPage(initialEmail: email.isEmpty ? null : email),
    ));
  }

  /// สลับเบอร์ / อีเมล (ล้างข้อความผิดและ PIN ที่กรอกค้าง)
  void _switchMethod(bool email) {
    setState(() {
      _useEmail = email;
      _error = null;
      _showForgotHint = false;
      _pin.clear();
    });
  }

  /// ไปทาง OTP (OC) · ส่งเบอร์ที่กรอกไว้ไปด้วย
  void _openOtp(OtpMode mode) {
    final phone = _phone.text.trim();
    Navigator.of(context).push(MaterialPageRoute(
      builder: (context) => RequestOtpLoginPage(mode: mode, initialPhone: phone.isEmpty ? null : phone),
    ));
  }

  @override
  Widget build(BuildContext context) {
    final color = context.customTheme.primaryColor;
    final locked = _lockLeft > 0;
    // กำลังตรวจ token ตอนเปิดแอป: หน้าโหลดมีโลโก้บนพื้นสีธีม (ต่อจากหน้าเปิดของเครื่อง)
    if (_checking) return const BrandSplash();
    return Scaffold(
      backgroundColor: context.bp.surface,
      body: SafeArea(
        child: GestureDetector(
          onTap: () => FocusScope.of(context).unfocus(),
          child: ListView(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  children: [
                    const SizedBox(height: 40),
                    Text(
                      AppTheme.appTitle,
                      textAlign: TextAlign.center,
                      style: TextStyle(fontSize: 60, fontWeight: FontWeight.bold, color: color),
                    ),
                    const SizedBox(height: 10),
                    Text('เข้าสู่ระบบ', textAlign: TextAlign.center, style: TextStyle(fontSize: 18, color: color)),
                    const SizedBox(height: 40),
                    LoginMethodToggle(useEmail: _useEmail, enabled: !_busy, onChanged: _switchMethod),
                    const SizedBox(height: 16),
                    AutofillGroup(
                        child: _useEmail
                            ? EmailTextField(controller: _email, enabled: !_busy)
                            : PhoneTextField(controller: _phone, enabled: !_busy)),
                    const SizedBox(height: 12),
                    PinTextField(
                      controller: _pin,
                      label: 'PIN 6 หลัก',
                      enabled: !_busy && !locked,
                      onSubmitted: (_) => locked ? null : _submit(),
                    ),
                    if (_error != null) LoginMessage(_error!),
                    if (locked) LoginMessage(_lockText),
                    if (_notice != null) LoginMessage(_notice!, isError: false),
                    if (_bioLabel != null) ...[
                      const SizedBox(height: 8),
                      OutlinedButton.icon(
                        onPressed: _busy ? null : _retryBiometric,
                        icon: Icon(Icons.fingerprint, color: color),
                        label: Text('สแกน $_bioLabel อีกครั้ง', style: TextStyle(color: color)),
                      ),
                    ],
                    if (_showForgotHint && !locked)
                      LoginMessage(
                          _useEmail
                              ? 'จำ PIN ไม่ได้ กด "ลืม PIN" · อีเมลต้องยืนยันในหน้าตั้งค่าก่อนจึงใช้เข้าสู่ระบบได้'
                              : 'จำ PIN ไม่ได้ กด "ลืม PIN" · ยังไม่เคยสมัครหรือยังไม่ได้ตั้ง PIN กด "สมัคร / เข้าด้วย OTP"',
                          isError: false),
                    const SizedBox(height: 16),
                    LoginButton(label: 'เข้าสู่ระบบ', busy: _busy, onPressed: locked ? null : _submit),
                    const SizedBox(height: 8),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        TextButton(
                          onPressed: _busy ? null : _forgotPin,
                          child: Text('ลืม PIN', style: TextStyle(color: color)),
                        ),
                        TextButton(
                          onPressed: _busy ? null : () => _openOtp(OtpMode.signup),
                          child: Text('สมัคร / เข้าด้วย OTP', style: TextStyle(color: color)),
                        ),
                      ],
                    ),
                    const SizedBox(height: 40),
                    Text(
                      'พัฒนาโดย บริษัท CLOUDMATE\nhttps://cloudmate-th.com/',
                      textAlign: TextAlign.center,
                      style: TextStyle(color: color, fontSize: 12),
                    ),
                    const SizedBox(height: 8),
                    const Center(child: AppVersionText(includeBuild: false)),
                    const SizedBox(height: 24),
                  ],
                ),
        ),
      ),
    );
  }
}
