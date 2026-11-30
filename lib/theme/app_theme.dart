import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:vieneu_app/theme/app_palette.dart';
import 'package:vieneu_app/theme/design_tokens.dart';

/// Shared monochrome theme for Vie.
class AppTheme {
  static const defaultMode = ThemeMode.dark;

  static ThemeData _base(Brightness brightness) {
    final p = AppPalette(brightness);
    final scheme =
        ColorScheme.fromSeed(
          seedColor: Colors.black,
          brightness: brightness,
          dynamicSchemeVariant: DynamicSchemeVariant.monochrome,
        ).copyWith(
          primary: p.primary,
          onPrimary: p.onPrimary,
          primaryContainer: p.primaryContainer,
          onPrimaryContainer: p.onPrimaryContainer,
          secondary: p.secondary,
          onSecondary: p.canvas,
          secondaryContainer: p.secondaryContainer,
          onSecondaryContainer: p.ink,
          tertiary: p.tertiary,
          onTertiary: p.canvas,
          tertiaryContainer: p.tertiaryContainer,
          onTertiaryContainer: p.onTertiaryContainer,
          surface: p.surface,
          onSurface: p.ink,
          onSurfaceVariant: p.inkSoft,
          surfaceContainerLowest: p.canvas,
          surfaceContainerLow: p.surfaceContainerLow,
          surfaceContainer: p.surfaceContainer,
          surfaceContainerHigh: p.surfaceContainerHigh,
          outline: p.outline,
          outlineVariant: p.outlineVariant,
        );
    return ThemeData(
      useMaterial3: true,
      brightness: brightness,
      fontFamily: AppType.fontFamily,
      colorScheme: scheme,
      scaffoldBackgroundColor: p.canvas,
      textTheme: AppType.textTheme.apply(bodyColor: p.ink, displayColor: p.ink),
      appBarTheme: AppBarTheme(
        backgroundColor: Colors.transparent,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        systemOverlayStyle: systemBars(brightness),
      ),
      dividerTheme: DividerThemeData(
        color: brightness == Brightness.dark ? p.outlineVariant : p.divider,
        space: 1,
        thickness: 1,
      ),
    );
  }

  static SystemUiOverlayStyle systemBars(Brightness brightness) {
    final dark = brightness == Brightness.dark;
    final style = dark ? SystemUiOverlayStyle.light : SystemUiOverlayStyle.dark;
    return style.copyWith(
      statusBarColor: Colors.transparent,
      systemNavigationBarColor: AppPalette(brightness).canvas,
      systemNavigationBarIconBrightness: dark
          ? Brightness.light
          : Brightness.dark,
      systemNavigationBarDividerColor: Colors.transparent,
    );
  }

  static ThemeData light() => _base(Brightness.light);
  static ThemeData dark() => _base(Brightness.dark);
}

/// Holds the active theme mode and notifies listeners on change.
class ThemeModeController extends ValueNotifier<ThemeMode> {
  ThemeModeController([super.initial = AppTheme.defaultMode]);

  void setMode(ThemeMode mode) => value = mode;
}
