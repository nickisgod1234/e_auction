
import 'package:flutter/material.dart';
import 'package:e_auction/theme/bid_palette.dart';
import 'package:flutter/services.dart';
import 'package:e_auction/views/config/config_prod.dart';
import 'dart:ui';
import 'dart:async';

import 'package:shared_preferences/shared_preferences.dart';
import 'package:e_auction/services/auth_service/auth_service.dart';
import 'package:e_auction/services/auth_service/cm_auth_service.dart';
import 'package:e_auction/core/app_error.dart';
import 'package:e_auction/core/cm_api.dart';
import 'package:e_auction/core/app_log.dart';
import 'package:e_auction/views/first_page/home_screen.dart';
import 'package:e_auction/views/first_page/request_otp_page/set_pin_page.dart';
import 'package:e_auction/theme/app_theme.dart';
import 'package:e_auction/utils/user_data_manager.dart';
import 'package:e_auction/widgets/app_version_text.dart';

part 'request_otp/legacy_login.dart';
part 'request_otp/otp_dialog.dart';

/// ทาง OTP ของ cm-api ที่เปิดจากหน้าเบอร์ + PIN (กล่อง OC)
enum OtpMode {
  /// สมัครสมาชิก / เข้าด้วย OTP (เครื่องที่ยังไม่มี PIN)
  signup,

  /// ลืม PIN หรือถูกล็อก: ยืนยัน OTP แล้วตั้ง PIN ใหม่
  forgotPin,
}

class RequestOtpLoginPage extends StatefulWidget {
  // ignore: prefer_const_constructors_in_immutables
  RequestOtpLoginPage({super.key, this.mode, this.initialPhone});

  /// null = หน้า login เดิม (ทางเดิม HR-API) · มีค่า = เปิดจากหน้าเบอร์ + PIN ของ cm-api
  final OtpMode? mode;

  /// เบอร์ที่กรอกไว้ในหน้าเบอร์ + PIN
  final String? initialPhone;

  @override
  _RequestOtpLoginPageState createState() => _RequestOtpLoginPageState();
}

class _RequestOtpLoginPageState extends State<RequestOtpLoginPage> {
  final TextEditingController _phoneController = TextEditingController();
  final TextEditingController _pinController = TextEditingController();
  final AuthService _authService = AuthService(baseUrl: Config.apiUrlotpsever);
  final CmAuthService _cmAuth = const CmAuthService();

  bool _isPhoneLoginMode = false; // ควบคุมการแสดง TextButton และปุ่มย้อนกลับ
  bool _isRequestEnabled = true; // ควบคุมการส่ง OTP
  int _countdown = 0; // ตัวนับเวลาขอ OTP ใหม่
  String _refno = ""; // เก็บ refno
  Timer? _timer;

  // ทาง cm-api: รหัสที่ขอไว้ล่าสุดเป็นของเบอร์ไหนและหมดอายุเมื่อไร
  // กรอกเบอร์เดิมซ้ำระหว่างที่รหัสยังใช้ได้ จะเปิดป๊อปอัปเดิมโดยไม่ขอ SMS ใหม่ (กล่อง OC)
  String _otpPhone = '';
  DateTime? _otpExpiresAt;
  final FocusNode _phoneFocus = FocusNode();
  
  // เก็บข้อมูลผู้ใช้จากขั้นตอน phone check
  Map<String, dynamic>? _userDataFromPhoneCheck;

  String _normalizePhoneNumber(String? raw) {
    if (raw == null) return '';
    final digitsOnly = raw.replaceAll(RegExp(r'\D'), '');
    if (digitsOnly.isEmpty) return '';
    if (digitsOnly.startsWith('0')) {
      return digitsOnly;
    }
    if (digitsOnly.length == 9) {
      return '0$digitsOnly';
    }
    return digitsOnly;
  }

  // Helper function to safely get string values from userData
  String _safeGetString(Map<String, dynamic> userData, String key) {
    final value = userData[key];
    if (value == null) return '';
    if (key == 'phone_number') {
      final normalized = _normalizePhoneNumber(value.toString());
      return normalized.isNotEmpty ? normalized : value.toString();
    }
    return value.toString();
  }

  void _startLoadingDialog(BuildContext context) {
    showDialog(
      context: context,
      barrierDismissible: false, // ไม่ให้ปิดโดยการกดที่พื้นที่ว่าง
      builder: (BuildContext context) {
        return Dialog(
          backgroundColor: context.bp.surface,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
          child: Padding(
            padding:
                const EdgeInsets.symmetric(vertical: 20.0, horizontal: 40.0),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                CircularProgressIndicator(),
                SizedBox(height: 20),
                Text(
                  'กำลังโหลด',
                  style: TextStyle(fontSize: 16, color: context.bp.text),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  void _stopLoadingDialog(BuildContext context) {
    Navigator.of(context, rootNavigator: true).pop(); // ปิด Dialog
  }

  Future<void> checkLoginStatus() async {
    final prefs = await SharedPreferences.getInstance();
    final phoneNumber = prefs.getString('phone_number');

    if (phoneNumber != null) {
      // ถ้ามีข้อมูล phone_number ให้แสดงหน้า RequestOtpLoginPage ตามปกติ
      AppLog.d('Phone number exists: $phoneNumber');
    } else {
      // ถ้าไม่มีข้อมูล ให้แสดงหน้า RequestOtpLoginPage ตามปกติ
      AppLog.d("No phone number found in SharedPreferences");
    }
  }

// ดึงข้อมูลผู้ใช้จาก Local Storage (Deprecated - ใช้ UserDataManager แทน)
  Future<Map<String, dynamic>> getUserData() async {
    return await UserDataManager.getUserData();
  }

// ลบข้อมูลผู้ใช้ (สำหรับกรณี Log Out) (Deprecated - ใช้ UserDataManager แทน)
  Future<void> clearUserData() async {
    await UserDataManager.clearUserData();
  }

  // ===== login ผ่าน cm-api (ขั้น 2) =====
  // ไม่เช็คเบอร์ก่อน (กันคนไล่เช็คว่าเบอร์ไหนเป็นสมาชิก) · สมาชิกใหม่กับเดิมใช้ทางเดียวกัน
  // บัญชีทดสอบรีวิวสโตร์ก็ทางนี้ เซิร์ฟเวอร์เป็นคนตั้ง · บันทึกลงเครื่องหลังยืนยันผ่านเท่านั้น

  Future<void> _submitPhoneCm(String phoneNumber) async {
    if (!CmAuthService.isValidPhone(phoneNumber)) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(_invalidMobileText)),
      );
      return;
    }
    // รหัสของเบอร์นี้ยังไม่หมดอายุ: เปิดป๊อปอัปเดิม ไม่ขอใหม่ (ประหยัด SMS)
    if (_hasLiveOtp(phoneNumber)) {
      _showOtpDialogWithResend();
      return;
    }
    _startLoadingDialog(context);
    try {
      final otp = await _cmAuth.requestOtp(phoneNumber);
      if (!mounted) return;
      _stopLoadingDialog(context);
      _applyOtp(phoneNumber, otp);
      ScaffoldMessenger.of(context).showSnackBar(
        otp.sent
            ? SnackBar(content: Text('ส่งรหัส OTP ไปที่เบอร์ของคุณแล้ว'), backgroundColor: context.bp.ok)
            : SnackBar(content: Text(_sameCodeText(otp))),
      );
      _showOtpDialogWithResend();
    } catch (error) {
      if (!mounted) return;
      _stopLoadingDialog(context);
      _handleOtpRequestError(error);
    }
  }

  static const String _invalidMobileText = 'กรุณากรอกเบอร์มือถือ 10 หลัก (ขึ้นต้นด้วย 06 08 หรือ 09)';

  /// sent=false: เซิร์ฟเวอร์ไม่ส่ง SMS ใหม่ ได้ ref เดิม
  String _sameCodeText(OtpRequest otp) =>
      'รหัสเดิมยังใช้ได้ (รหัสอ้างอิง ${otp.ref}) ไม่ได้ส่ง SMS ใหม่ ใช้รหัสจาก SMS ล่าสุด';

  /// เก็บ ref/เวลาหมดอายุของรหัส และนับถอยหลังปุ่มขอรหัสใหม่ตาม resend_in ของเซิร์ฟเวอร์
  void _applyOtp(String phone, OtpRequest otp) {
    setState(() {
      _refno = otp.ref;
      _otpPhone = phone;
      _otpExpiresAt = DateTime.now().add(Duration(seconds: otp.expiresIn));
    });
    _startCountdown(otp.resendIn);
  }

  bool _hasLiveOtp(String phone) =>
      _refno.isNotEmpty &&
      _otpPhone == phone &&
      _otpExpiresAt != null &&
      DateTime.now().isBefore(_otpExpiresAt!);

  /// OW: ขอรหัสไม่สำเร็จ แสดงข้อความจากเซิร์ฟเวอร์ ถ้าต้องรอ ให้ปุ่มขอรหัสใหม่นับถอยหลังตามจริง
  /// (TOO_MANY_REQUESTS / OTP_RESEND_COOLDOWN นับตาม retry_after · OTP_DAILY_LIMIT / SMS_PAUSED / SMS_SEND_FAILED แสดงข้อความ)
  void _handleOtpRequestError(Object error) {
    final appError = AppError.from(error);
    _showLoginError(appError);
    final wait = appError.waitFor;
    if (wait != null && (appError.code == 'OTP_RESEND_COOLDOWN' || appError.code == 'TOO_MANY_REQUESTS')) {
      _startCountdown(wait.inSeconds);
    }
  }

  /// ปิดป๊อปอัป OTP เพื่อแก้เบอร์ (ยังจำรหัสเดิมไว้ ถ้ากลับมาเบอร์เดิมจะไม่ขอ SMS ใหม่)
  void _editPhone() {
    _phoneFocus.requestFocus();
  }

  /// ข้อความในป๊อปอัป: ส่งรหัสไปเบอร์ไหน และรหัสอ้างอิง
  String get _otpInfo {
    final phone = _otpPhone.length == 10
        ? '${_otpPhone.substring(0, 3)}-xxx-${_otpPhone.substring(6)}'
        : _otpPhone;
    return 'ส่งรหัสไปที่ $phone\nรหัสอ้างอิง $_refno';
  }

  Future<void> _verifyCm(String phoneNumber, String code) async {
    if (code.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('กรุณากรอกรหัส OTP')),
      );
      return;
    }
    _startLoadingDialog(context);
    try {
      final result = await _cmAuth.verifyOtp(phoneNumber, code, ref: _refno);
      if (!mounted) return;
      _stopLoadingDialog(context);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(result.isNew ? 'สมัครสมาชิกสำเร็จ ยินดีต้อนรับ' : 'เข้าสู่ระบบสำเร็จ')),
      );
      // ลืม PIN → ตั้ง PIN ใหม่ (NP โหมด reset) · บัญชียังไม่มี PIN (สมัครใหม่) → ตั้ง PIN (NP) · มีแล้ว → หน้าแรก
      // ล้างหน้าเบอร์ + PIN ที่อยู่ข้างล่างด้วย กดย้อนกลับจะได้ไม่กลับไปหน้า login
      final Widget next = widget.mode == OtpMode.forgotPin
          ? const SetPinPage(mode: SetPinMode.reset)
          : result.hasPin
              ? HomeScreen()
              : const SetPinPage(mode: SetPinMode.first);
      Navigator.of(context).pushAndRemoveUntil(
        MaterialPageRoute(builder: (context) => next),
        (route) => false,
      );
    } catch (error) {
      if (!mounted) return;
      _stopLoadingDialog(context);
      final appError = AppError.from(error);
      if (appError.code == 'OTP_INVALID') {
        // รหัสผิดแต่ยังลองได้ เปิดช่องกรอกให้ใหม่
        _showLoginError(appError);
        _showOtpDialogWithResend();
        return;
      }
      if (appError.code == 'OTP_EXPIRED' || appError.code == 'OTP_TOO_MANY_ATTEMPTS') {
        // ต้องขอรหัสใหม่: เปิดป๊อปอัปอีกครั้งโดยปุ่ม "ขอรหัสใหม่" กดได้ทันที · รหัสเดิมใช้ไม่ได้แล้ว
        _timer?.cancel();
        setState(() {
          _isRequestEnabled = true;
          _countdown = 0;
          _otpExpiresAt = null;
        });
        _showLoginError(appError);
        _showOtpDialogWithResend();
        return;
      }
      _showLoginError(appError);
    }
  }

  /// แสดงข้อความจากเซิร์ฟเวอร์ (ภาษาไทยอยู่แล้ว) ถ้าขอถี่เกินบอกว่าต้องรอกี่วินาที
  /// (details.retry_after ก่อน แล้วค่อย header Retry-After)
  void _showLoginError(Object error) {
    final appError = AppError.from(error);
    final wait = appError.waitFor;
    final text = wait == null
        ? appError.message
        : '${appError.message} (ลองใหม่ได้ใน ${wait.inSeconds} วินาที)';
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(text), backgroundColor: context.bp.bad));
  }
  // ===== จบ login ผ่าน cm-api =====

  String get _modeTitle {
    switch (widget.mode) {
      case OtpMode.signup:
        return 'สมัครสมาชิก / เข้าด้วย OTP';
      case OtpMode.forgotPin:
        return 'ลืม PIN\nยืนยันเบอร์ด้วย OTP แล้วตั้ง PIN ใหม่';
      case null:
        return 'เข้าสู่ระบบ';
    }
  }

  /// ให้ส่วนที่แยกไป part file (extension) สั่งวาดใหม่ได้ (setState ใช้ได้เฉพาะในคลาส)
  void _update(VoidCallback fn) => setState(fn);

  @override
  void initState() {
    super.initState();
    if (widget.mode != null) {
      // เปิดจากหน้าเบอร์ + PIN: เข้าช่องกรอกเบอร์ทันที
      _isPhoneLoginMode = true;
      _phoneController.text = widget.initialPhone ?? '';
    }
    _checkSavedLogin(); // เพิ่มการตรวจสอบข้อมูลการล็อกอินที่บันทึกไว้
  }

  // เพิ่มเมธอดใหม่สำหรับตรวจสอบข้อมูลการล็อกอินที่บันทึกไว้
  Future<void> _checkSavedLogin() async {
    // ทาง cm-api ตรวจ token ที่หน้าเบอร์ + PIN (PinLoginPage) หน้านี้เป็นแค่ทาง OTP
    if (CmApi.enabled) return;
    final prefs = await SharedPreferences.getInstance();
    final phoneNumber = prefs.getString('phone_number');
    final token = prefs.getString('token_otp');
    final id = prefs.getString('id');
    final isdelete = prefs.getString('isdelete');

    // เช็คสถานะ isdelete ก่อน
    if (isdelete == 'true') {
      // ถ้าบัญชีถูกลบแล้ว ให้ล้างข้อมูลและไม่ให้เข้าสู่ระบบ
      await prefs.clear();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('บัญชีนี้ถูกลบแล้ว กรุณาติดต่อผู้ดูแลระบบ'),
          backgroundColor: context.bp.bad,
        ),
      );
      return;
    }

    if (phoneNumber != null && token != null && id != null) {
      if (!mounted) return;
      // ถ้ามีข้อมูลการล็อกอินที่บันทึกไว้ และบัญชีไม่ถูกลบ ให้ไปที่หน้า HomeScreenCM โดยตรง
      Navigator.pushReplacement(
        context,
        MaterialPageRoute(
          builder: (context) => HomeScreen(),
        ),
      );
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    _phoneFocus.dispose();
    _phoneController.dispose();
    _pinController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      resizeToAvoidBottomInset:
          true, // Ensures content resizes with the keyboard
      body: GestureDetector(
        onTap: () {
          // Hide the keyboard when tapping outside of a TextField
          FocusScope.of(context).unfocus();
        },
        child: SingleChildScrollView(
          child: ConstrainedBox(
            constraints: BoxConstraints(
              minHeight: MediaQuery.of(context).size.height,
            ),
            child: IntrinsicHeight(
              child: Stack(
                fit: StackFit.expand,
                children: [
                  // เอฟเฟกต์เบลอ
                  BackdropFilter(
                    filter: ImageFilter.blur(sigmaX: 10, sigmaY: 10),
                    child: Container(
                      color: context.bp.surface,
                    ),
                  ),

                  // เนื้อหาในหน้า
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 16.0),
                    // หัวข้อกับช่องกรอกอยู่ติดกันด้านบน ข้อความผู้พัฒนาอยู่ล่างสุด
                    // (เดิม spaceBetween ดันช่องกรอกลงกลางจอ ครึ่งจอบนว่าง · รายงานไล่ใช้แอป)
                    child: Column(
                      children: [
                        // โลโก้และข้อความด้านบน
                        Column(
                          children: [
                            SizedBox(height: MediaQuery.paddingOf(context).top + 56), // ระยะห่างด้านบน (เว้นแถบสถานะ)
                            Text(
                              AppTheme.appTitle,
                              style: TextStyle(
                                fontSize: 60,
                                fontWeight: FontWeight.bold,
                                color: context.customTheme.primaryColor,
                              ),
                            ),
                            SizedBox(height: 10),
                            Text(
                              _modeTitle,
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                fontSize: 18,
                                color: context.customTheme.primaryColor,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 40),

                        // ปุ่มและฟิลด์กรอกข้อมูล
                        Column(
                          children: [
                            if (!_isPhoneLoginMode) ...[
                              // ปุ่มล็อกอินด้วยเบอร์โทร
                              ElevatedButton.icon(
                                onPressed: () {
                                  setState(() {
                                    _isPhoneLoginMode = true;
                                  });
                                },
                                icon: const Icon(Icons.phone),
                                label: Text("ล็อกอินด้วยเบอร์โทร"),
                                style: ElevatedButton.styleFrom(
                                  minimumSize: Size(double.infinity, 50),
                                ),
                              ),
                              SizedBox(height: 10),
                            ],
                            if (_isPhoneLoginMode) ...[
                              TextField(
                                controller: _phoneController,
                                focusNode: _phoneFocus,
                                // กรอบ/พื้นมาจาก InputDecorationTheme ของธีม เหมือนช่องกรอกหน้าอื่น
                                decoration: const InputDecoration(
                                  labelText: 'กรอกเบอร์โทรศัพท์',
                                  prefixIcon: Icon(Icons.phone_iphone),
                                ),
                                keyboardType: TextInputType.phone,
                              ),
                              SizedBox(height: 10),
                              ElevatedButton(
                                onPressed: _submitPhoneNumber,
                                style: ElevatedButton.styleFrom(
                                  minimumSize: Size(double.infinity, 50),
                                ),
                                child: Text(widget.mode != null ? "ขอรหัส OTP" : "ตกลง"),
                              ),
                              if (_refno.isNotEmpty) ...[
                                SizedBox(height: 20),
                                Text(
                                  'REFNO: $_refno',
                                  style: TextStyle(
                                    fontSize: 18,
                                    fontWeight: FontWeight.bold,
                                    color: context.customTheme.primaryColor,
                                  ),
                                ),
                                SizedBox(height: 10),
                                // ลบปุ่มกรอก OTP ออก (ไม่ต้องให้ผู้ใช้กดเอง)
                              ],
                              SizedBox(height: 10),
                            ],
                          ],
                        ),
                        const Spacer(),
                        const SizedBox(height: 24),

                        // ข้อความเงื่อนไขการใช้งาน
                        Column(
                          children: [
                            Text(
                              "พัฒนาโดย บริษัท CLOUDMATE\n"
                              "https://cloudmate-th.com/",
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                color: context.customTheme.primaryColor,
                                fontSize: 12,
                              ),
                            ),
                            const SizedBox(height: 8),
                            const AppVersionText(includeBuild: false),
                            SizedBox(height: 40),
                          ],
                        ),
                      ],
                    ),
                  ),
                  // ปุ่มปิดมุมขวาบน: อยู่ใต้แถบสถานะ/Dynamic Island เสมอ (เดิม top: 40 คร่อมแถบสถานะ iOS แตะไม่ติด)
                  if (_isPhoneLoginMode)
                    Positioned(
                      top: MediaQuery.paddingOf(context).top + 4,
                      right: 8,
                      child: IconButton(
                        tooltip: 'ปิด',
                        onPressed: widget.mode != null ? () => Navigator.of(context).pop() : _resetToDefault,
                        icon: Icon(Icons.close, color: context.bp.isDark ? context.bp.accent : context.bp.primary, size: 28),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
