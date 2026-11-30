import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:vieneu_app/app.dart';
import 'package:vieneu_app/app_brand.dart';
import 'package:vieneu_app/theme/app_theme.dart';

/// Keeps the square brand mark readable on small phones without crowding tablets.
double splashLogoSize(BoxConstraints constraints) {
  final shortest = constraints.hasBoundedHeight && constraints.hasBoundedWidth
      ? math.min(constraints.maxWidth, constraints.maxHeight)
      : constraints.maxWidth;
  return (shortest * 0.32).clamp(128.0, 220.0);
}

/// Shows the Flutter startup frame before opening storage or media services.
class AppStartup extends StatefulWidget {
  const AppStartup({super.key, required this.load});

  final Future<App> Function() load;

  @override
  State<AppStartup> createState() => _AppStartupState();
}

class _AppStartupState extends State<AppStartup> {
  late Future<App> _app = WidgetsBinding.instance.endOfFrame.then(
    (_) => widget.load(),
  );

  @override
  Widget build(BuildContext context) => FutureBuilder<App>(
    future: _app,
    builder: (context, snapshot) {
      final app = snapshot.data;
      if (app != null) return app;
      return MaterialApp(
        title: appTitle,
        debugShowCheckedModeBanner: false,
        theme: AppTheme.dark(),
        builder: (context, child) => AnnotatedRegion<SystemUiOverlayStyle>(
          value: AppTheme.systemBars(Brightness.dark),
          child: child!,
        ),
        home: Scaffold(
          body: SafeArea(
            child: Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  LayoutBuilder(
                    builder: (context, constraints) {
                      final size = splashLogoSize(constraints);
                      return Image.asset(
                        appLogo,
                        width: size,
                        height: size,
                        fit: BoxFit.contain,
                        cacheWidth: math.min(
                          (size * MediaQuery.devicePixelRatioOf(context))
                              .round(),
                          512,
                        ),
                        semanticLabel: appName,
                      );
                    },
                  ),
                  const SizedBox(height: 16),
                  if (snapshot.connectionState == ConnectionState.done &&
                      snapshot.hasError) ...[
                    const Text('Không thể mở $appName.'),
                    TextButton(
                      onPressed: () {
                        final app = Future<App>.sync(widget.load);
                        setState(() {
                          _app = app;
                        });
                      },
                      child: const Text('Thử lại'),
                    ),
                  ] else
                    const SizedBox.square(
                      dimension: 20,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        semanticsLabel: 'Đang mở $appName',
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
      );
    },
  );
}
