import 'package:material_ui/material_ui.dart';
import 'package:vieneu_app/theme/design_tokens.dart';

/// Resolves Vie’s color roles against the active theme brightness.
///
/// Screens use this instead of the light-only [AppColors] constants so that
/// cards, text and accents follow the in-app theme switch.
class AppPalette {
  const AppPalette(this.brightness);

  factory AppPalette.of(BuildContext context) =>
      AppPalette(Theme.of(context).brightness);

  final Brightness brightness;

  bool get _dark => brightness == Brightness.dark;

  Color get canvas => _dark ? AppColors.darkCanvas : AppColors.canvas;
  Color get surface => _dark ? AppColors.darkSurface : AppColors.surface;
  Color get surfaceContainer =>
      _dark ? AppColors.darkSurfaceContainer : AppColors.surfaceContainer;
  Color get surfaceContainerLow =>
      _dark ? AppColors.darkSurfaceLow : AppColors.surfaceContainerLow;
  Color get surfaceContainerHigh =>
      _dark ? AppColors.darkSurfaceHigh : AppColors.surfaceContainerHigh;
  Color get primary => _dark ? AppColors.darkPrimary : AppColors.primary;
  Color get onPrimary => _dark ? AppColors.darkOnPrimary : Colors.white;
  Color get primaryContainer =>
      _dark ? AppColors.darkPrimaryContainer : AppColors.primaryContainer;
  Color get onPrimaryContainer => _dark ? AppColors.darkInk : Colors.white;
  Color get primaryFixed =>
      _dark ? AppColors.darkPrimaryFixed : AppColors.primaryFixed;
  Color get secondary => _dark ? AppColors.darkSecondary : AppColors.secondary;
  Color get secondaryContainer =>
      _dark ? AppColors.darkSecondaryContainer : AppColors.secondaryContainer;
  Color get tertiary => _dark ? AppColors.darkAccent : AppColors.tertiary;
  Color get tertiaryContainer =>
      _dark ? AppColors.darkPrimaryContainer : AppColors.tertiaryContainer;
  Color get onTertiaryContainer =>
      _dark ? AppColors.darkOnTertiary : AppColors.onTertiaryContainer;
  Color get tertiaryFixed =>
      _dark ? AppColors.darkTertiaryFixed : AppColors.tertiaryFixed;
  Color get outline => _dark ? AppColors.darkOutline : AppColors.outline;
  Color get outlineVariant =>
      _dark ? AppColors.darkOutlineVariant : AppColors.outlineVariant;
  Color get ink => _dark ? AppColors.darkInk : AppColors.ink;
  Color get inkSoft => _dark ? AppColors.darkInkSoft : AppColors.inkSoft;
  Color get divider => _dark ? AppColors.darkDivider : AppColors.divider;
  Color get accent => _dark ? AppColors.darkAccent : AppColors.accent;
  Color get highlight => _dark ? AppColors.darkHighlight : AppColors.highlight;
}
