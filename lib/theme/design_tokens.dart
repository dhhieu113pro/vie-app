import 'package:material_ui/material_ui.dart';

/// Vie’s monochrome color roles.
abstract final class AppColors {
  static const Color canvas = Color(0xFFF8F8F8);
  static const Color surface = Color(0xFFFFFFFF);
  static const Color surfaceContainer = Color(0xFFEEEEEE);
  static const Color surfaceContainerLow = Color(0xFFF3F3F3);
  static const Color surfaceContainerHigh = Color(0xFFE8E8E8);
  static const Color primary = Color(0xFF141414);
  static const Color primaryContainer = Color(0xFF2B2B2B);
  static const Color secondary = Color(0xFF585858);
  static const Color tertiary = Color(0xFF303030);
  static const Color tertiaryContainer = Color(0xFF343434);
  static const Color onTertiaryContainer = Color(0xFFE6E6E6);
  static const Color tertiaryFixed = Color(0xFFDEDEDE);
  static const Color secondaryContainer = Color(0xFFE0E0E0);
  static const Color primaryFixed = Color(0xFFD8D8D8);
  static const Color outline = Color(0xFF767676);
  static const Color outlineVariant = Color(0xFFC5C5C5);
  static const Color ink = Color(0xFF191919);
  static const Color inkSoft = Color(0xFF454545);
  static const Color inkFaint = Color(0xFF767676);
  static const Color divider = Color(0xFFECECEC);
  static const Color accent = Color(0xFF303030);
  static const Color highlight = Color(0xFFE4E4E4);

  static const Color darkCanvas = Color(0xFF141414);
  static const Color darkSurface = Color(0xFF202020);
  static const Color darkInk = Color(0xFFF2F2F2);
  static const Color darkInkSoft = Color(0xFFC2C2C2);
  static const Color darkSurfaceLow = Color(0xFF1C1C1C);
  static const Color darkSurfaceContainer = Color(0xFF292929);
  static const Color darkSurfaceHigh = Color(0xFF333333);
  static const Color darkPrimary = Color(0xFFF5F5F5);
  static const Color darkOnPrimary = Color(0xFF151515);
  static const Color darkPrimaryContainer = Color(0xFF3A3A3A);
  static const Color darkSecondary = Color(0xFFC6C6C6);
  static const Color darkSecondaryContainer = Color(0xFF363636);
  static const Color darkAccent = Color(0xFFDDDDDD);
  static const Color darkOnTertiary = Color(0xFFF0F0F0);
  static const Color darkHighlight = Color(0xFF343434);
  static const Color darkDivider = Color(0xFF303030);
  static const Color darkOutline = Color(0xFFA0A0A0);
  static const Color darkOutlineVariant = Color(0xFF414141);
  static const Color darkPrimaryFixed = Color(0xFF494949);
  static const Color darkTertiaryFixed = Color(0xFF4A4A4A);
}

/// Be Vietnam Pro styles copied from the Stitch tailwind config.
abstract final class AppType {
  static const String fontFamily = 'Be Vietnam Pro';

  static const TextStyle headlineLg = TextStyle(
    fontFamily: fontFamily,
    fontSize: 30,
    height: 38 / 30,
    fontWeight: FontWeight.w700,
    letterSpacing: -0.02,
  );
  static const TextStyle headlineMd = TextStyle(
    fontFamily: fontFamily,
    fontSize: 22,
    height: 30 / 22,
    fontWeight: FontWeight.w600,
    letterSpacing: -0.015,
  );
  static const TextStyle headlineSm = TextStyle(
    fontFamily: fontFamily,
    fontSize: 18,
    height: 26 / 18,
    fontWeight: FontWeight.w600,
    letterSpacing: -0.01,
  );
  static const TextStyle bodyLg = TextStyle(
    fontFamily: fontFamily,
    fontSize: 17,
    height: 28 / 17,
  );
  static const TextStyle bodyMd = TextStyle(
    fontFamily: fontFamily,
    fontSize: 15,
    height: 24 / 15,
    letterSpacing: 0.005,
  );
  static const TextStyle bodySm = TextStyle(
    fontFamily: fontFamily,
    fontSize: 13,
    height: 18 / 13,
    letterSpacing: 0.01,
  );
  static const TextStyle labelLg = TextStyle(
    fontFamily: fontFamily,
    fontSize: 15,
    height: 20 / 15,
    fontWeight: FontWeight.w600,
    letterSpacing: 0.01,
  );
  static const TextStyle labelMd = TextStyle(
    fontFamily: fontFamily,
    fontSize: 13,
    height: 18 / 13,
    fontWeight: FontWeight.w500,
    letterSpacing: 0.015,
  );
  static const TextStyle labelSm = TextStyle(
    fontFamily: fontFamily,
    fontSize: 11,
    height: 14 / 11,
    fontWeight: FontWeight.w500,
    letterSpacing: 0.02,
  );

  static TextTheme get textTheme => const TextTheme(
        headlineLarge: headlineLg,
        headlineMedium: headlineMd,
        headlineSmall: headlineSm,
        bodyLarge: bodyLg,
        bodyMedium: bodyMd,
        bodySmall: bodySm,
        labelLarge: labelLg,
        labelMedium: labelMd,
        labelSmall: labelSm,
      );
}
