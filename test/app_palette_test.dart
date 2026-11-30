import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:vieneu_app/theme/app_palette.dart';
import 'package:vieneu_app/theme/app_theme.dart';
import 'package:vieneu_app/theme/design_tokens.dart';

Future<AppPalette> _paletteFor(WidgetTester tester, ThemeData theme) async {
  await tester.pumpWidget(const SizedBox.shrink());
  late AppPalette palette;
  await tester.pumpWidget(MaterialApp(
    theme: theme,
    home: Builder(builder: (context) {
      palette = AppPalette.of(context);
      return const SizedBox.shrink();
    }),
  ));
  return palette;
}

void main() {
  testWidgets('light palette resolves Vie roles', (tester) async {
    final p = await _paletteFor(tester, AppTheme.light());
    expect(p.canvas, AppColors.canvas);
    expect(p.surface, AppColors.surface);
    expect(p.surfaceContainer, AppColors.surfaceContainer);
    expect(p.surfaceContainerLow, AppColors.surfaceContainerLow);
    expect(p.surfaceContainerHigh, AppColors.surfaceContainerHigh);
    expect(p.primary, AppColors.primary);
    expect(p.onPrimary, Colors.white);
    expect(p.primaryContainer, AppColors.primaryContainer);
    expect(p.onPrimaryContainer, Colors.white);
    expect(p.primaryFixed, AppColors.primaryFixed);
    expect(p.secondary, AppColors.secondary);
    expect(p.secondaryContainer, AppColors.secondaryContainer);
    expect(p.tertiary, AppColors.tertiary);
    expect(p.tertiaryContainer, AppColors.tertiaryContainer);
    expect(p.onTertiaryContainer, AppColors.onTertiaryContainer);
    expect(p.tertiaryFixed, AppColors.tertiaryFixed);
    expect(p.outline, AppColors.outline);
    expect(p.outlineVariant, AppColors.outlineVariant);
    expect(p.ink, AppColors.ink);
    expect(p.inkSoft, AppColors.inkSoft);
    expect(p.divider, AppColors.divider);
    expect(p.accent, AppColors.accent);
    expect(p.highlight, AppColors.highlight);
  });

  testWidgets('dark palette resolves dark counterparts for every role',
      (tester) async {
    final p = await _paletteFor(tester, AppTheme.dark());
    expect(p.canvas, AppColors.darkCanvas);
    expect(p.surface, AppColors.darkSurface);
    expect(p.surfaceContainer, AppColors.darkSurfaceContainer);
    expect(p.surfaceContainerLow, AppColors.darkSurfaceLow);
    expect(p.surfaceContainerHigh, AppColors.darkSurfaceHigh);
    expect(p.primary, AppColors.darkPrimary);
    expect(p.onPrimary, AppColors.darkOnPrimary);
    expect(p.primaryContainer, AppColors.darkPrimaryContainer);
    expect(p.onPrimaryContainer, AppColors.darkInk);
    expect(p.primaryFixed, AppColors.darkPrimaryFixed);
    expect(p.secondary, AppColors.darkSecondary);
    expect(p.secondaryContainer, AppColors.darkSecondaryContainer);
    expect(p.tertiary, AppColors.darkAccent);
    expect(p.tertiaryContainer, AppColors.darkPrimaryContainer);
    expect(p.onTertiaryContainer, AppColors.darkOnTertiary);
    expect(p.tertiaryFixed, AppColors.darkTertiaryFixed);
    expect(p.outline, AppColors.darkOutline);
    expect(p.outlineVariant, AppColors.darkOutlineVariant);
    expect(p.ink, AppColors.darkInk);
    expect(p.inkSoft, AppColors.darkInkSoft);
    expect(p.divider, AppColors.darkDivider);
    expect(p.accent, AppColors.darkAccent);
    expect(p.highlight, AppColors.darkHighlight);
  });

  testWidgets('light after dark resolves light, not a cached global brightness',
      (tester) async {
    await _paletteFor(tester, AppTheme.dark());
    final p = await _paletteFor(tester, AppTheme.light());
    expect(p.surface, AppColors.surface);
    expect(p.ink, AppColors.ink);
    expect(p.onPrimary, Colors.white);
  });
}
