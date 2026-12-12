// ลืม PIN ทางอีเมล (ทาง cm-api · ไม่ต้อง login · กล่อง EF ER EV ของ flow ขั้น 2)
// ใช้ได้เฉพาะบัญชีที่ยืนยันอีเมลไว้แล้ว · เซิร์ฟเวอร์ตอบเหมือนกันทุกอีเมล ไม่บอกว่าอีเมลมีในระบบไหม
// ยืนยันรหัสผ่าน → ได้ token ช่วงสั้น → หน้าตั้ง PIN ใหม่ (ไม่ต้องใส่ PIN เดิม · ออกจากระบบเครื่องอื่น)
import 'package:flutter/material.dart';

import 'package:e_auction/services/auth_service/cm_auth_service.dart';
import 'package:e_auction/theme/bid_palette.dart';
import 'package:e_auction/views/first_page/request_otp_page/email_code_flow.dart';
import 'package:e_auction/views/first_page/request_otp_page/pin_widgets.dart';
import 'package:e_auction/views/first_page/request_otp_page/set_pin_page.dart';

class EmailPinResetPage extends StatelessWidget {
  const EmailPinResetPage({super.key, this.initialEmail, this.auth = const CmAuthService()});

  final String? initialEmail;
  final CmAuthService auth;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: context.bp.surface,
      appBar: AppBar(title: const Text('ลืม PIN (ทางอีเมล)')),
      body: SafeArea(
        child: GestureDetector(
          onTap: () => FocusScope.of(context).unfocus(),
          child: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              Text(
                'กรอกอีเมลที่ยืนยันไว้กับบัญชี ระบบจะส่งรหัส 6 หลักไปที่อีเมลนั้น แล้วตั้ง PIN ใหม่ได้ทันที',
                style: TextStyle(color: context.bp.muted),
              ),
              const SizedBox(height: 16),
              EmailCodeFlow(
                initialEmail: initialEmail,
                requestLabel: 'ส่งรหัสทางอีเมล',
                onRequest: auth.requestPinResetByEmail,
                sentMessage: (email, _) => 'ถ้าอีเมล $email ยืนยันกับบัญชีไว้ จะได้รับรหัสทางอีเมลภายในไม่กี่นาที',
                onVerify: (email, code, ref) async {
                  await auth.verifyPinResetByEmail(email, code, ref: ref);
                  if (!context.mounted) return;
                  Navigator.of(context).pushAndRemoveUntil(
                    MaterialPageRoute(builder: (context) => const SetPinPage(mode: SetPinMode.reset)),
                    (route) => false,
                  );
                },
              ),
              const SizedBox(height: 16),
              const LoginMessage('ยังไม่เคยยืนยันอีเมลกับบัญชี ใช้ "ลืม PIN" ทางเบอร์มือถือ (OTP) แทน', isError: false),
            ],
          ),
        ),
      ),
    );
  }
}
