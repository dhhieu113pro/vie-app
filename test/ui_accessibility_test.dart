import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:vie_app/app.dart';
import 'package:vie_app/app_shell.dart';
import 'package:vie_app/data/library.dart';
import 'package:vie_app/screens/library_screen.dart';
import 'package:vie_app/screens/reader_screen.dart';
import 'package:vie_app/services/app_preferences.dart';
import 'package:vie_app/services/library_store.dart';

void main() {
  testWidgets('English dark navigation and Reader stay usable at large text', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 640);
    tester.view.devicePixelRatio = 1;
    tester.platformDispatcher.textScaleFactorTestValue = 1.6;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    final directory = Directory.systemTemp.createTempSync('vtts-ui-matrix');
    addTearDown(() => directory.deleteSync(recursive: true));
    final preferencesFile = File('${directory.path}/preferences.json')
      ..writeAsStringSync('{"language":"en","theme":"dark"}');
    final preferences = await tester.runAsync(
      () => AppPreferences.load(preferencesFile),
    );
    final store = LibraryStore(null);
    addTearDown(store.dispose);
    await store.add(
      LibraryBook(
        id: 'example',
        title: 'Dockside notes',
        author: '',
        format: 'txt',
        sourcePath: '',
        text: 'A short document.',
        category: 'Example',
        addedAt: DateTime(2026),
      ),
    );

    await tester.pumpWidget(App(libraryStore: store, preferences: preferences));
    await tester.pumpAndSettle();
    for (final label in [
      'Read',
      'On Device',
      if (AppShell.onlineTabEnabled) 'Community',
      'Settings',
    ]) {
      final tab = find.byKey(ValueKey(label));
      expect(tester.getSize(tab).height, greaterThanOrEqualTo(48));
      expect(Theme.of(tester.element(tab)).brightness, Brightness.dark);
    }
    await tester.tap(find.byKey(const ValueKey('On Device')));
    await tester.pumpAndSettle();
    expect(find.bySemanticsLabel(RegExp('Search documents')), findsWidgets);
    expect(tester.takeException(), isNull);

    await tester.tap(find.byKey(const ValueKey('On Device')));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const Key('library-search-field')),
      'Dockside',
    );
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Dockside notes'));
    await tester.pumpAndSettle();
    expect(find.byType(ReaderScreen), findsOneWidget);
    for (final key in ['reader-copy', 'reader-edit', 'play-toggle']) {
      expect(
        tester.getSize(find.byKey(Key(key))).height,
        greaterThanOrEqualTo(48),
      );
    }
    await tester.tap(find.byKey(const Key('reader-edit')));
    await tester.pumpAndSettle();
    expect(find.bySemanticsLabel(RegExp('Document title')), findsWidgets);
    expect(find.bySemanticsLabel(RegExp('Document text')), findsWidgets);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'Favorites empty state can clear filters and Search shows recents before a query',
    (tester) async {
      final store = LibraryStore(null);
      addTearDown(store.dispose);
      await store.add(
        LibraryBook(
          id: 'note',
          title: 'Dockside notes',
          author: '',
          format: 'txt',
          sourcePath: '',
          text: 'A short document.',
          addedAt: DateTime(2026),
        ),
      );
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: LibraryScreen(locale: const Locale('en'), store: store),
          ),
        ),
      );
      await tester.tap(find.byKey(const Key('library-favorites-filter')));
      await tester.pumpAndSettle();
      expect(find.text('No favorites yet'), findsOneWidget);
      await tester.tap(find.byKey(const Key('library-clear-filters')));
      await tester.pumpAndSettle();
      expect(find.text('Dockside notes'), findsOneWidget);

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: LibraryScreen(
              key: const Key('search-page'),
              locale: const Locale('en'),
              store: store,
              onOpenHistory: () {},
            ),
          ),
        ),
      );
      expect(find.text('Dockside notes'), findsOneWidget);
      expect(find.text('Recent Documents'), findsOneWidget);
      expect(find.byKey(const Key('history-open')), findsOneWidget);
      await tester.enterText(
        find.byKey(const Key('library-search-field')),
        'short document',
      );
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.text('Dockside notes'), findsOneWidget);
      expect(find.text('Recent Documents'), findsNothing);
    },
  );
}
