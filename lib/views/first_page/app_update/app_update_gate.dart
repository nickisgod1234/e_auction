// บังคับอัปเดตแอป (ทาง cm-api · สัญญา cm-api ข้อ 9): เช็คตอนเปิดแอปและตอนกลับเข้าแอป
// ต่ำกว่าขั้นต่ำ = หน้าบังคับอัปเดตทับทั้งแอป ปิดไม่ได้ · ต่ำกว่าล่าสุด = แนะนำแบบปิดได้ครั้งเดียวต่อเวอร์ชัน
import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../core/app_log.dart';
import '../../../services/app_update_service.dart';

/// ครอบทั้งแอป (ใช้ใน `MaterialApp.builder` อยู่เหนือ Navigator) จึงไม่มีหน้าไหนทับหน้าบังคับอัปเดตได้
class AppUpdateGate extends StatefulWidget {
  const AppUpdateGate({super.key, required this.child, required this.navigatorKey});

  final Widget child;

  /// ใช้เปิดป๊อปอัปแนะนำบน Navigator ของแอป
  final GlobalKey<NavigatorState> navigatorKey;

  @override
  State<AppUpdateGate> createState() => _AppUpdateGateState();
}

class _AppUpdateGateState extends State<AppUpdateGate> with WidgetsBindingObserver {
  AppUpdateStatus? _required;
  DateTime? _lastCheck;
  bool _checking = false;
  bool _recommendShown = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    WidgetsBinding.instance.addPostFrameCallback((_) => _check());
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // กลับเข้าแอป: เช็คใหม่ถ้าผ่านไปเกิน 30 นาที (หลังบ้านเพิ่งตั้งขั้นต่ำ ผู้ใช้ที่เปิดแอปค้างไว้ก็ได้หน้าอัปเดต)
    if (state != AppLifecycleState.resumed) return;
    final last = _lastCheck;
    if (last == null || DateTime.now().difference(last) > const Duration(minutes: 30)) _check();
  }

  /// ปุ่มย้อนกลับของ Android ระหว่างหน้าบังคับอัปเดต: ไม่ให้ระบบปิดแอป (หน้าอยู่เหนือ Navigator จึงใช้ PopScope ไม่ได้)
  @override
  Future<bool> didPopRoute() async => _required != null;

  Future<void> _check() async {
    if (_checking) return;
    _checking = true;
    try {
      final status = await AppUpdateService.check();
      _lastCheck = DateTime.now();
      if (!mounted) return;
      if (status.level == AppUpdateLevel.required) {
        setState(() => _required = status);
        return;
      }
      if (_required != null) setState(() => _required = null);
      if (!_recommendShown && await AppUpdateService.shouldShowRecommended(status)) {
        _recommendShown = true;
        await _showRecommended(status);
      }
    } finally {
      _checking = false;
    }
  }

  Future<void> _showRecommended(AppUpdateStatus status) async {
    final ctx = widget.navigatorKey.currentContext;
    if (ctx == null || !ctx.mounted) return;
    final update = await showDialog<bool>(
      context: ctx,
      builder: (context) => AlertDialog(
        key: const Key('app-update-recommend'),
        title: const Text('มีแอปเวอร์ชันใหม่'),
        content: Text([
          'เวอร์ชัน ${status.latest} พร้อมให้อัปเดตแล้ว (เครื่องนี้ ${status.current})',
          if (status.message != null) status.message!,
        ].join('\n\n')),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('ไว้ทีหลัง')),
          FilledButton(onPressed: () => Navigator.pop(context, true), child: const Text('อัปเดตเลย')),
        ],
      ),
    );
    await AppUpdateService.dismissRecommended(status);
    if (update == true) await openStore(status.storeUrl);
  }

  @override
  Widget build(BuildContext context) {
    final required = _required;
    if (required == null) return widget.child;
    return ForceUpdatePage(status: required, onRetry: _check);
  }
}

/// เปิดหน้าแอปในสโตร์ · ไม่มีลิงก์หรือเปิดไม่ได้คืน false
Future<bool> openStore(String? url) async {
  final uri = Uri.tryParse(url ?? '');
  if (uri == null || !uri.hasScheme) return false;
  try {
    return await launchUrl(uri, mode: LaunchMode.externalApplication);
  } catch (error) {
    AppLog.w('เปิดสโตร์ไม่ได้: $error');
    return false;
  }
}

/// หน้าบังคับอัปเดต: ทับทั้งแอป ปุ่มย้อนกลับไม่ทำงาน
class ForceUpdatePage extends StatelessWidget {
  const ForceUpdatePage({super.key, required this.status, this.onRetry});

  final AppUpdateStatus status;

  /// เช็คอีกครั้ง (เผื่อหลังบ้านลดขั้นต่ำลง)
  final Future<void> Function()? onRetry;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return PopScope(
      canPop: false,
      child: Scaffold(
        key: const Key('force-update-page'),
        body: SafeArea(
          child: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(28),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.system_update, size: 72, color: theme.colorScheme.primary),
                  const SizedBox(height: 20),
                  Text('กรุณาอัปเดตแอป',
                      style: theme.textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w600),
                      textAlign: TextAlign.center),
                  const SizedBox(height: 12),
                  Text(
                    'แอปเวอร์ชันนี้ (${status.current}) ใช้งานไม่ได้แล้ว กรุณาอัปเดตเป็นเวอร์ชันล่าสุดเพื่อใช้งานต่อ',
                    textAlign: TextAlign.center,
                    style: theme.textTheme.bodyLarge,
                  ),
                  if (status.message != null) ...[
                    const SizedBox(height: 12),
                    Text(status.message!, textAlign: TextAlign.center, style: theme.textTheme.bodyMedium),
                  ],
                  const SizedBox(height: 28),
                  SizedBox(
                    width: double.infinity,
                    child: FilledButton.icon(
                      key: const Key('force-update-store'),
                      onPressed: () async {
                        final ok = await openStore(status.storeUrl);
                        if (!ok && context.mounted) {
                          ScaffoldMessenger.maybeOf(context)?.showSnackBar(const SnackBar(
                              content: Text('เปิดสโตร์ไม่ได้ กรุณาค้นหา BidDee ใน App Store หรือ Play Store')));
                        }
                      },
                      icon: const Icon(Icons.open_in_new),
                      label: const Text('ไปที่สโตร์เพื่ออัปเดต'),
                    ),
                  ),
                  if (onRetry != null)
                    TextButton(onPressed: onRetry, child: const Text('อัปเดตแล้ว ลองอีกครั้ง')),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
