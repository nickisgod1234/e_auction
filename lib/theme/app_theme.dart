import 'package:e_auction/theme/bid_palette.dart';
import 'package:e_auction/utils/tool_utility.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

export 'bid_palette.dart';

/// ธีมของแอป BidDee · มี 4 แบบ ([AppThemeId]) ใช้ฟอนต์ Prompt ทั้งแอป
/// เลือกธีมที่ใช้ได้ที่ [ThemeController]
class AppTheme {
  AppTheme._();

  static const String appTitle = 'BidDee';

  /// ThemeData ของธีม [id] (สีทั้งหมดมาจาก [BidPalette])
  static ThemeData build(AppThemeId id) {
    final p = BidPalette.of(id);
    final brightness = p.isDark ? Brightness.dark : Brightness.light;
    final scheme = ColorScheme(
      brightness: brightness,
      primary: p.primary,
      onPrimary: p.onPrimary,
      primaryContainer: p.primarySoft,
      onPrimaryContainer: p.text,
      secondary: p.accent,
      onSecondary: p.isDark ? p.onPrimary : Colors.white,
      secondaryContainer: p.surfaceAlt,
      onSecondaryContainer: p.text,
      tertiary: p.accent,
      onTertiary: p.onPrimary,
      error: p.bad,
      onError: p.isDark ? p.onPrimary : Colors.white,
      errorContainer: p.badBg,
      onErrorContainer: p.bad,
      surface: p.surface,
      onSurface: p.text,
      onSurfaceVariant: p.muted,
      surfaceContainerLowest: p.surface,
      surfaceContainerLow: p.surface,
      surfaceContainer: p.surface,
      surfaceContainerHigh: p.surface,
      surfaceContainerHighest: p.surfaceAlt,
      outline: p.line,
      outlineVariant: p.line,
      shadow: Colors.black,
      inverseSurface: p.text,
      onInverseSurface: p.bg,
      inversePrimary: p.accent,
      surfaceTint: Colors.transparent,
    );
    final rs = BorderRadius.circular(p.radiusSmall);
    final r = BorderRadius.circular(p.radius);
    final base = ThemeData(
      useMaterial3: true,
      brightness: brightness,
      colorScheme: scheme,
      fontFamily: FontFamily.promptRegular,
    );
    final textTheme = base.textTheme.apply(
      fontFamily: FontFamily.promptRegular,
      bodyColor: p.text,
      displayColor: p.text,
    );
    final headerIsLight = ThemeData.estimateBrightnessForColor(p.header) == Brightness.light;
    return base.copyWith(
      scaffoldBackgroundColor: p.bg,
      canvasColor: p.surface,
      cardColor: p.surface,
      dividerColor: p.line,
      hintColor: p.faint,
      disabledColor: p.faint,
      textTheme: textTheme,
      primaryTextTheme: textTheme,
      iconTheme: IconThemeData(color: p.text),
      appBarTheme: AppBarTheme(
        backgroundColor: p.header,
        foregroundColor: p.onHeader,
        surfaceTintColor: Colors.transparent,
        elevation: id == AppThemeId.current ? 2 : 0,
        centerTitle: false,
        iconTheme: IconThemeData(color: p.onHeader),
        actionsIconTheme: IconThemeData(color: p.onHeader),
        titleTextStyle: TextStyle(
          fontFamily: FontFamily.promptRegular,
          fontSize: 18,
          fontWeight: FontWeight.w600,
          color: p.onHeader,
        ),
        systemOverlayStyle: headerIsLight ? SystemUiOverlayStyle.dark : SystemUiOverlayStyle.light,
      ),
      cardTheme: CardTheme(
        color: p.surface,
        surfaceTintColor: Colors.transparent,
        elevation: p.isDark ? 0 : 1,
        shadowColor: const Color(0x1F000000),
        shape: RoundedRectangleBorder(borderRadius: r, side: BorderSide(color: p.line)),
      ),
      dialogTheme: DialogTheme(
        backgroundColor: p.surface,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(borderRadius: r),
        titleTextStyle: TextStyle(
            fontFamily: FontFamily.promptRegular, fontSize: 18, fontWeight: FontWeight.w600, color: p.text),
        contentTextStyle: TextStyle(fontFamily: FontFamily.promptRegular, fontSize: 15, color: p.text),
      ),
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: p.surface,
        modalBackgroundColor: p.surface,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.vertical(top: Radius.circular(p.radius + 4))),
      ),
      snackBarTheme: SnackBarThemeData(
        backgroundColor: p.isDark ? p.surfaceAlt : p.text,
        contentTextStyle: TextStyle(
            fontFamily: FontFamily.promptRegular, color: p.isDark ? p.text : p.surface),
        actionTextColor: p.accent,
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: rs),
      ),
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          backgroundColor: p.primary,
          foregroundColor: p.onPrimary,
          disabledBackgroundColor: p.surfaceAlt,
          disabledForegroundColor: p.faint,
          elevation: 0,
          textStyle: const TextStyle(fontFamily: FontFamily.promptRegular, fontWeight: FontWeight.w600),
          shape: RoundedRectangleBorder(borderRadius: rs),
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: p.primary,
          foregroundColor: p.onPrimary,
          shape: RoundedRectangleBorder(borderRadius: rs),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: p.isDark ? p.accent : p.primary,
          side: BorderSide(color: p.line),
          shape: RoundedRectangleBorder(borderRadius: rs),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(foregroundColor: p.isDark ? p.accent : p.primary),
      ),
      floatingActionButtonTheme: FloatingActionButtonThemeData(
        backgroundColor: p.primary,
        foregroundColor: p.onPrimary,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(p.radius)),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: p.isDark ? const Color(0xFF1A1917) : p.surface,
        hintStyle: TextStyle(color: p.faint),
        labelStyle: TextStyle(color: p.muted),
        floatingLabelStyle: TextStyle(color: p.isDark ? p.accent : p.primary),
        prefixIconColor: p.muted,
        suffixIconColor: p.muted,
        border: OutlineInputBorder(borderRadius: rs, borderSide: BorderSide(color: p.line)),
        enabledBorder: OutlineInputBorder(borderRadius: rs, borderSide: BorderSide(color: p.line)),
        focusedBorder:
            OutlineInputBorder(borderRadius: rs, borderSide: BorderSide(color: p.primary, width: 1.6)),
        errorBorder: OutlineInputBorder(borderRadius: rs, borderSide: BorderSide(color: p.bad)),
      ),
      chipTheme: ChipThemeData(
        backgroundColor: p.surface,
        selectedColor: p.primarySoft,
        labelStyle: TextStyle(fontFamily: FontFamily.promptRegular, color: p.text),
        side: BorderSide(color: p.line),
        shape: const StadiumBorder(),
      ),
      tabBarTheme: TabBarTheme(
        labelColor: p.isDark ? p.accent : p.primary,
        unselectedLabelColor: p.muted,
        indicatorColor: p.isDark ? p.accent : p.primary,
        dividerColor: p.line,
        labelStyle: const TextStyle(fontFamily: FontFamily.promptRegular, fontWeight: FontWeight.w600),
        unselectedLabelStyle: const TextStyle(fontFamily: FontFamily.promptRegular),
      ),
      bottomNavigationBarTheme: BottomNavigationBarThemeData(
        backgroundColor: p.navBg,
        selectedItemColor: p.navOn,
        unselectedItemColor: p.faint,
        type: BottomNavigationBarType.fixed,
        selectedLabelStyle: const TextStyle(fontFamily: FontFamily.promptRegular, fontSize: 11),
        unselectedLabelStyle: const TextStyle(fontFamily: FontFamily.promptRegular, fontSize: 11),
      ),
      listTileTheme: ListTileThemeData(iconColor: p.muted, textColor: p.text),
      dividerTheme: DividerThemeData(color: p.line, thickness: 1),
      progressIndicatorTheme: ProgressIndicatorThemeData(color: p.primary, linearTrackColor: p.surfaceAlt),
      // สวิตช์: ตอนเปิดรางสีหลัก + ไอคอนถูกบนปุ่ม ให้ดูออกทันทีว่าเปิดอยู่ (รายงานไล่ใช้แอปข้อ 15)
      switchTheme: SwitchThemeData(
        thumbIcon: WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.selected)
            ? Icon(Icons.check, size: 16, color: p.primary)
            : null),
        thumbColor: WidgetStateProperty.resolveWith(
            (s) => s.contains(WidgetState.selected) ? p.onPrimary : p.faint),
        trackColor: WidgetStateProperty.resolveWith(
            (s) => s.contains(WidgetState.selected) ? p.primary : p.surfaceAlt),
        trackOutlineColor: WidgetStateProperty.resolveWith(
            (s) => s.contains(WidgetState.selected) ? p.primary : p.line),
      ),
      checkboxTheme: CheckboxThemeData(
        fillColor: WidgetStateProperty.resolveWith(
            (s) => s.contains(WidgetState.selected) ? p.primary : Colors.transparent),
        checkColor: WidgetStatePropertyAll(p.onPrimary),
        side: BorderSide(color: p.muted),
      ),
      radioTheme: RadioThemeData(
        fillColor: WidgetStateProperty.resolveWith(
            (s) => s.contains(WidgetState.selected) ? p.primary : p.muted),
      ),
      popupMenuTheme: PopupMenuThemeData(
        color: p.surface,
        surfaceTintColor: Colors.transparent,
        textStyle: TextStyle(fontFamily: FontFamily.promptRegular, color: p.text),
      ),
      extensions: [
        p,
        CustomThemeExtension(primaryColor: p.primary, secondaryColor: p.primarySoft, accentColor: p.accent),
      ],
    );
  }
}

// สีหลักแบบเดิม (หน้าที่ยังเรียก context.customTheme) · ตอนนี้มาจากธีมที่เลือกอยู่
class CustomThemeExtension extends ThemeExtension<CustomThemeExtension> {
  final Color primaryColor;
  final Color secondaryColor;
  final Color accentColor;

  const CustomThemeExtension({
    required this.primaryColor,
    required this.secondaryColor,
    required this.accentColor,
  });

  @override
  ThemeExtension<CustomThemeExtension> copyWith({
    Color? primaryColor,
    Color? secondaryColor,
    Color? accentColor,
  }) {
    return CustomThemeExtension(
      primaryColor: primaryColor ?? this.primaryColor,
      secondaryColor: secondaryColor ?? this.secondaryColor,
      accentColor: accentColor ?? this.accentColor,
    );
  }

  @override
  ThemeExtension<CustomThemeExtension> lerp(
    covariant ThemeExtension<CustomThemeExtension>? other,
    double t,
  ) {
    if (other is! CustomThemeExtension) {
      return this;
    }
    return CustomThemeExtension(
      primaryColor: Color.lerp(primaryColor, other.primaryColor, t)!,
      secondaryColor: Color.lerp(secondaryColor, other.secondaryColor, t)!,
      accentColor: Color.lerp(accentColor, other.accentColor, t)!,
    );
  }
}

extension CustomThemeExtensionX on BuildContext {
  CustomThemeExtension get customTheme =>
      Theme.of(this).extension<CustomThemeExtension>() ??
      CustomThemeExtension(
        primaryColor: BidPalette.current.primary,
        secondaryColor: BidPalette.current.primarySoft,
        accentColor: BidPalette.current.accent,
      );
}
