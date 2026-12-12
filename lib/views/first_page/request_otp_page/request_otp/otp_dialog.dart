// ป๊อปอัปกรอก OTP 5 หลัก ขอรหัสใหม่ และนับถอยหลัง (ใช้ทั้งทางเดิมและ cm-api) · แยกจากหน้าหลักใน L2
part of '../request_otp_login.dart';

extension _OtpDialog on _RequestOtpLoginPageState {
  Future<void> _requestNewOTP() async {
    if (!_isRequestEnabled) return;

    final phoneNumber = _phoneController.text;

    if (CmApi.enabled) {
      if (!CmAuthService.isValidPhone(phoneNumber)) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(_RequestOtpLoginPageState._invalidMobileText)),
        );
        return;
      }
      _startLoadingDialog(context);
      try {
        final otp = await _cmAuth.requestOtp(phoneNumber);
        if (!mounted) return;
        _stopLoadingDialog(context);
        _applyOtp(phoneNumber, otp);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(otp.sent ? 'ส่งรหัสใหม่แล้ว (รหัสอ้างอิง ${otp.ref})' : _sameCodeText(otp)),
          ),
        );
      } catch (error) {
        if (!mounted) return;
        _stopLoadingDialog(context);
        _handleOtpRequestError(error);
      }
      return;
    }

    if (phoneNumber.isEmpty || !RegExp(r'^[0-9]{10}$').hasMatch(phoneNumber)) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('กรุณากรอกเบอร์โทรศัพท์ให้ถูกต้อง')),
      );
      return;
    }

    _startLoadingDialog(context); // เริ่มแสดงสถานะโหลด
    final newRefno = await _authService.sendOtp(phoneNumber);
    if (!mounted) return;
    _stopLoadingDialog(context); // หยุดแสดงสถานะโหลด

    if (newRefno != null) {
      _update(() {
        _refno = newRefno['refno']; // อัปเดต refno ใหม่จาก API
      });

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('ส่งรหัส OTP อีกครั้งแล้ว (รหัสอ้างอิง $_refno)')),
      );
      _startCountdown();
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('ขอรหัสใหม่ไม่สำเร็จ กรุณาลองอีกครั้ง')),
      );
    }
  }

  void _resetToDefault() {
    _update(() {
      _isPhoneLoginMode = false;
      _refno = "";
      _phoneController.clear();
      _pinController.clear();
    });
  }

  // ===== เพิ่มฟังก์ชัน OTP Popup 5 หลัก =====
  // ปรับฟังก์ชัน showOtpDialog5Digits ให้รับ callback ขอ OTP ใหม่ และ state สำหรับ countdown
  Future<void> showOtpDialog5Digits(BuildContext context, void Function(String) onVerify, {
    required VoidCallback onRequestNewOtp,
    required bool isRequestEnabled,
    required int countdown,
    String? info,
    DateTime? expiresAt,
    VoidCallback? onEditPhone,
    bool autofill = false,
  }) async {
    final List<TextEditingController> controllers =
        List.generate(5, (_) => TextEditingController());
    final focusNodes = List.generate(5, (_) => FocusNode());

    void _onChanged(int idx, String value) {
      // รหัสทั้งชุดเข้ามาในช่องเดียว (กรอกอัตโนมัติจาก SMS หรือวาง): กระจายลงทีละช่อง
      if (value.length > 1) {
        final digits = value.replaceAll(RegExp(r'\D'), '');
        for (var i = 0; i < controllers.length; i++) {
          controllers[i].text = i < digits.length ? digits[i] : '';
        }
        final last = (digits.length.clamp(1, controllers.length)) - 1;
        focusNodes[last].requestFocus();
        return;
      }
      if (value.length == 1 && idx < 4) {
        focusNodes[idx + 1].requestFocus();
      }
      if (value.isEmpty && idx > 0) {
        focusNodes[idx - 1].requestFocus();
      }
    }

    // ใช้เวลารอจากหน้าหลัก (เดิมเริ่ม 60 วิเองทุกครั้ง แม้รหัสหมดอายุแล้วก็กดขอใหม่ไม่ได้)
    int localCountdown = isRequestEnabled ? 0 : countdown;
    bool localRequestEnabled = isRequestEnabled || countdown <= 0;
    Timer? timer;

    await showDialog(
      context: context,
      barrierDismissible: false,
      builder: (context) {
        return StatefulBuilder(
          builder: (context, setState) {
            // เริ่ม timer เฉพาะรอบแรก
            if (timer == null && !localRequestEnabled) {
              timer = Timer.periodic(Duration(seconds: 1), (t) {
                if (!context.mounted) return t.cancel(); // ป๊อปอัปปิดไปแล้ว
                if (localCountdown > 0) {
                  setState(() => localCountdown--);
                } else {
                  setState(() => localRequestEnabled = true);
                  t.cancel();
                }
              });
            }
            return AlertDialog(
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
              content: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.lock, size: 40, color: context.bp.muted),
                  SizedBox(height: 16),
                  Text('กรอกรหัส OTP 5 หลัก\nที่ได้รับทางข้อความ', textAlign: TextAlign.center),
                  // ทาง cm-api: บอกเบอร์ + รหัสอ้างอิง และเวลาที่รหัสยังใช้ได้
                  if (info != null) ...[
                    SizedBox(height: 8),
                    Text(info, textAlign: TextAlign.center, style: TextStyle(fontSize: 13, color: context.bp.muted)),
                  ],
                  if (expiresAt != null) _OtpExpiryText(expiresAt: expiresAt),
                  SizedBox(height: 16),
                  // ใน showOtpDialog5Digits ให้เปลี่ยน Container ของแต่ละ TextField เป็นแบบมีเงา ไม่มีขอบ
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: List.generate(5, (idx) {
                      return Container(
                        width: 36,
                        margin: EdgeInsets.symmetric(horizontal: 4),
                        decoration: BoxDecoration(
                          color: context.bp.surface,
                          borderRadius: BorderRadius.circular(8),
                          boxShadow: [
                            BoxShadow(
                              color: context.bp.isDark ? Colors.black45 : Colors.black12,
                              blurRadius: 6,
                              offset: Offset(0, 2),
                            ),
                          ],
                        ),
                        child: TextField(
                          controller: controllers[idx],
                          focusNode: focusNodes[idx],
                          // ช่องแรกรับรหัสจาก SMS อัตโนมัติ (iOS เต็ม · Android ผ่าน autofill/Gboard) จึงรับได้ทั้งชุด
                          maxLength: autofill && idx == 0 ? controllers.length : 1,
                          autofillHints: autofill && idx == 0 ? const [AutofillHints.oneTimeCode] : null,
                          inputFormatters: autofill ? [FilteringTextInputFormatter.digitsOnly] : null,
                          textAlign: TextAlign.center,
                          keyboardType: TextInputType.number,
                          decoration: InputDecoration(
                            counterText: '',
                            border: InputBorder.none,
                            focusedBorder: InputBorder.none,
                            enabledBorder: InputBorder.none,
                            contentPadding: EdgeInsets.zero,
                          ),
                          onChanged: (val) => _onChanged(idx, val),
                        ),
                      );
                    }),
                  ),
                  SizedBox(height: 20),
                  ElevatedButton(
                    onPressed: () {
                      final otp = controllers.map((c) => c.text).join();
                      timer?.cancel();
                      // ปิดป๊อปอัป OTP ก่อน แล้วจึงยืนยัน (⚠4: เดิมเปิดตัวโหลดก่อนแล้วสั่งปิด
                      // ป๊อปอัปบนสุด จึงไปปิดตัวโหลดแทน และตัวปิดโหลดไปปิดป๊อปอัป OTP แทน)
                      Navigator.of(context).pop();
                      onVerify(otp);
                    },
                    style: ElevatedButton.styleFrom(
                      minimumSize: Size(double.infinity, 44),
                    ),
                    child: Text('ยืนยันรหัส'),
                  ),
                  SizedBox(height: 10),
                  ElevatedButton(
                    onPressed: localRequestEnabled
                        ? () {
                            // ป๊อปอัปนี้ถูกปิดแล้วเปิดใหม่หลังขอรหัส เวลารอจึงมาจากหน้าหลัก
                            // (ทาง cm-api = resend_in / retry_after ของเซิร์ฟเวอร์ · เดิมตั้ง 60 วิตายตัวที่นี่)
                            // ไม่ setState ที่นี่: callback ปิดป๊อปอัปทันที ถ้าวาดใหม่ระหว่างปิดจะเริ่ม timer ค้าง
                            timer?.cancel();
                            onRequestNewOtp();
                          }
                        : null,
                    // ปุ่มรองของป๊อปอัป: กรอบสีธีม · ตอนรอนับถอยหลังใช้สีปิดใช้งานของธีม
                    style: ElevatedButton.styleFrom(
                      backgroundColor: context.bp.surfaceAlt,
                      foregroundColor: context.bp.isDark ? context.bp.accent : context.bp.primary,
                      minimumSize: Size(double.infinity, 44),
                    ),
                    child: Text(
                      localRequestEnabled
                          ? 'ขอรหัสใหม่'
                          : 'รอ $localCountdown s เพื่อขอใหม่ได้',
                    ),
                  ),
                  if (onEditPhone != null) ...[
                    SizedBox(height: 4),
                    TextButton(
                      onPressed: () {
                        timer?.cancel();
                        Navigator.of(context).pop();
                        onEditPhone();
                      },
                      child: Text('ปิด / แก้เบอร์โทร'),
                    ),
                  ],
                ],
              ),
            );
          },
        );
      },
    );
    timer?.cancel();
  }
  // ===== END เพิ่มฟังก์ชัน OTP Popup 5 หลัก =====

  // เพิ่ม callback สำหรับขอ OTP ใหม่และเปิด dialog ใหม่
  void _showOtpDialogWithResend() {
    showOtpDialog5Digits(
      context,
      (otp) {
        _pinController.text = otp;
        _verifyOTP();
      },
      onRequestNewOtp: () async {
        Navigator.of(context).pop(); // ปิด dialog เดิม
        await _requestNewOTP(); // ส่ง OTP ใหม่
        // รอ OTP ส่งเสร็จแล้วเปิด dialog ใหม่ (delay เล็กน้อยเพื่อให้ state หลักอัปเดต)
        Future.delayed(Duration(milliseconds: 300), () {
          if (!mounted) return;
          _showOtpDialogWithResend();
        });
      },
      isRequestEnabled: _isRequestEnabled,
      countdown: _countdown,
      info: CmApi.enabled && _refno.isNotEmpty ? _otpInfo : null,
      expiresAt: CmApi.enabled ? _otpExpiresAt : null,
      onEditPhone: CmApi.enabled ? _editPhone : null,
      autofill: CmApi.enabled,
    );
  }
}

/// เวลาที่รหัส OTP ยังใช้ได้ (ทาง cm-api) · ตัวนับหยุดเองเมื่อป๊อปอัปปิด
class _OtpExpiryText extends StatefulWidget {
  const _OtpExpiryText({required this.expiresAt});

  final DateTime expiresAt;

  @override
  State<_OtpExpiryText> createState() => _OtpExpiryTextState();
}

class _OtpExpiryTextState extends State<_OtpExpiryText> {
  Timer? _tick;

  @override
  void initState() {
    super.initState();
    _tick = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!mounted) return;
      setState(() {});
      if (!DateTime.now().isBefore(widget.expiresAt)) _tick?.cancel();
    });
  }

  @override
  void dispose() {
    _tick?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final left = widget.expiresAt.difference(DateTime.now()).inSeconds;
    final expired = left <= 0;
    final text = expired
        ? 'รหัสหมดอายุแล้ว กด "ขอรหัสใหม่"'
        : 'รหัสใช้ได้อีก ${left ~/ 60}:${(left % 60).toString().padLeft(2, '0')} นาที';
    return Padding(
      padding: const EdgeInsets.only(top: 6),
      child: Text(text,
          textAlign: TextAlign.center,
          style: TextStyle(fontSize: 13, color: expired ? context.bp.bad : context.bp.muted)),
    );
  }
}
