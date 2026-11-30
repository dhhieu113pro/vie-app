import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:vieneu_app/l10n/locale_controller.dart';
import 'package:vieneu_app/l10n/strings.dart';
import 'package:vieneu_app/screens/permissions_screen.dart';
import 'package:vieneu_app/screens/settings_screen.dart';
import 'package:vieneu_app/theme/app_theme.dart';

const _channel = MethodChannel('vieneu/permissions');
const _request = Key('permission-notifications-request');

void main() {
  final messenger = TestWidgetsFlutterBinding.ensureInitialized()
      .defaultBinaryMessenger;
  tearDown(() => messenger.setMockMethodCallHandler(_channel, null));

  testWidgets(
    'requests notification permission from the page and shows the result',
    (tester) async {
      final requests = <String>[];
      final response = Completer<String>();
      messenger.setMockMethodCallHandler(_channel, (call) async {
        requests.add(call.method);
        return switch (call.method) {
          'notificationStatus' => 'requestable',
          'requestNotifications' => await response.future,
          _ => throw MissingPluginException(),
        };
      });
      await tester.pumpWidget(
        MaterialApp(
          home: PermissionsScreen(
            strings: AppStrings(const Locale('en')),
            showNotifications: true,
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(requests, ['notificationStatus']);
      await tester.tap(find.byKey(_request));
      await tester.pump();
      expect(
        tester.widget<FilledButton>(find.byKey(_request)).onPressed,
        isNull,
      );
      response.complete('allowed');
      await tester.pumpAndSettle();
      expect(requests, ['notificationStatus', 'requestNotifications']);
      expect(find.text('Allowed'), findsOneWidget);
      expect(find.byKey(_request), findsNothing);
    },
  );

  testWidgets('shows a blocked notification status without a request button', (
    tester,
  ) async {
    messenger.setMockMethodCallHandler(_channel, (_) async => 'blocked');
    await tester.pumpWidget(
      MaterialApp(
        home: PermissionsScreen(
          strings: AppStrings(const Locale('en')),
          showNotifications: true,
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(
      find.text('Notifications are blocked on this device.'),
      findsOneWidget,
    );
    expect(find.byKey(_request), findsNothing);
  });

  testWidgets('Settings opens permissions and offers the file chooser', (
    tester,
  ) async {
    final locale = LocaleController(const Locale('en'));
    final theme = ThemeModeController();
    var imports = 0;
    addTearDown(locale.dispose);
    addTearDown(theme.dispose);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SettingsScreen(
            localeController: locale,
            themeModeController: theme,
            onImportDocument: () => imports++,
          ),
        ),
      ),
    );
    final permissions = find.byKey(const Key('settings-permissions'));
    await tester.ensureVisible(permissions);
    await tester.tap(permissions);
    await tester.pumpAndSettle();
    expect(find.text('Permissions & Notifications'), findsOneWidget);
    expect(find.textContaining('Vie can use its own storage'), findsOneWidget);
    await tester.tap(find.byKey(const Key('permission-storage')));
    expect(imports, 1);
  });
}
