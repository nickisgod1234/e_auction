import 'package:flutter/material.dart';

import '../../../core/app_error.dart';
import '../../../services/app_theme_service.dart';
import '../../../theme/bid_palette.dart';
import '../../../theme/theme_controller.dart';
import '../setting_page/theme_picker_page.dart';

/// แอดมิน: ตั้งธีมเริ่มต้นของแอปให้ผู้ใช้ทุกคน (cm-api `PUT /biddee/admin/settings/theme`)
///
/// ผู้ใช้ที่เลือกธีมเองไว้จะยังเห็นธีมที่เลือก · คนอื่นเห็นธีมใหม่ภายในราว 5 นาที (แคชของเซิร์ฟเวอร์)
class AdminThemeSettingsPage extends StatefulWidget {
  const AdminThemeSettingsPage({super.key});

  @override
  State<AdminThemeSettingsPage> createState() => _AdminThemeSettingsPageState();
}

class _AdminThemeSettingsPageState extends State<AdminThemeSettingsPage> {
  AppThemeId? _current;
  AppError? _error;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _error = null);
    try {
      final id = await AppThemeService.adminReadDefault();
      if (!mounted) return;
      setState(() => _current = id);
    } on AppError catch (error) {
      if (!mounted) return;
      setState(() => _error = error);
    }
  }

  Future<void> _save(AppThemeId id) async {
    if (_saving || id == _current) return;
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('เปลี่ยนธีมเริ่มต้น'),
        content: Text('ผู้ใช้ทุกคนที่ไม่ได้เลือกธีมเองจะเห็นแบบ "${id.label}" ภายในราว 5 นาที'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('ยกเลิก')),
          ElevatedButton(onPressed: () => Navigator.pop(context, true), child: const Text('เปลี่ยน')),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    setState(() => _saving = true);
    try {
      final saved = await AppThemeService.adminSetDefault(id);
      if (!mounted) return;
      ThemeController.of(context).setSystemDefault(saved);
      setState(() => _current = saved);
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text('ตั้งธีมเริ่มต้นเป็น "${saved.label}" แล้ว')));
    } on AppError catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(error.message)));
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = context.bp;
    return Scaffold(
      appBar: AppBar(title: const Text('ตั้งธีมเริ่มต้นของแอป')),
      body: _error != null
          ? Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(mainAxisSize: MainAxisSize.min, children: [
                  Text(_error!.message, textAlign: TextAlign.center, style: TextStyle(color: p.text)),
                  const SizedBox(height: 12),
                  ElevatedButton(onPressed: _load, child: const Text('ลองใหม่')),
                ]),
              ),
            )
          : _current == null
              ? const Center(child: CircularProgressIndicator())
              : ListView(
                  padding: const EdgeInsets.all(16),
                  children: [
                    Text(
                        'ธีมที่ผู้ใช้เห็นเมื่อยังไม่ได้เลือกเอง · ผู้ใช้ที่เลือกเองไว้จะเห็นธีมของตัวเองต่อ',
                        style: TextStyle(color: p.muted, fontSize: 13)),
                    if (_saving) ...[
                      const SizedBox(height: 8),
                      const LinearProgressIndicator(),
                    ],
                    for (final id in AppThemeId.values) ...[
                      const SizedBox(height: 10),
                      ThemeOptionTile(
                        key: ValueKey('admin_theme_${id.key}'),
                        title: id.label,
                        subtitle: id.mood,
                        selected: id == _current,
                        badge: id == _current ? 'ค่าเริ่มต้นตอนนี้' : null,
                        swatch: ThemeSwatch(id),
                        onTap: () => _save(id),
                      ),
                    ],
                  ],
                ),
    );
  }
}
