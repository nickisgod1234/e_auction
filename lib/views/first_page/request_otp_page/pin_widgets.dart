// ช่องกรอกที่ใช้ร่วมกันในหน้า login เบอร์ + PIN และหน้าตั้ง PIN (ทาง cm-api · ขั้น 2)
import 'package:flutter/material.dart';
import 'package:e_auction/theme/bid_palette.dart';
import 'package:flutter/services.dart';

import 'package:e_auction/theme/app_theme.dart';

/// ช่องกรอกหน้า login/ตั้ง PIN: กรอบ พื้น และสีป้ายมาจาก InputDecorationTheme ของธีม
/// (เหมือนช่องกรอกหน้าอื่นทั้งแอป · เดิมใส่กรอบสีหลักเองจึงต่างจากฟอร์มอื่น)
InputDecoration loginInputDecoration(BuildContext context, String label, {String? hint}) {
  return InputDecoration(
    labelText: label,
    hintText: hint,
    counterText: '',
    floatingLabelBehavior: FloatingLabelBehavior.auto,
  );
}

/// ช่องเบอร์มือถือ 10 หลัก (ตัวเลขเท่านั้น)
class PhoneTextField extends StatelessWidget {
  const PhoneTextField({super.key, required this.controller, this.enabled = true});

  final TextEditingController controller;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    return TextField(
      controller: controller,
      enabled: enabled,
      keyboardType: TextInputType.phone,
      autofillHints: const [AutofillHints.telephoneNumber],
      maxLength: 10,
      inputFormatters: [FilteringTextInputFormatter.digitsOnly],
      decoration: loginInputDecoration(context, 'เบอร์มือถือ', hint: '08xxxxxxxx'),
    );
  }
}

/// ช่อง PIN 6 หลัก ซ่อนตัวเลข (PIN ไม่ถูกเก็บในเครื่อง)
class PinTextField extends StatelessWidget {
  const PinTextField({
    super.key,
    required this.controller,
    required this.label,
    this.enabled = true,
    this.onSubmitted,
  });

  final TextEditingController controller;
  final String label;
  final bool enabled;
  final ValueChanged<String>? onSubmitted;

  @override
  Widget build(BuildContext context) {
    return TextField(
      controller: controller,
      enabled: enabled,
      obscureText: true,
      obscuringCharacter: '●',
      keyboardType: TextInputType.number,
      maxLength: 6,
      enableSuggestions: false,
      autocorrect: false,
      inputFormatters: [FilteringTextInputFormatter.digitsOnly],
      textInputAction: TextInputAction.done,
      onSubmitted: onSubmitted,
      style: const TextStyle(letterSpacing: 6),
      decoration: loginInputDecoration(context, label),
    );
  }
}

/// ข้อความแจ้งใต้ฟอร์ม (สีแดง = ผิดพลาด · สีเทา = แจ้งเฉยๆ)
class LoginMessage extends StatelessWidget {
  const LoginMessage(this.text, {super.key, this.isError = true});

  final String text;
  final bool isError;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: 8),
      child: Text(
        text,
        textAlign: TextAlign.center,
        style: TextStyle(color: isError ? context.bp.bad : context.bp.muted, fontSize: 14),
      ),
    );
  }
}

/// ปุ่มหลักของหน้า login (ระหว่างรอแสดงวงหมุน)
class LoginButton extends StatelessWidget {
  const LoginButton({super.key, required this.label, required this.onPressed, this.busy = false});

  final String label;
  final VoidCallback? onPressed;
  final bool busy;

  @override
  Widget build(BuildContext context) {
    return ElevatedButton(
      onPressed: busy ? null : onPressed,
      // สีปุ่มมาจาก ElevatedButtonTheme ของธีม
      style: ElevatedButton.styleFrom(minimumSize: const Size(double.infinity, 50)),
      child: busy
          ? SizedBox(
              width: 22,
              height: 22,
              child: CircularProgressIndicator(strokeWidth: 2, color: context.bp.muted))
          : Text(label),
    );
  }
}

/// ช่องอีเมล (login ทางอีเมล / ลืม PIN ทางอีเมล / เพิ่มอีเมลในตั้งค่า)
class EmailTextField extends StatelessWidget {
  const EmailTextField({super.key, required this.controller, this.enabled = true, this.onSubmitted});

  final TextEditingController controller;
  final bool enabled;
  final ValueChanged<String>? onSubmitted;

  @override
  Widget build(BuildContext context) {
    return TextField(
      controller: controller,
      enabled: enabled,
      keyboardType: TextInputType.emailAddress,
      autofillHints: const [AutofillHints.email],
      autocorrect: false,
      enableSuggestions: false,
      maxLength: 191,
      textInputAction: TextInputAction.next,
      onSubmitted: onSubmitted,
      decoration: loginInputDecoration(context, 'อีเมล', hint: 'name@example.com'),
    );
  }
}

/// ช่องรหัสยืนยันทางอีเมล (ตัวเลข [length] หลัก ไม่ซ่อน)
class EmailCodeTextField extends StatelessWidget {
  const EmailCodeTextField({super.key, required this.controller, this.length = 6, this.enabled = true, this.onSubmitted});

  final TextEditingController controller;
  final int length;
  final bool enabled;
  final ValueChanged<String>? onSubmitted;

  @override
  Widget build(BuildContext context) {
    return TextField(
      controller: controller,
      enabled: enabled,
      keyboardType: TextInputType.number,
      autofillHints: const [AutofillHints.oneTimeCode],
      maxLength: length,
      inputFormatters: [FilteringTextInputFormatter.digitsOnly],
      textInputAction: TextInputAction.done,
      onSubmitted: onSubmitted,
      style: const TextStyle(letterSpacing: 6),
      decoration: loginInputDecoration(context, 'รหัสจากอีเมล $length หลัก'),
    );
  }
}

/// สลับวิธีเข้าสู่ระบบ: เบอร์มือถือ / อีเมล (สีจากชุดสีของธีม ใช้ได้ทั้ง 4 ธีม)
class LoginMethodToggle extends StatelessWidget {
  const LoginMethodToggle({super.key, required this.useEmail, required this.onChanged, this.enabled = true});

  final bool useEmail;
  final ValueChanged<bool> onChanged;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    final bp = context.bp;
    Widget option(String label, IconData icon, bool email) {
      final selected = useEmail == email;
      return Expanded(
        child: Material(
          color: selected ? bp.primary : Colors.transparent,
          borderRadius: BorderRadius.circular(10),
          child: InkWell(
            key: ValueKey(email ? 'login-method-email' : 'login-method-phone'),
            borderRadius: BorderRadius.circular(10),
            onTap: enabled && !selected ? () => onChanged(email) : null,
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 10),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(icon, size: 18, color: selected ? bp.onPrimary : bp.muted),
                  const SizedBox(width: 6),
                  Flexible(
                    child: Text(label,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                            color: selected ? bp.onPrimary : bp.text,
                            fontWeight: selected ? FontWeight.bold : FontWeight.normal)),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
    }

    return Semantics(
      label: 'เลือกวิธีเข้าสู่ระบบ',
      child: Container(
        padding: const EdgeInsets.all(4),
        decoration: BoxDecoration(
          color: bp.surfaceAlt,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: bp.line),
        ),
        child: Row(children: [
          option('เบอร์มือถือ', Icons.phone_iphone, false),
          const SizedBox(width: 4),
          option('อีเมล', Icons.alternate_email, true),
        ]),
      ),
    );
  }
}
