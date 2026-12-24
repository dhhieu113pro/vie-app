import 'package:material_ui/material_ui.dart';

/// Vie’s paper-and-green color roles.
abstract final class AppColors {
  static const Color canvas = Color(0xFFF6F1E7);
  static const Color surface = Color(0xFFFFFBF3);
  static const Color surfaceContainer = Color(0xFFEFE8DA);
  static const Color surfaceContainerLow = Color(0xFFFBF6EC);
  static const Color surfaceContainerHigh = Color(0xFFE8DFCE);
  static const Color primary = Color(0xFF1F5C4D);
  static const Color primaryContainer = Color(0xFF2B6B5A);
  static const Color secondary = Color(0xFF5A5347);
  static const Color tertiary = Color(0xFF2F5D52);
  static const Color tertiaryContainer = Color(0xFF2F4F46);
  static const Color onTertiaryContainer = Color(0xFFDCEBE3);
  static const Color tertiaryFixed = Color(0xFFDDE7DC);
  static const Color secondaryContainer = Color(0xFFD9E6D8);
  static const Color primaryFixed = Color(0xFFCFE0D4);
  static const Color outline = Color(0xFF746B5D);
  static const Color outlineVariant = Color(0xFFD6CBB7);
  static const Color ink = Color(0xFF25211A);
  static const Color inkSoft = Color(0xFF5C5548);
  static const Color inkFaint = Color(0xFF746B5D);
  static const Color divider = Color(0xFFE6DDCC);
  static const Color accent = Color(0xFF1F5C4D);
  static const Color highlight = Color(0xFFD9E6D8);

  static const Color darkCanvas = Color(0xFF1A1814);
  static const Color darkSurface = Color(0xFF26231D);
  static const Color darkInk = Color(0xFFF0E9DB);
  static const Color darkInkSoft = Color(0xFFC4BAA8);
  static const Color darkSurfaceLow = Color(0xFF211E19);
  static const Color darkSurfaceContainer = Color(0xFF2E2A23);
  static const Color darkSurfaceHigh = Color(0xFF39342B);
  static const Color darkPrimary = Color(0xFF8CCDB8);
  static const Color darkOnPrimary = Color(0xFF10231D);
  static const Color darkPrimaryContainer = Color(0xFF2C4A40);
  static const Color darkSecondary = Color(0xFFC9BFAE);
  static const Color darkSecondaryContainer = Color(0xFF2E4038);
  static const Color darkAccent = Color(0xFF8CCDB8);
  static const Color darkOnTertiary = Color(0xFFF0E9DB);
  static const Color darkHighlight = Color(0xFF2E4038);
  static const Color darkDivider = Color(0xFF332F27);
  static const Color darkOutline = Color(0xFFA89E8C);
  static const Color darkOutlineVariant = Color(0xFF463F34);
  static const Color darkPrimaryFixed = Color(0xFF3F5A50);
  static const Color darkTertiaryFixed = Color(0xFF45534B);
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
