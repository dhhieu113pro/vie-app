import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vie_app/theme/design_tokens.dart';

void main() {
  test('launch and reader share the dark paper canvas', () {
    expect(AppColors.darkCanvas.toARGB32(), 0xFF1A1814);
  });

  test('text stays readable on every paper surface', () {
    double contrast(Color a, Color b) {
      final (x, y) = (a.computeLuminance() + 0.05, b.computeLuminance() + 0.05);
      return x > y ? x / y : y / x;
    }

    for (final (text, surfaces) in [
      (
        [AppColors.ink, AppColors.inkSoft, AppColors.primary],
        [
          AppColors.canvas,
          AppColors.surface,
          AppColors.surfaceContainerHigh,
          AppColors.highlight,
        ],
      ),
      (
        [AppColors.darkInk, AppColors.darkInkSoft, AppColors.darkPrimary],
        [
          AppColors.darkCanvas,
          AppColors.darkSurface,
          AppColors.darkSurfaceHigh,
          AppColors.darkHighlight,
        ],
      ),
    ]) {
      for (final color in text) {
        for (final surface in surfaces) {
          expect(
            contrast(color, surface),
            greaterThanOrEqualTo(4.5),
            reason: '$color on $surface',
          );
        }
      }
    }
    expect(contrast(Colors.white, AppColors.primary), greaterThan(4.5));
    expect(
      contrast(AppColors.darkOnPrimary, AppColors.darkPrimary),
      greaterThan(4.5),
    );
  });

  test('Be Vietnam Pro type scale matches the Stitch design', () {
    expect(AppType.headlineLg.fontFamily, 'Be Vietnam Pro');
    expect(AppType.headlineLg.fontSize, 30);
    expect(AppType.headlineLg.height, 38 / 30);
    expect(AppType.headlineLg.fontWeight, FontWeight.w700);
    expect(AppType.headlineMd.fontSize, 22);
    expect(AppType.headlineSm.fontSize, 18);
    expect(AppType.bodyLg.fontSize, 17);
    expect(AppType.bodyLg.height, 28 / 17);
    expect(AppType.bodyMd.fontSize, 15);
    expect(AppType.bodySm.fontSize, 13);
    expect(AppType.labelLg.fontSize, 15);
    expect(AppType.labelMd.fontSize, 13);
    expect(AppType.labelSm.fontSize, 11);
    expect(AppType.labelSm.height, 14 / 11);
  });
}
