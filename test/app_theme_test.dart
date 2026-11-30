import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vieneu_app/theme/app_theme.dart';
import 'package:vieneu_app/theme/design_tokens.dart';

void main() {
  test('light and dark themes use Vie tokens for the main surfaces', () {
    final light = AppTheme.light();
    final dark = AppTheme.dark();
    expect(light.brightness, Brightness.light);
    expect(dark.brightness, Brightness.dark);
    expect(light.colorScheme.primary, AppColors.primary);
    expect(light.scaffoldBackgroundColor, AppColors.canvas);
    expect(dark.scaffoldBackgroundColor, AppColors.darkCanvas);
    expect(light.textTheme.bodyMedium?.fontFamily, 'Be Vietnam Pro');
    expect(light.textTheme.headlineSmall?.fontSize, 18);
  });

  test('dark color scheme follows the dark Vie roles', () {
    final dark = AppTheme.dark();
    expect(dark.colorScheme.primary, AppColors.darkPrimary);
    expect(dark.colorScheme.onPrimary, AppColors.darkOnPrimary);
    expect(dark.colorScheme.surface, AppColors.darkSurface);
    expect(dark.colorScheme.surfaceContainerLow, AppColors.darkSurfaceLow);
    expect(dark.colorScheme.outlineVariant, AppColors.darkOutlineVariant);
    expect(dark.dividerTheme.color, AppColors.darkOutlineVariant);
  });

  test('theme mode controller defaults to dark and supports light', () {
    final c = ThemeModeController();
    expect(c.value, ThemeMode.dark);
    c.setMode(ThemeMode.light);
    expect(c.value, ThemeMode.light);
  });
}
