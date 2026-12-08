import 'package:flutter/material.dart';
import '../../app_studio.dart';
import 'app_colors.dart';
import 'app_fonts.dart';

class AppTheme {
  const AppTheme._();

  static ThemeData light() => _build(Brightness.light);
  static ThemeData dark() => _build(Brightness.dark);

  static ThemeData _build(Brightness brightness) {
    final isDark = brightness == Brightness.dark;
    final cfg = AppStudio.config.value;

    final primary = isDark ? cfg.effDarkPrimary : cfg.primary;
    final secondary = isDark ? cfg.effDarkSecondary : cfg.secondary;
    final background = isDark ? cfg.effDarkBackground : cfg.background;
    final onSurface = isDark ? cfg.effDarkText : cfg.text;
    // لون الكتابة فوق اللون الأساسي: يُحسب حسب سطوعه ليبقى مقروءاً.
    final onPrimary =
        ThemeData.estimateBrightnessForColor(primary) == Brightness.dark
            ? Colors.white
            : AppColors.night;

    final scheme = ColorScheme.fromSeed(
      seedColor: primary,
      brightness: brightness,
    ).copyWith(
      primary: primary,
      onPrimary: onPrimary,
      secondary: secondary,
      surface: isDark ? background : Colors.white,
      onSurface: onSurface,
    );

    final family = AppFonts.embeddedFamily(cfg.font);
    final base = ThemeData(
      brightness: brightness,
      useMaterial3: true,
      fontFamily: family,
    );
    final textTheme = AppFonts.textTheme(cfg.font, base.textTheme).apply(
      bodyColor: scheme.onSurface,
      displayColor: scheme.onSurface,
      fontSizeFactor: cfg.bodySize / 14,
    );
    return ThemeData(
      useMaterial3: true,
      brightness: brightness,
      fontFamily: family,
      colorScheme: scheme,
      scaffoldBackgroundColor: background,
      textTheme: textTheme,
      appBarTheme: AppBarTheme(
        backgroundColor: background,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: false,
        titleTextStyle: textTheme.titleLarge?.copyWith(
          fontSize: cfg.titleSize,
          fontWeight: FontWeight.w800,
          color: scheme.onSurface,
        ),
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: scheme.surface,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        height: 70,
        indicatorColor: scheme.primary.withAlpha(36),
        labelTextStyle: WidgetStatePropertyAll(
          textTheme.labelMedium?.copyWith(fontWeight: FontWeight.w700),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: scheme.onSurface.withAlpha(12),
        contentPadding:
            const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(cfg.dbl('dsRadiusM')),
          borderSide: BorderSide.none,
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          minimumSize: const Size(0, 52),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(cfg.dbl('dsRadiusM')),
          ),
          textStyle: textTheme.labelLarge?.copyWith(
            fontWeight: FontWeight.w800,
            fontSize: 15,
          ),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          minimumSize: const Size(0, 46),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(cfg.dbl('dsRadiusS')),
          ),
          side: BorderSide(color: scheme.onSurface.withAlpha(40)),
          textStyle: textTheme.labelLarge?.copyWith(
            fontWeight: FontWeight.w700,
          ),
        ),
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(cfg.dbl('dsRadiusS')),
        ),
      ),
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: scheme.surface,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(
              top: Radius.circular(cfg.dbl('dsRadiusL'))),
        ),
      ),
      dividerTheme: DividerThemeData(
        color: scheme.onSurface.withAlpha(24),
        space: 1,
        thickness: 1,
      ),
    );
  }
}
