// เครื่องที่เข้าสู่ระบบ (ทาง cm-api · ตั้งค่า → เครื่องที่เข้าสู่ระบบ)
// แสดงทุกเครื่องที่ login ด้วยบัญชีนี้ · ยกเลิกเครื่องอื่นทีละเครื่อง (ยืนยันก่อน)
// และออกจากระบบทุกเครื่อง (ยืนยันก่อน แล้วเครื่องนี้ก็ออกด้วย กลับไปหน้า login)
import 'package:flutter/material.dart';

import 'package:e_auction/core/app_error.dart';
import 'package:e_auction/services/auth_service/cm_auth_service.dart';
import 'package:e_auction/theme/bid_palette.dart';
import 'package:e_auction/views/first_page/request_otp_page/pin_login_page.dart';

class DeviceSessionsPage extends StatefulWidget {
  const DeviceSessionsPage({super.key, this.auth = const CmAuthService(), this.onSignedOut});

  final CmAuthService auth;

  /// หลังออกจากระบบทุกเครื่องสำเร็จ · ค่าเริ่มต้นล้างทุกหน้าแล้วเปิดหน้า login (test เปลี่ยนได้)
  final void Function(BuildContext context)? onSignedOut;

  @override
  State<DeviceSessionsPage> createState() => _DeviceSessionsPageState();
}

class _DeviceSessionsPageState extends State<DeviceSessionsPage> {
  List<DeviceSession>? _devices;
  Object? _error;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _error = null);
    try {
      final devices = await widget.auth.devices();
      if (!mounted) return;
      setState(() => _devices = devices);
    } catch (error) {
      if (!mounted) return;
      setState(() => _error = error);
    }
  }

  Future<bool> _confirm({required String title, required String body, required String action, required Key key}) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(title),
        content: Text(body),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('ยกเลิก')),
          TextButton(
            key: key,
            style: TextButton.styleFrom(foregroundColor: context.bp.bad),
            onPressed: () => Navigator.pop(context, true),
            child: Text(action),
          ),
        ],
      ),
    );
    return ok == true && mounted;
  }

  /// ยกเลิกเครื่องอื่น 1 เครื่อง · เครื่องนั้นต้องเข้าสู่ระบบใหม่เมื่อเปิดแอปครั้งถัดไป
  Future<void> _revoke(DeviceSession device) async {
    final ok = await _confirm(
      title: 'ออกจากระบบเครื่องนี้',
      body: 'ให้ "${device.label}" ออกจากระบบ?\nเครื่องนั้นต้องเข้าสู่ระบบใหม่ด้วยเบอร์โทรหรืออีเมล + PIN',
      action: 'ออกจากระบบ',
      key: const ValueKey('device_revoke_confirm'),
    );
    if (!ok || !mounted) return;
    setState(() => _busy = true);
    final messenger = ScaffoldMessenger.of(context);
    try {
      await widget.auth.revokeDevice(device.id);
      if (!mounted) return;
      messenger.showSnackBar(SnackBar(content: Text('ให้ ${device.label} ออกจากระบบแล้ว')));
      await _load();
    } catch (error) {
      if (!mounted) return;
      // ถูกยกเลิกไปแล้วจากที่อื่น: โหลดรายการใหม่ให้ตรงกับเซิร์ฟเวอร์
      if (error is AppError && error.statusCode == 404) {
        await _load();
      } else {
        showAppError(context, error);
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  /// ออกจากระบบทุกเครื่องรวมเครื่องนี้ แล้วกลับไปหน้า login
  Future<void> _logoutAll() async {
    final ok = await _confirm(
      title: 'ออกจากระบบทุกเครื่อง',
      body: 'ทุกเครื่องที่เข้าสู่ระบบด้วยบัญชีนี้ รวมถึงเครื่องนี้ จะต้องเข้าสู่ระบบใหม่\n'
          'ใช้เมื่อทำเครื่องหายหรือสงสัยว่ามีคนอื่นเข้าบัญชี',
      action: 'ออกจากระบบทุกเครื่อง',
      key: const ValueKey('devices_logout_all_confirm'),
    );
    if (!ok || !mounted) return;
    setState(() => _busy = true);
    try {
      await widget.auth.logoutAllDevices();
    } catch (error) {
      if (mounted) {
        setState(() => _busy = false);
        showAppError(context, error);
      }
      return;
    }
    if (!mounted) return;
    final done = widget.onSignedOut;
    if (done != null) {
      done(context);
      return;
    }
    Navigator.of(context).pushAndRemoveUntil(
      MaterialPageRoute(builder: (_) => loginEntryPage()),
      (route) => false,
    );
  }

  @override
  Widget build(BuildContext context) {
    final bp = context.bp;
    final devices = _devices;
    Widget body;
    if (devices == null && _error != null) {
      body = Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Text(AppError.from(_error!).message, textAlign: TextAlign.center, style: TextStyle(color: bp.text)),
            const SizedBox(height: 16),
            ElevatedButton(key: const ValueKey('devices_retry'), onPressed: _load, child: const Text('ลองใหม่')),
          ]),
        ),
      );
    } else if (devices == null) {
      body = const Center(child: CircularProgressIndicator());
    } else {
      body = RefreshIndicator(
        onRefresh: _load,
        child: ListView(
          key: const ValueKey('devices_list'),
          padding: const EdgeInsets.all(16),
          children: [
            Text('เครื่องที่เข้าสู่ระบบด้วยบัญชีนี้ ${devices.length} เครื่อง',
                style: TextStyle(color: bp.muted)),
            const SizedBox(height: 12),
            for (final device in devices) _deviceCard(device),
          ],
        ),
      );
    }
    return Scaffold(
      appBar: AppBar(title: const Text('เครื่องที่เข้าสู่ระบบ')),
      body: body,
      // ปุ่มออกทุกเครื่องอยู่ล่างจอเสมอ (รายการยาวก็ไม่ต้องเลื่อนหา)
      bottomNavigationBar: devices == null
          ? null
          : SafeArea(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
                child: Column(mainAxisSize: MainAxisSize.min, children: [
                  OutlinedButton.icon(
                    key: const ValueKey('devices_logout_all'),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: bp.bad,
                      side: BorderSide(color: bp.bad),
                      minimumSize: const Size(double.infinity, 48),
                    ),
                    onPressed: _busy ? null : _logoutAll,
                    icon: const Icon(Icons.logout),
                    label: const Text('ออกจากระบบทุกเครื่อง'),
                  ),
                  const SizedBox(height: 4),
                  Text('เครื่องนี้จะออกจากระบบด้วย', style: TextStyle(color: bp.faint, fontSize: 12)),
                ]),
              ),
            ),
    );
  }

  Widget _deviceCard(DeviceSession device) {
    final bp = context.bp;
    return Card(
      key: ValueKey(device.current ? 'device_current' : 'device_${device.id}'),
      child: ListTile(
        leading: Icon(device.current ? Icons.smartphone : Icons.devices_other, color: bp.text),
        title: Text(device.label, style: TextStyle(color: bp.text, fontWeight: FontWeight.bold)),
        subtitle: Text(
          device.current ? 'เครื่องนี้ · ใช้อยู่ตอนนี้' : 'ใช้ล่าสุด ${device.lastActiveLabel()}',
          style: TextStyle(color: device.current ? bp.ok : bp.muted),
        ),
        trailing: device.current
            ? null
            : TextButton(
                key: ValueKey('device_revoke_${device.id}'),
                style: TextButton.styleFrom(foregroundColor: bp.bad),
                onPressed: _busy ? null : () => _revoke(device),
                child: const Text('ออกจากระบบ'),
              ),
      ),
    );
  }
}
