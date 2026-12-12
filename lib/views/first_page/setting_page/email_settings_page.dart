// อีเมลของฉัน: เพิ่ม/เปลี่ยนอีเมลแล้วยืนยันด้วยรหัส 6 หลัก (ทาง cm-api · กล่อง EM EQ EC ER ของ flow ขั้น 2)
// ยืนยันแล้วใช้อีเมล + PIN เข้าสู่ระบบ และใช้ลืม PIN ทางอีเมลได้ · ลบอีเมลออกจากบัญชีได้ (ยืนยันก่อน)
import 'package:flutter/material.dart';

import 'package:e_auction/core/app_error.dart';

import 'package:e_auction/services/auth_service/cm_auth_service.dart';
import 'package:e_auction/theme/bid_palette.dart';
import 'package:e_auction/views/first_page/request_otp_page/email_code_flow.dart';

class EmailSettingsPage extends StatefulWidget {
  const EmailSettingsPage({super.key, this.auth = const CmAuthService()});

  final CmAuthService auth;

  @override
  State<EmailSettingsPage> createState() => _EmailSettingsPageState();
}

class _EmailSettingsPageState extends State<EmailSettingsPage> {
  String _email = '';
  bool _verified = false;
  bool _editing = false;
  bool _loaded = false;
  bool _removing = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final saved = await CmAuthService.savedEmail();
    if (!mounted) return;
    setState(() {
      _email = saved.email;
      _verified = saved.verified;
      _editing = !saved.verified;
      _loaded = true;
    });
  }

  /// ลบอีเมล: ยืนยันก่อน → DELETE /biddee/me/email · ไม่มีทาง login อื่นได้ EMAIL_ONLY_LOGIN แสดงข้อความจากเซิร์ฟเวอร์
  Future<void> _remove() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('ลบอีเมล'),
        content: Text('ลบ $_email ออกจากบัญชี?\nจะเข้าสู่ระบบและกู้ PIN ทางอีเมลไม่ได้ จนกว่าจะเพิ่มและยืนยันอีเมลใหม่ '
            '(ยังเข้าด้วยเบอร์โทร + PIN ได้ตามปกติ)'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('ยกเลิก')),
          TextButton(
            key: const ValueKey('email_remove_confirm'),
            style: TextButton.styleFrom(foregroundColor: context.bp.bad),
            onPressed: () => Navigator.pop(context, true),
            child: const Text('ลบอีเมล'),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    setState(() => _removing = true);
    final messenger = ScaffoldMessenger.of(context);
    try {
      await widget.auth.removeEmail();
      if (!mounted) return;
      messenger.showSnackBar(const SnackBar(content: Text('ลบอีเมลแล้ว')));
      await _load();
    } catch (error) {
      if (mounted) showAppError(context, error);
    } finally {
      if (mounted) setState(() => _removing = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final bp = context.bp;
    return Scaffold(
      appBar: AppBar(title: const Text('อีเมลของฉัน')),
      body: !_loaded
          ? const Center(child: CircularProgressIndicator())
          : GestureDetector(
              onTap: () => FocusScope.of(context).unfocus(),
              child: ListView(
                padding: const EdgeInsets.all(16),
                children: [
                  if (_verified) ...[
                    Card(
                      child: ListTile(
                        leading: Icon(Icons.verified, color: bp.ok),
                        title: Text(_email, style: TextStyle(color: bp.text, fontWeight: FontWeight.bold)),
                        subtitle: Text('ยืนยันแล้ว · ใช้อีเมลนี้ + PIN เข้าสู่ระบบได้', style: TextStyle(color: bp.muted)),
                      ),
                    ),
                    const SizedBox(height: 12),
                    if (!_editing)
                      OutlinedButton.icon(
                        onPressed: () => setState(() => _editing = true),
                        icon: const Icon(Icons.edit_outlined),
                        label: const Text('เปลี่ยนอีเมล'),
                      ),
                  ] else
                    Text(
                      _email.isEmpty
                          ? 'เพิ่มอีเมลแล้วยืนยันด้วยรหัส 6 หลัก เพื่อเข้าสู่ระบบด้วยอีเมล + PIN และใช้กู้ PIN ทางอีเมลได้'
                          : 'อีเมล $_email ยังไม่ได้ยืนยัน กดส่งรหัสเพื่อยืนยัน',
                      style: TextStyle(color: bp.muted),
                    ),
                  // ลบอีเมล (มีอีเมลอยู่ ทั้งยืนยันแล้วและยังไม่ยืนยัน)
                  if (_email.isNotEmpty) ...[
                    const SizedBox(height: 8),
                    Align(
                      alignment: Alignment.centerLeft,
                      child: TextButton.icon(
                        key: const ValueKey('email_remove'),
                        style: TextButton.styleFrom(foregroundColor: bp.bad),
                        onPressed: _removing ? null : _remove,
                        icon: const Icon(Icons.delete_outline),
                        label: Text(_removing ? 'กำลังลบ...' : 'ลบอีเมลออกจากบัญชี'),
                      ),
                    ),
                  ],
                  if (_editing) ...[
                    const SizedBox(height: 16),
                    EmailCodeFlow(
                      initialEmail: _verified ? null : _email,
                      requestLabel: 'ส่งรหัสยืนยัน',
                      verifyLabel: 'ยืนยันอีเมล',
                      onRequest: widget.auth.requestEmailCode,
                      sentMessage: (email, _) => 'ส่งรหัสไปที่ $email แล้ว (ใช้ได้ 10 นาที)',
                      onVerify: (email, code, ref) async {
                        final messenger = ScaffoldMessenger.of(context);
                        await widget.auth.verifyEmail(email, code, ref: ref);
                        if (!mounted) return;
                        messenger
                            .showSnackBar(const SnackBar(content: Text('ยืนยันอีเมลเรียบร้อย')));
                        await _load();
                      },
                    ),
                  ],
                ],
              ),
            ),
    );
  }
}
