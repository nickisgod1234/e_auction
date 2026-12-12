// หน้าตั้ง PIN 6 หลัก (ทาง cm-api · ขั้น 2 · กล่อง NP NE NR SP CP · ชวนเปิด BIO หลังตั้งเสร็จ)
// PIN ส่งไปเซิร์ฟเวอร์อย่างเดียว ไม่ถูกเก็บในเครื่อง
import 'package:flutter/material.dart';
import 'package:e_auction/theme/bid_palette.dart';

import 'package:e_auction/core/app_error.dart';
import 'package:e_auction/core/biometric_lock.dart';
import 'package:e_auction/services/auth_service/cm_auth_service.dart';
import 'package:e_auction/theme/app_theme.dart';
import 'package:e_auction/views/first_page/home_screen.dart';
import 'package:e_auction/views/first_page/request_otp_page/pin_widgets.dart';

enum SetPinMode {
  /// ตั้งครั้งแรกหลังสมัคร/ยืนยัน OTP (บัญชียังไม่มี PIN)
  first,

  /// ลืม PIN: ตั้งใหม่หลังยืนยัน OTP ไม่ต้องใส่ PIN เดิม (ภายใน 30 นาที) · เครื่องอื่นถูกออกจากระบบ
  reset,

  /// เปลี่ยน PIN จากหน้าตั้งค่า: ต้องใส่ PIN เดิม · เครื่องอื่นไม่ถูกออก · เสร็จแล้วกลับหน้าตั้งค่า
  change,
}

class SetPinPage extends StatefulWidget {
  const SetPinPage({super.key, required this.mode});

  final SetPinMode mode;

  @override
  State<SetPinPage> createState() => _SetPinPageState();
}

class _SetPinPageState extends State<SetPinPage> {
  final CmAuthService _auth = const CmAuthService();
  final TextEditingController _pin = TextEditingController();
  final TextEditingController _confirm = TextEditingController();
  final TextEditingController _current = TextEditingController();

  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _pin.dispose();
    _confirm.dispose();
    _current.dispose();
    super.dispose();
  }

  bool get _reset => widget.mode == SetPinMode.reset;
  bool get _change => widget.mode == SetPinMode.change;

  String get _title {
    switch (widget.mode) {
      case SetPinMode.first:
        return 'ตั้ง PIN 6 หลัก';
      case SetPinMode.reset:
        return 'ตั้ง PIN ใหม่';
      case SetPinMode.change:
        return 'เปลี่ยน PIN';
    }
  }

  String get _intro {
    final String head;
    switch (widget.mode) {
      case SetPinMode.first:
        head = 'ครั้งหน้าเข้าสู่ระบบด้วยเบอร์ + PIN ได้เลย ไม่ต้องรอรหัส SMS';
      case SetPinMode.reset:
        head = 'ยืนยันเบอร์แล้ว ตั้ง PIN ใหม่ได้ภายใน 30 นาที\nเครื่องอื่นที่เข้าบัญชีนี้อยู่จะถูกออกจากระบบ';
      case SetPinMode.change:
        head = 'กรอก PIN เดิม แล้วตั้ง PIN ใหม่\nจำ PIN เดิมไม่ได้ ให้ออกจากระบบแล้วกด "ลืม PIN"';
    }
    return '$head\nห้ามใช้เลขซ้ำ เลขเรียง หรือ 6 ตัวท้ายของเบอร์โทร';
  }

  Future<void> _submit() async {
    FocusScope.of(context).unfocus();
    final pin = _pin.text.trim();
    final confirm = _confirm.text.trim();
    final current = _current.text.trim();
    if (_change && !RegExp(r'^\d{6}$').hasMatch(current)) {
      setState(() => _error = 'กรุณากรอก PIN เดิม 6 หลัก');
      return;
    }
    if (!RegExp(r'^\d{6}$').hasMatch(pin)) {
      setState(() => _error = 'กรุณากรอก PIN 6 หลัก');
      return;
    }
    if (pin != confirm) {
      setState(() => _error = 'PIN ทั้งสองช่องไม่ตรงกัน');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final result = await _auth.setPin(pin, confirm, currentPin: _change ? current : null);
      if (!mounted) return;
      if (_change) {
        // CP: เปลี่ยนแล้วกลับหน้าตั้งค่า (ยัง login อยู่ เครื่องอื่นไม่ถูกออก)
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text('เปลี่ยน PIN เรียบร้อย'),
          backgroundColor: context.bp.ok,
        ));
        Navigator.of(context).pop();
        return;
      }
      if (_reset) {
        await _showResetDone(result.revokedTokens);
        if (!mounted) return;
        await _offerBiometric();
        if (!mounted) return;
        _goHome();
        return;
      }
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text('ตั้ง PIN เรียบร้อย ครั้งหน้าเข้าด้วยเบอร์ + PIN ได้เลย'),
        backgroundColor: context.bp.ok,
      ));
      await _offerBiometric();
      if (!mounted) return;
      _goHome();
    } catch (error) {
      if (!mounted) return;
      final appError = AppError.from(error);
      _pin.clear();
      _confirm.clear();
      _current.clear();
      // NE: PIN ง่ายเกิน / ไม่ตรงกัน (details.pin) หรือต้องใส่ PIN เดิม (details.current_pin)
      // เปลี่ยน PIN แล้ว PIN เดิมผิดได้ PIN_INVALID (บอกครั้งที่เหลือ) / PIN_LOCKED: แสดงข้อความจากเซิร์ฟเวอร์
      setState(() => _error =
          appError.fieldError('current_pin') ?? appError.fieldError('pin') ?? appError.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  /// NR: แจ้งว่าตั้ง PIN ใหม่แล้ว และออกจากระบบเครื่องอื่นกี่เครื่อง
  Future<void> _showResetDone(int revoked) {
    return showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (context) => AlertDialog(
        title: const Text('ตั้ง PIN ใหม่เรียบร้อย'),
        content: Text(revoked > 0
            ? 'ออกจากระบบเครื่องอื่น $revoked เครื่องแล้ว\nครั้งหน้าเข้าด้วยเบอร์ + PIN ใหม่'
            : 'ครั้งหน้าเข้าด้วยเบอร์ + PIN ใหม่'),
        actions: [
          TextButton(onPressed: () => Navigator.of(context).pop(), child: const Text('ตกลง')),
        ],
      ),
    );
  }

  /// ชวนเปิดล็อกด้วย Face ID / ลายนิ้วมือ (ค่าเริ่มต้นปิด) · ถามเฉพาะเครื่องที่สแกนได้และยังไม่ได้เปิด
  /// ตอบ "เปิดใช้" ต้องสแกนผ่าน 1 ครั้งก่อน เพื่อยืนยันว่าเป็นเจ้าของเครื่องและสแกนได้จริง
  Future<void> _offerBiometric() async {
    final lock = BiometricLock.instance;
    if (await lock.isEnabled() || !await lock.isAvailable()) return;
    final label = await lock.label();
    if (!mounted) return;
    final yes = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('ใช้ $label เข้าแอป'),
        content: Text('เปิดแอปครั้งหน้าสแกน $label แทนการกรอก PIN ได้\nเปลี่ยนได้ทุกเมื่อในหน้าตั้งค่า'),
        actions: [
          TextButton(onPressed: () => Navigator.of(context).pop(false), child: const Text('ไม่ใช้')),
          ElevatedButton(onPressed: () => Navigator.of(context).pop(true), child: const Text('เปิดใช้')),
        ],
      ),
    );
    if (yes != true) return;
    if (await lock.authenticate('ยืนยันเพื่อเปิดใช้ $label')) {
      await lock.setEnabled(true);
    }
  }

  void _goHome() {
    Navigator.of(context).pushAndRemoveUntil(
      MaterialPageRoute(builder: (context) => HomeScreen()),
      (route) => false,
    );
  }

  @override
  Widget build(BuildContext context) {
    final color = context.customTheme.primaryColor;
    return Scaffold(
      backgroundColor: context.bp.surface,
      appBar: AppBar(
        title: Text(_title),
        automaticallyImplyLeading: _change, // เปลี่ยน PIN กดย้อนกลับได้ · หลัง login ไม่มีหน้าให้ย้อน
        // สีหัวข้อ/ปุ่มย้อนกลับมาจาก AppBarTheme เหมือนหน้าอื่น (เดิมใช้สีหลัก บางธีมกลืนกับแถบหัว)
        elevation: 0,
      ),
      body: SafeArea(
        child: GestureDetector(
          onTap: () => FocusScope.of(context).unfocus(),
          child: ListView(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            children: [
              const SizedBox(height: 16),
              Icon(Icons.lock_outline, size: 56, color: color),
              const SizedBox(height: 12),
              Text(_intro, textAlign: TextAlign.center, style: TextStyle(color: context.bp.muted)),
              const SizedBox(height: 24),
              if (_change) ...[
                PinTextField(controller: _current, label: 'PIN เดิม', enabled: !_busy),
                const SizedBox(height: 12),
              ],
              PinTextField(controller: _pin, label: 'PIN ใหม่ 6 หลัก', enabled: !_busy),
              const SizedBox(height: 12),
              PinTextField(
                controller: _confirm,
                label: 'ยืนยัน PIN อีกครั้ง',
                enabled: !_busy,
                onSubmitted: (_) => _submit(),
              ),
              if (_error != null) LoginMessage(_error!),
              const SizedBox(height: 16),
              LoginButton(label: 'บันทึก PIN', busy: _busy, onPressed: _submit),
              const SizedBox(height: 8),
              // login แล้ว ข้ามได้ · ครั้งหน้าที่เปิดแอปจะชวนตั้งอีก (เปลี่ยน PIN ใช้ปุ่มย้อนกลับแทน)
              if (!_change)
                TextButton(
                  onPressed: _busy ? null : _goHome,
                  child: Text('ไว้ทีหลัง', style: TextStyle(color: color)),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
