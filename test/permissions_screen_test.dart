import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:vie_app/l10n/locale_controller.dart';
import 'package:vie_app/l10n/strings.dart';
import 'package:vie_app/screens/permissions_screen.dart';
import 'package:vie_app/screens/settings_screen.dart';
import 'package:vie_app/theme/app_theme.dart';

const _channel = MethodChannel('vieneu/permissions');
const _request = Key('permission-notifications-request');

void main() {
  final messenger =
      TestWidgetsFlutterBinding.ensureInitialized().defaultBinaryMessenger;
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

  testWidgets('blocked notification permission opens Android settings', (
    tester,
  ) async {
    final calls = <String>[];
    messenger.setMockMethodCallHandler(_channel, (call) async {
      calls.add(call.method);
      return call.method == 'notificationStatus' ? 'blocked' : null;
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
    expect(
      find.text('Notifications are blocked on this device.'),
      findsOneWidget,
    );
    expect(find.byKey(_request), findsNothing);
    await tester.tap(
      find.byKey(const Key('permission-notifications-settings')),
    );
    await tester.pumpAndSettle();
    expect(calls, ['notificationStatus', 'openNotificationSettings']);
  });

  testWidgets(
    'Permissions explains document access without an import shortcut',
    (tester) async {
      final locale = LocaleController(const Locale('en'));
      final theme = ThemeModeController();
      addTearDown(locale.dispose);
      addTearDown(theme.dispose);
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SettingsScreen(
              localeController: locale,
              themeModeController: theme,
            ),
          ),
        ),
      );
      final permissions = find.byKey(const Key('settings-permissions'));
      await tester.ensureVisible(permissions);
      await tester.tap(permissions);
      await tester.pumpAndSettle();
      expect(find.text('Permissions & Notifications'), findsOneWidget);
      expect(
        find.textContaining('Vie gets access to the file you select'),
        findsOneWidget,
      );
      expect(find.byKey(const Key('permission-storage')), findsNothing);
    },
  );
}
