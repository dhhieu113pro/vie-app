import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:vie_app/app.dart';
import 'package:vie_app/app_brand.dart';
import 'package:vie_app/app_startup.dart';
import 'package:vie_app/theme/design_tokens.dart';

double splashLogoSizeForTest(BoxConstraints constraints) =>
    splashLogoSize(constraints);

Future<App> _neverLoads() => Completer<App>().future;

void main() {
  testWidgets('shows the branded frame while startup services are still loading',
      (tester) async {
    final app = Completer<App>();
    var started = false;
    await tester.pumpWidget(AppStartup(load: () {
      started = true;
      return app.future;
    }));

    expect(started, isTrue);
    expect(find.bySemanticsLabel('Vie'), findsOneWidget);
    final splashTheme = Theme.of(tester.element(find.byType(Scaffold)));
    expect(splashTheme.brightness, Brightness.dark);
    expect(splashTheme.scaffoldBackgroundColor, AppColors.darkCanvas);
    expect(find.byKey(const ValueKey('Kệ sách')), findsNothing);

    app.complete(const App());
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('Kệ sách')), findsOneWidget);
    expect(find.bySemanticsLabel('Đang mở Vie'), findsNothing);
  });

  testWidgets('the startup logo fits the screen at its square ratio',
      (tester) async {
    for (final size in [
      const Size(320, 568),
      const Size(390, 844),
      const Size(1024, 768),
    ]) {
      await tester.binding.setSurfaceSize(size);
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await tester.pumpWidget(
        MediaQuery(
          data: MediaQueryData(size: size),
          child: const AppStartup(load: _neverLoads),
        ),
      );

      final image = tester.widget<Image>(
        find.byWidgetPredicate((widget) => widget is Image),
      );
      expect(image.width, splashLogoSizeForTest(BoxConstraints.tight(size)));
      expect(image.height, image.width);
      expect(find.bySemanticsLabel(appName), findsOneWidget);

      if (size.width == 320) expect(image.width, greaterThanOrEqualTo(128));
      if (size.width == 1024) expect(image.width, 220);
    }
  });

  testWidgets('a failed startup can be retried', (tester) async {
    var attempts = 0;
    await tester.pumpWidget(AppStartup(load: () async {
      if (attempts++ == 0) throw StateError('storage unavailable');
      return const App();
    }));
    await tester.pumpAndSettle();
    expect(find.text('Không thể mở Vie.'), findsOneWidget);
    await tester.tap(find.text('Thử lại'));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('Kệ sách')), findsOneWidget);
    expect(attempts, 2);
  });
}
