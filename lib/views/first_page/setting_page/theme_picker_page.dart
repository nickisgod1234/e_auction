import 'package:flutter/material.dart';

import '../../../theme/bid_palette.dart';
import '../../../theme/theme_controller.dart';

/// ภาพย่อสีของธีม (แถบหัว + การ์ด + ปุ่ม) ใช้ทั้งหน้าเลือกธีมของผู้ใช้และหน้าตั้งค่าแอดมิน
class ThemeSwatch extends StatelessWidget {
  const ThemeSwatch(this.id, {super.key, this.size = 56});

  final AppThemeId id;
  final double size;

  @override
  Widget build(BuildContext context) {
    final p = BidPalette.of(id);
    return Container(
      width: size,
      height: size * 1.25,
      decoration: BoxDecoration(
        color: p.bg,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: p.line),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(height: size * .28, color: p.header),
          Padding(
            padding: EdgeInsets.all(size * .09),
            child: Container(
              height: size * .42,
              decoration: BoxDecoration(
                color: p.surface,
                borderRadius: BorderRadius.circular(size * .08),
                border: Border.all(color: p.line),
              ),
              padding: EdgeInsets.all(size * .06),
              child: Align(
                alignment: Alignment.bottomLeft,
                child: Container(width: size * .32, height: size * .08, color: p.price),
              ),
            ),
          ),
          Padding(
            padding: EdgeInsets.symmetric(horizontal: size * .09),
            child: Container(
              height: size * .14,
              decoration: p.buttonDecoration().copyWith(borderRadius: BorderRadius.circular(size * .06)),
            ),
          ),
        ],
      ),
    );
  }
}

/// แถวเลือกธีม 1 แบบ
class ThemeOptionTile extends StatelessWidget {
  const ThemeOptionTile({
    super.key,
    required this.title,
    required this.subtitle,
    required this.selected,
    required this.onTap,
    this.swatch,
    this.badge,
  });

  final String title;
  final String subtitle;
  final bool selected;
  final VoidCallback onTap;
  final Widget? swatch;
  final String? badge;

  @override
  Widget build(BuildContext context) {
    final p = context.bp;
    return Material(
      color: p.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(p.radius),
        side: BorderSide(color: selected ? p.primary : p.line, width: selected ? 2 : 1),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Row(
            children: [
              swatch ??
                  Container(
                    width: 56,
                    height: 70,
                    decoration: BoxDecoration(
                      color: p.surfaceAlt,
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Icon(Icons.auto_awesome_outlined, color: p.muted),
                  ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Wrap(
                      spacing: 8,
                      runSpacing: 4,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        Text(title,
                            style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600, color: p.text)),
                        if (badge != null)
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                            decoration: BoxDecoration(
                              color: p.primarySoft,
                              borderRadius: BorderRadius.circular(99),
                            ),
                            child: Text(badge!,
                                style: TextStyle(
                                    fontSize: 11, color: p.isDark ? p.accent : p.primary)),
                          ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Text(subtitle, style: TextStyle(fontSize: 13, color: p.muted)),
                  ],
                ),
              ),
              Icon(
                selected ? Icons.radio_button_checked : Icons.radio_button_off,
                color: selected ? p.primary : p.faint,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// หน้าให้ผู้ใช้เลือกธีมของแอป (มีผลทันที เก็บในเครื่อง)
class ThemePickerPage extends StatelessWidget {
  const ThemePickerPage({super.key});

  @override
  Widget build(BuildContext context) {
    final themes = ThemeController.of(context);
    return ListenableBuilder(listenable: themes, builder: (context, _) => _build(context, themes));
  }

  Widget _build(BuildContext context, ThemeController themes) {
    final p = context.bp;
    return Scaffold(
      appBar: AppBar(title: const Text('ธีมของแอป')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Text('เลือกหน้าตาที่ชอบ เปลี่ยนแล้วมีผลทันทีและจำไว้ในเครื่องนี้',
              style: TextStyle(color: p.muted, fontSize: 13)),
          const SizedBox(height: 12),
          ThemeOptionTile(
            key: const ValueKey('theme_option_system'),
            title: 'ใช้ค่าเริ่มต้นของระบบ',
            subtitle: 'ตอนนี้คือ "${themes.systemDefault.label}" · เปลี่ยนตามที่ผู้ดูแลตั้ง',
            selected: themes.userChoice == null,
            swatch: ThemeSwatch(themes.systemDefault),
            onTap: () => themes.choose(null),
          ),
          for (final id in AppThemeId.values) ...[
            const SizedBox(height: 10),
            ThemeOptionTile(
              key: ValueKey('theme_option_${id.key}'),
              title: id.label,
              subtitle: id.mood,
              selected: themes.userChoice == id,
              badge: id == themes.systemDefault ? 'ค่าเริ่มต้น' : null,
              swatch: ThemeSwatch(id),
              onTap: () => themes.choose(id),
            ),
          ],
        ],
      ),
    );
  }
}
