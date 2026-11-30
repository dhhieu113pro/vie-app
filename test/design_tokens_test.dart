import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vieneu_app/theme/design_tokens.dart';

void main() {
  test('launch and reader share the dark canvas and neutral accents', () {
    expect(AppColors.darkCanvas.toARGB32(), 0xFF141414);
    expect(AppColors.darkPrimary.toARGB32(), 0xFFF5F5F5);
    expect(AppColors.primary, AppColors.darkCanvas);
    expect(AppColors.surface, Colors.white);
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
