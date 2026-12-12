// ขั้นตอนรหัสทางอีเมลที่ใช้ร่วมกัน: กรอกอีเมล → ขอรหัส 6 หลัก → กรอกรหัส → ยืนยัน (ทาง cm-api เท่านั้น)
// ใช้ในหน้า "ลืม PIN ทางอีเมล" (ไม่ต้อง login) และหน้า "อีเมลของฉัน" ในตั้งค่า (ต้อง login)
import 'dart:async';

import 'package:flutter/material.dart';

import 'package:e_auction/core/app_error.dart';
import 'package:e_auction/services/auth_service/cm_auth_service.dart';
import 'package:e_auction/theme/bid_palette.dart';
import 'package:e_auction/views/first_page/request_otp_page/pin_widgets.dart';

class EmailCodeFlow extends StatefulWidget {
  const EmailCodeFlow({
    super.key,
    required this.onRequest,
    required this.onVerify,
    required this.requestLabel,
    required this.sentMessage,
    this.initialEmail,
    this.verifyLabel = 'ยืนยันรหัส',
  });

  /// ขอรหัส (เรียก service) · โยน [AppError] เมื่อเซิร์ฟเวอร์ไม่รับ
  final Future<OtpRequest> Function(String email) onRequest;

  /// ยืนยันรหัส (เรียก service) · สำเร็จแล้วหน้าที่ใช้พาไปต่อเอง
  final Future<void> Function(String email, String code, String ref) onVerify;

  final String requestLabel;
  final String verifyLabel;

  /// ข้อความหลังขอรหัส (เช่น "ส่งรหัสไปที่ ... แล้ว")
  final String Function(String email, OtpRequest request) sentMessage;
  final String? initialEmail;

  @override
  State<EmailCodeFlow> createState() => _EmailCodeFlowState();
}

class _EmailCodeFlowState extends State<EmailCodeFlow> {
  final TextEditingController _email = TextEditingController();
  final TextEditingController _code = TextEditingController();
  OtpRequest? _request;
  String _sentTo = '';
  bool _busy = false;
  String? _error;
  int _resendLeft = 0;
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _email.text = widget.initialEmail ?? '';
  }

  @override
  void dispose() {
    _timer?.cancel();
    _email.dispose();
    _code.dispose();
    super.dispose();
  }

  void _countdown(int seconds) {
    _timer?.cancel();
    setState(() => _resendLeft = seconds);
    _timer = Timer.periodic(const Duration(seconds: 1), (t) {
      if (!mounted) return t.cancel();
      setState(() {
        _resendLeft--;
        if (_resendLeft <= 0) {
          _resendLeft = 0;
          t.cancel();
        }
      });
    });
  }

  Future<void> _requestCode() async {
    FocusScope.of(context).unfocus();
    final email = _email.text.trim().toLowerCase();
    if (!CmAuthService.isValidEmail(email)) {
      setState(() => _error = 'กรุณากรอกอีเมลให้ถูกต้อง เช่น name@example.com');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final request = await widget.onRequest(email);
      if (!mounted) return;
      setState(() {
        _request = request;
        _sentTo = email;
        _code.clear();
      });
      _countdown(request.resendIn);
    } catch (error) {
      if (!mounted) return;
      final e = AppError.from(error);
      final wait = e.waitFor;
      setState(() => _error = e.fieldError('email') ??
          (wait == null ? e.message : '${e.message} (ลองใหม่ได้ใน ${wait.inSeconds} วินาที)'));
      if (wait != null && _request != null) _countdown(wait.inSeconds);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _verify() async {
    FocusScope.of(context).unfocus();
    final request = _request;
    if (request == null) return;
    final code = _code.text.trim();
    if (code.length != request.length) {
      setState(() => _error = 'กรุณากรอกรหัส ${request.length} หลักจากอีเมล');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await widget.onVerify(_sentTo, code, request.ref);
    } catch (error) {
      if (!mounted) return;
      final e = AppError.from(error);
      _code.clear();
      var text = e.fieldError('code') ?? e.message;
      final left = e.attemptsLeft;
      // เซิร์ฟเวอร์มักบอกจำนวนครั้งในข้อความแล้ว ("ลองได้อีก N ครั้ง") ไม่ต้องต่อซ้ำ
      if (e.code == 'EMAIL_CODE_INVALID' && left != null && left > 0 && !text.contains('ครั้ง')) {
        text = '$text (เหลืออีก $left ครั้ง)';
      }
      if (e.code == 'EMAIL_CODE_EXPIRED' || e.code == 'EMAIL_CODE_TOO_MANY_ATTEMPTS') {
        text = '$text กด "ส่งรหัสใหม่" เพื่อรับรหัสใหม่';
        _timer?.cancel();
        _resendLeft = 0;
      }
      setState(() => _error = text);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _editEmail() {
    _timer?.cancel();
    setState(() {
      _request = null;
      _resendLeft = 0;
      _error = null;
      _code.clear();
    });
  }

  @override
  Widget build(BuildContext context) {
    final request = _request;
    final color = context.bp.primary;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        EmailTextField(
          controller: _email,
          enabled: !_busy && request == null,
          onSubmitted: (_) => request == null ? _requestCode() : null,
        ),
        if (request == null) ...[
          if (_error != null) LoginMessage(_error!),
          const SizedBox(height: 12),
          LoginButton(label: widget.requestLabel, busy: _busy, onPressed: _requestCode),
        ] else ...[
          LoginMessage(
            '${widget.sentMessage(_sentTo, request)}${request.ref.isEmpty ? '' : ' (รหัสอ้างอิง ${request.ref})'}',
            isError: false,
          ),
          const SizedBox(height: 12),
          EmailCodeTextField(
            controller: _code,
            length: request.length,
            enabled: !_busy,
            onSubmitted: (_) => _verify(),
          ),
          if (_error != null) LoginMessage(_error!),
          const SizedBox(height: 12),
          LoginButton(label: widget.verifyLabel, busy: _busy, onPressed: _verify),
          const SizedBox(height: 4),
          // จอแคบ: ปุ่มส่งรหัสใหม่ขึ้นบรรทัดใหม่แทนการล้นจอ
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            children: [
              TextButton(
                onPressed: _busy ? null : _editEmail,
                child: Text('แก้อีเมล', style: TextStyle(color: color)),
              ),
              TextButton(
                onPressed: _busy || _resendLeft > 0 ? null : _requestCode,
                child: Text(_resendLeft > 0 ? 'ส่งรหัสใหม่ได้ใน $_resendLeft วินาที' : 'ส่งรหัสใหม่',
                    style: TextStyle(color: _resendLeft > 0 ? context.bp.muted : color)),
              ),
            ],
          ),
        ],
      ],
    );
  }
}
