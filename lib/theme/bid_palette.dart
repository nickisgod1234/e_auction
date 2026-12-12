import 'package:flutter/material.dart';

/// ธีมหน้าตาแอป 4 แบบ (ตรงกับ docs/design/biddee-ui-options.html และค่าใน cm-api `AppTheme::THEMES`)
enum AppThemeId {
  current('current', 'แบบปัจจุบัน', 'ฟ้า Material แบบที่ใช้อยู่'),
  noir('noir', 'ราตรีทอง', 'พื้นมืด ทองหรู สบายตาตอนกลางคืน'),
  ivory('ivory', 'มรกตงาช้าง', 'พื้นงาช้าง เขียวมรกต สุขุม'),
  navy('navy', 'กรมท่าอำพัน', 'กรมท่าเข้ม ทองอำพัน น่าเชื่อถือ');

  const AppThemeId(this.key, this.label, this.mood);

  /// ค่าที่ส่ง/รับกับ cm-api และเก็บในเครื่อง
  final String key;

  /// ชื่อที่แสดงให้ผู้ใช้
  final String label;

  /// คำอธิบายสั้น
  final String mood;

  /// แปลงจากค่าที่เซิร์ฟเวอร์ส่งมา ค่าที่ไม่รู้จักคืน null
  static AppThemeId? fromKey(Object? key) {
    for (final t in values) {
      if (t.key == key) return t;
    }
    return null;
  }
}

/// สีและรูปทรงตามความหมาย (ใช้แทนสีตายตัวในหน้าจอ) อ่านด้วย `context.bp`
@immutable
class BidPalette extends ThemeExtension<BidPalette> {
  const BidPalette({
    required this.isDark,
    required this.bg,
    required this.surface,
    required this.surfaceAlt,
    required this.text,
    required this.muted,
    required this.faint,
    required this.line,
    required this.primary,
    required this.onPrimary,
    required this.primarySoft,
    required this.accent,
    required this.header,
    required this.onHeader,
    required this.price,
    required this.countdown,
    required this.countdownBg,
    required this.ok,
    required this.okBg,
    required this.bad,
    required this.badBg,
    required this.warn,
    required this.warnBg,
    required this.won,
    required this.wonBg,
    required this.navBg,
    required this.navOn,
    required this.radius,
    required this.radiusSmall,
    required this.shadow,
    this.buttonGradient,
  });

  final bool isDark;

  /// พื้นหน้า
  final Color bg;

  /// พื้นการ์ด/แผ่น
  final Color surface;

  /// พื้นรอง (ชิป แถบแบ่ง ช่องที่ยังไม่เลือก)
  final Color surfaceAlt;
  final Color text;
  final Color muted;
  final Color faint;
  final Color line;
  final Color primary;
  final Color onPrimary;

  /// พื้นอ่อนของสีหลัก (ป้าย/กล่องเน้น)
  final Color primarySoft;

  /// สีเน้นรอง (ทอง/อำพัน)
  final Color accent;
  final Color header;
  final Color onHeader;

  /// ราคาเด่น
  final Color price;
  final Color countdown;
  final Color countdownBg;
  final Color ok;
  final Color okBg;
  final Color bad;
  final Color badBg;
  final Color warn;
  final Color warnBg;

  /// ป้ายผู้ชนะ
  final Color won;
  final Color wonBg;
  final Color navBg;
  final Color navOn;
  final double radius;
  final double radiusSmall;
  final List<BoxShadow> shadow;

  /// ปุ่มหลักแบบไล่สี (ราตรีทอง) · null = สีพื้นเดียว
  final Gradient? buttonGradient;

  static const current = BidPalette(
    isDark: false,
    bg: Color(0xFFF2F3F5),
    surface: Colors.white,
    surfaceAlt: Color(0xFFECEFF1),
    text: Color(0xFF212121),
    muted: Color(0xFF757575),
    faint: Color(0xFF9E9E9E),
    line: Color(0xFFE5E7EB),
    primary: Color(0xFF2196F3),
    onPrimary: Colors.white,
    primarySoft: Color(0xFFE3F2FD),
    accent: Color(0xFF1976D2),
    header: Color(0xFF2196F3),
    onHeader: Colors.white,
    price: Color(0xFFE65100),
    countdown: Color(0xFFD32F2F),
    countdownBg: Color(0xFFFFEBEE),
    ok: Color(0xFF2E7D32),
    okBg: Color(0xFFE8F5E9),
    bad: Color(0xFFD32F2F),
    badBg: Color(0xFFFFEBEE),
    warn: Color(0xFFE65100),
    warnBg: Color(0xFFFFF3E0),
    won: Color(0xFFE8A317),
    wonBg: Color(0xFFFFF8E1),
    navBg: Colors.white,
    navOn: Color(0xFF2196F3),
    radius: 12,
    radiusSmall: 8,
    shadow: [BoxShadow(color: Color(0x1F000000), blurRadius: 6, offset: Offset(0, 2))],
  );

  static const noir = BidPalette(
    isDark: true,
    bg: Color(0xFF121211),
    surface: Color(0xFF1C1B19),
    surfaceAlt: Color(0xFF26241F),
    text: Color(0xFFF2EDE4),
    muted: Color(0xFF9A948A),
    faint: Color(0xFF6F6A62),
    line: Color(0xFF2C2A26),
    primary: Color(0xFFC9A96E),
    onPrimary: Color(0xFF16140F),
    primarySoft: Color(0x1FC9A96E),
    accent: Color(0xFFD8BD88),
    header: Color(0xFF121211),
    onHeader: Color(0xFFF2EDE4),
    price: Color(0xFFE2C58E),
    countdown: Color(0xFFE8CF9C),
    countdownBg: Color(0x1FC9A96E),
    ok: Color(0xFF7FC89C),
    okBg: Color(0x1F7FC89C),
    bad: Color(0xFFE88E7D),
    badBg: Color(0x1FE88E7D),
    warn: Color(0xFFE3A35C),
    warnBg: Color(0x1FE3A35C),
    won: Color(0xFF16140F),
    wonBg: Color(0xFFD9B77C),
    navBg: Color(0xFF161614),
    navOn: Color(0xFFC9A96E),
    radius: 18,
    radiusSmall: 12,
    shadow: [BoxShadow(color: Color(0x59000000), blurRadius: 24, offset: Offset(0, 8))],
    buttonGradient: LinearGradient(
      begin: Alignment.topLeft,
      end: Alignment.bottomRight,
      colors: [Color(0xFFE6CC94), Color(0xFFB8945A)],
    ),
  );

  static const ivory = BidPalette(
    isDark: false,
    bg: Color(0xFFF7F4EE),
    surface: Colors.white,
    surfaceAlt: Color(0xFFEFEAE0),
    text: Color(0xFF1C2321),
    muted: Color(0xFF6B726E),
    faint: Color(0xFF9AA09C),
    line: Color(0xFFEBE5DA),
    primary: Color(0xFF0F5B47),
    onPrimary: Colors.white,
    primarySoft: Color(0xFFE3F2EA),
    accent: Color(0xFFB8935A),
    header: Color(0xFFF7F4EE),
    onHeader: Color(0xFF1C2321),
    price: Color(0xFF0F5B47),
    countdown: Color(0xFF9A3B26),
    countdownBg: Color(0xFFF8E9E3),
    ok: Color(0xFF0F7A52),
    okBg: Color(0xFFE3F2EA),
    bad: Color(0xFFB4442E),
    badBg: Color(0xFFF8E6E0),
    warn: Color(0xFF9A5B12),
    warnBg: Color(0xFFF6ECD9),
    won: Color(0xFF7A5A22),
    wonBg: Color(0xFFF4EAD3),
    navBg: Colors.white,
    navOn: Color(0xFF0F5B47),
    radius: 20,
    radiusSmall: 14,
    shadow: [
      BoxShadow(color: Color(0x0A1C2321), blurRadius: 2, offset: Offset(0, 1)),
      BoxShadow(color: Color(0x0F1C2321), blurRadius: 18, offset: Offset(0, 6)),
    ],
  );

  static const navy = BidPalette(
    isDark: false,
    bg: Color(0xFFF2F3F6),
    surface: Colors.white,
    surfaceAlt: Color(0xFFECEEF2),
    text: Color(0xFF111827),
    muted: Color(0xFF6B7280),
    faint: Color(0xFF9CA3AF),
    line: Color(0xFFE4E6EB),
    primary: Color(0xFF14213D),
    onPrimary: Colors.white,
    primarySoft: Color(0xFFE6E9F0),
    accent: Color(0xFFD4A12A),
    header: Color(0xFF14213D),
    onHeader: Colors.white,
    price: Color(0xFF14213D),
    countdown: Color(0xFF14213D),
    countdownBg: Color(0xFFFBF1D9),
    ok: Color(0xFF15803D),
    okBg: Color(0xFFE5F4EA),
    bad: Color(0xFFB91C1C),
    badBg: Color(0xFFFDECEC),
    warn: Color(0xFFB07F12),
    warnBg: Color(0xFFFBF1D9),
    won: Color(0xFF14213D),
    wonBg: Color(0xFFF6DD9C),
    navBg: Colors.white,
    navOn: Color(0xFF14213D),
    radius: 14,
    radiusSmall: 10,
    shadow: [
      BoxShadow(color: Color(0x0D111827), blurRadius: 2, offset: Offset(0, 1)),
      BoxShadow(color: Color(0x12111827), blurRadius: 14, offset: Offset(0, 4)),
    ],
  );

  static BidPalette of(AppThemeId id) => switch (id) {
        AppThemeId.current => current,
        AppThemeId.noir => noir,
        AppThemeId.ivory => ivory,
        AppThemeId.navy => navy,
      };

  /// พื้นปุ่มหลัก (ไล่สีถ้าธีมมี)
  BoxDecoration buttonDecoration() => BoxDecoration(
        color: buttonGradient == null ? primary : null,
        gradient: buttonGradient,
        borderRadius: BorderRadius.circular(radiusSmall),
      );

  /// สีตัวอักษร/ไอคอนบนพื้นสีเข้มของสถานะ (ok/bad/warn/accent) · ธีมมืดสีพวกนั้นสว่าง จึงใช้สีพื้นมืดแทนขาว
  Color get onStrong => isDark ? bg : surface;

  /// กล่องการ์ดมาตรฐาน
  BoxDecoration cardDecoration() => BoxDecoration(
        color: surface,
        borderRadius: BorderRadius.circular(radius),
        border: Border.all(color: line),
        boxShadow: shadow,
      );

  @override
  BidPalette copyWith() => this;

  @override
  BidPalette lerp(covariant ThemeExtension<BidPalette>? other, double t) {
    if (other is! BidPalette) return this;
    Color c(Color a, Color b) => Color.lerp(a, b, t)!;
    return BidPalette(
      isDark: t < .5 ? isDark : other.isDark,
      bg: c(bg, other.bg),
      surface: c(surface, other.surface),
      surfaceAlt: c(surfaceAlt, other.surfaceAlt),
      text: c(text, other.text),
      muted: c(muted, other.muted),
      faint: c(faint, other.faint),
      line: c(line, other.line),
      primary: c(primary, other.primary),
      onPrimary: c(onPrimary, other.onPrimary),
      primarySoft: c(primarySoft, other.primarySoft),
      accent: c(accent, other.accent),
      header: c(header, other.header),
      onHeader: c(onHeader, other.onHeader),
      price: c(price, other.price),
      countdown: c(countdown, other.countdown),
      countdownBg: c(countdownBg, other.countdownBg),
      ok: c(ok, other.ok),
      okBg: c(okBg, other.okBg),
      bad: c(bad, other.bad),
      badBg: c(badBg, other.badBg),
      warn: c(warn, other.warn),
      warnBg: c(warnBg, other.warnBg),
      won: c(won, other.won),
      wonBg: c(wonBg, other.wonBg),
      navBg: c(navBg, other.navBg),
      navOn: c(navOn, other.navOn),
      radius: radius + (other.radius - radius) * t,
      radiusSmall: radiusSmall + (other.radiusSmall - radiusSmall) * t,
      shadow: t < .5 ? shadow : other.shadow,
      buttonGradient: t < .5 ? buttonGradient : other.buttonGradient,
    );
  }
}

extension BidPaletteX on BuildContext {
  /// สีของธีมที่ใช้อยู่ (ไม่มีธีม = แบบปัจจุบัน)
  BidPalette get bp => Theme.of(this).extension<BidPalette>() ?? BidPalette.current;
}
