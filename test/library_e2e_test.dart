import 'dart:async';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:vie_app/app_shell.dart';
import 'package:vie_app/data/library.dart';
import 'package:vie_app/l10n/locale_controller.dart';
import 'package:vie_app/screens/player_screen.dart';
import 'package:vie_app/services/library_store.dart';
import 'package:vie_app/services/playback.dart';
import 'package:vie_app/theme/app_theme.dart';
import 'package:vie_app/widgets/document_thumbnail.dart';

import 'support/fakes.dart';

void main() {
  testWidgets('imported document opens in the player and edits the original book', (
    tester,
  ) async {
    final store = LibraryStore(FakeLibraryStorage());
    await store.load();
    final book = await store.add(
      LibraryBook(
        id: 'b1',
        title: 'Sách nhập vào',
        author: '',
        format: 'epub',
        thumbnail: File('assets/brand/vie-logo.png').readAsBytesSync(),
        sourcePath: '/data/b1.txt',
        text: 'Nội dung của sách này.',
        addedAt: DateTime(2026),
        updatedAt: DateTime.now().subtract(const Duration(hours: 2, minutes: 30)),
      ),
    );
    final playback = PlaybackController(
      synthesis: FakeSynthesisClient(),
      audio: FakeAudioSink(),
      history: FakeHistoryStore(),
      actions: FakeAudioActions(),
    );

    await tester.pumpWidget(
      MaterialApp(
        home: AppShell(
          localeController: LocaleController(const Locale('vi')),
          themeModeController: ThemeModeController(ThemeMode.light),
          libraryStore: store,
          playback: playback,
        ),
      ),
    );
    await tester.tap(find.text('Trên thiết bị'));
    await tester.pumpAndSettle();
    final date = find.text('2 giờ trước');
    expect(date, findsOneWidget);
    final card = find.byKey(const Key('library-card-b1'));
    expect(find.descendant(of: card, matching: find.byType(DocumentThumbnail)), findsOneWidget);
    await tester.tap(find.byKey(const Key('library-heart-b1')));
    await tester.pumpAndSettle();
    expect(store.books.single.favorite, isTrue);
    await tester.tap(find.byKey(const Key('library-favorites-filter')));
    await tester.pumpAndSettle();
    expect(card, findsOneWidget);
    await tester.tap(card);
    await tester.pumpAndSettle();

    expect(date, findsOneWidget);
    final editor = find.byKey(const Key('reader-editor'));
    expect(editor, findsNothing);
    expect(find.byType(PlayerScreen), findsOneWidget);
    expect(find.byType(DocumentThumbnail), findsOneWidget);
    expect(find.byKey(const Key('document-thumbnail-placeholder')), findsNothing);
    final heart = find.byKey(const Key('player-heart'));
    expect(find.descendant(of: heart, matching: find.byIcon(Icons.favorite)), findsOneWidget);
    await tester.tap(heart);
    await tester.pumpAndSettle();
    expect(store.books.single.favorite, isFalse);
    expect(find.descendant(of: heart, matching: find.byIcon(Icons.favorite_border)), findsOneWidget);
    expect(playback.isPlaying, isFalse);
    expect(find.text(book.title), findsOneWidget);
    expect(find.text(book.text), findsOneWidget);
    expect(find.byKey(const Key('player-toggle')), findsOneWidget);

    await tester.tap(find.byKey(const Key('player-edit')));
    await tester.pumpAndSettle();
    expect(tester.widget<TextField>(editor).controller!.text, book.text);
    await tester.enterText(editor, 'Nội dung đã sửa.');
    await tester.pump();
    await tester.tap(find.byKey(const Key('reader-done')));
    await tester.pumpAndSettle();
    expect(find.byType(PlayerScreen), findsOneWidget);
    expect(playback.text, 'Nội dung đã sửa.');
    expect(store.books.single.id, book.id);
    expect(store.books.single.text, playback.text);
    expect(store.books.single.updatedAt.isAfter(book.updatedAt), isTrue);
    expect(date, findsNothing);
  });
  for (final format in ['pdf', 'epub']) {
    testWidgets(
      '$format advances through parts and keeps the full book editable',
      (tester) async {
        final isPdf = format == 'pdf';
        final part = isPdf ? 'Page' : 'Chapter';
        final lastNumber = isPdf ? 3 : 2;
        final store = LibraryStore(FakeLibraryStorage());
        const firstPage = 'The first page.';
        const secondPage = 'The second page.';
        final book = await store.add(
          LibraryBook(
            id: 'pages',
            title: 'An imported document',
            author: '',
            format: format,
            sourcePath: '',
            text: '$firstPage\n\n$secondPage',
            addedAt: DateTime(2026),
            parts: [
              (
                start: 0,
                end: firstPage.length,
                number: 1,
                title: isPdf ? '' : 'Chapter 1',
              ),
              (
                start: firstPage.length + 2,
                end: firstPage.length + 2 + secondPage.length,
                number: lastNumber,
                title: isPdf ? '' : 'Chapter 2',
              ),
            ],
          ),
        );
        final synthesis = FakeSynthesisClient();
        final audio = FakeAudioSink();
        final playback = PlaybackController(
          synthesis: synthesis,
          audio: audio,
          history: FakeHistoryStore(),
          actions: FakeAudioActions(),
        );
        addTearDown(playback.dispose);
        await tester.pumpWidget(
          MaterialApp(
            home: AppShell(
              localeController: LocaleController(const Locale('en')),
              themeModeController: ThemeModeController(ThemeMode.light),
              libraryStore: store,
              playback: playback,
            ),
          ),
        );

        await tester.tap(find.text('On Device'));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const Key('library-card-pages')));
        await tester.pumpAndSettle();
        expect(find.byKey(const Key('document-thumbnail-placeholder')), findsOneWidget);
        expect(find.text(firstPage), findsOneWidget);
        expect(find.text(secondPage), findsNothing);

        final previousPart = find.byKey(const Key('player-previous-part'));
        final nextPart = find.byKey(const Key('player-next-part'));
        final picker = find.byKey(const Key('player-document-parts'));
        for (final target in [previousPart, picker, nextPart]) {
          expect(tester.getSize(target).height, greaterThanOrEqualTo(48));
        }
        expect(tester.widget<IconButton>(previousPart).onPressed, isNull);
        await tester.tap(nextPart);
        await tester.pumpAndSettle();
        expect(find.text(secondPage), findsOneWidget);
        expect(synthesis.calls, isEmpty);

        await tester.tap(picker);
        await tester.pumpAndSettle();
        expect(find.byType(BottomSheet), findsOneWidget);
        final currentRow = find.widgetWithText(ListTile, '$part $lastNumber');
        expect(tester.widget<ListTile>(currentRow).selected, isTrue);
        await tester.tap(find.widgetWithText(ListTile, '$part 1'));
        await tester.pumpAndSettle();

        if (isPdf) {
          await tester.tap(picker);
          await tester.pumpAndSettle();
          final jump = find.byKey(const Key('jump-to-document-page'));
          final go = find.byTooltip('Go to page');
          await tester.enterText(jump, '2');
          await tester.tap(go);
          await tester.pumpAndSettle();
          expect(find.text('Enter a page with readable text.'), findsOneWidget);
          await tester.enterText(jump, '3');
          await tester.tap(go);
          await tester.pumpAndSettle();
          expect(find.byType(BottomSheet), findsNothing);
          expect(find.text(secondPage), findsOneWidget);
          await tester.tap(previousPart);
          await tester.pumpAndSettle();
          expect(find.text(firstPage), findsOneWidget);
          expect(synthesis.calls, isEmpty);
        }

        final toggle = find.byKey(const Key('player-toggle'));
        await tester.tap(toggle);
        await tester.pumpAndSettle();
        expect(synthesis.calls, [firstPage]);

        await tester.tap(toggle);
        await tester.pumpAndSettle();
        audio.emitCompleted();
        await tester.pumpAndSettle();
        expect(playback.documentPart?.number, 1);
        expect(synthesis.calls, [firstPage]);

        await tester.tap(toggle);
        await tester.pumpAndSettle();
        audio.emitCompleted();
        await tester.pumpAndSettle();
        expect(playback.isPlaying, isTrue);
        expect(find.text(secondPage), findsOneWidget);
        expect(find.text('$part $lastNumber'), findsOneWidget);
        expect(synthesis.calls, [firstPage, secondPage]);

        audio.emitCompleted();
        await tester.pumpAndSettle();
        expect(playback.isPlaying, isFalse);
        expect(playback.documentPart?.number, lastNumber);
        expect(tester.widget<IconButton>(nextPart).onPressed, isNull);
        expect(synthesis.calls, [firstPage, secondPage]);
        expect(playback.text, book.text);

        await tester.tap(find.byKey(const Key('player-edit')));
        await tester.pumpAndSettle();
        final editor = find.byKey(const Key('reader-editor'));
        expect(tester.widget<TextField>(editor).controller!.text, book.text);
      },
    );
  }

  testWidgets('player shows and exports cached audio without starting playback', (
    tester,
  ) async {
    final store = LibraryStore(FakeLibraryStorage());
    final synthesis = _PendingSynthesis()..release.complete();
    final actions = FakeAudioActions();
    final playback = PlaybackController(
      synthesis: synthesis,
      audio: FakeAudioSink(),
      history: FakeHistoryStore(),
      actions: actions,
    )..setDocument('Another document', 'Still playing.');
    addTearDown(playback.dispose);
    await playback.playDocument();
    await synthesis.generate('Cached sentence.');
    await store.add(LibraryBook(
      id: 'cached',
      title: 'Cached document',
      author: '',
      format: 'txt',
      sourcePath: '',
      text: 'Cached sentence. Another sentence.',
      addedAt: DateTime(2026),
    ));

    await tester.pumpWidget(
      MaterialApp(
        home: AppShell(
          localeController: LocaleController(const Locale('en')),
          themeModeController: ThemeModeController(ThemeMode.light),
          libraryStore: store,
          playback: playback,
        ),
      ),
    );
    await tester.tap(find.text('On Device'));
    await tester.pumpAndSettle();
    final document = find.byKey(const Key('library-card-cached'));
    final export = find.byKey(const Key('player-export'));
    Finder status(int index, String label) => find.descendant(
      of: find.byKey(Key('player-section-$index')),
      matching: find.byTooltip(label),
    );

    expect(find.text('1/2 finished'), findsOneWidget);
    expect(find.byTooltip('Partially generated'), findsOneWidget);
    await tester.tap(document);
    await tester.pumpAndSettle();
    expect(find.text('1/2 finished'), findsOneWidget);
    expect(status(0, 'Generated'), findsOneWidget);
    expect(status(1, 'Pending'), findsOneWidget);
    expect(tester.widget<IconButton>(export).onPressed, isNull);
    expect(playback.isPlaying, isFalse);
    expect(playback.title, 'Cached document');

    await tester.tap(find.byKey(const Key('player-minimize')));
    await tester.pumpAndSettle();
    await synthesis.generate('Another sentence.');
    playback.setDocument('Another document', 'Still playing.');
    await tester.tap(document);
    await tester.pumpAndSettle();
    expect(find.text('Fully generated'), findsOneWidget);
    expect(status(1, 'Generated'), findsOneWidget);
    expect(tester.widget<IconButton>(export).onPressed, isNotNull);

    await tester.tap(export);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('export-files')));
    await tester.pumpAndSettle();
    expect(actions.exports.single.title, 'Cached document');
    expect(actions.exports.single.paragraphs, [
      ['/tmp/a2.wav', '/tmp/a3.wav'],
    ]);
    expect(playback.isPlaying, isFalse);
    expect(playback.title, 'Cached document');
  });

  testWidgets(
    'Library creates categorized documents and shows real audio status',
    (tester) async {
      final library = LibraryStore(FakeLibraryStorage());
      final synthesis = _PendingSynthesis();
      final playback = PlaybackController(
        synthesis: synthesis,
        audio: FakeAudioSink(),
        history: FakeHistoryStore(),
        actions: FakeAudioActions(),
      );
      addTearDown(playback.dispose);
      await tester.pumpWidget(
        MaterialApp(
          home: AppShell(
            localeController: LocaleController(const Locale('en')),
            themeModeController: ThemeModeController(ThemeMode.light),
            libraryStore: library,
            playback: playback,
          ),
        ),
      );
      await tester.tap(find.text('On Device'));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('library-import')), findsNothing);
      expect(find.byKey(const Key('library-new-document')), findsNothing);
      await tester.tap(find.byKey(const Key('nav-add-document')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('add-new-document')));
      await tester.pumpAndSettle();

      final category = find.byKey(const Key('reader-category'));
      expect(
        find.descendant(of: category, matching: find.text('General')),
        findsOneWidget,
      );
      await tester.tap(category);
      await tester.pumpAndSettle();
      await tester.tap(find.text('New category'));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.descendant(
          of: find.byType(AlertDialog),
          matching: find.byType(TextField),
        ),
        'Notes',
      );
      await tester.tap(find.text('Done'));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const Key('reader-title-editor')),
        'A note',
      );
      await tester.enterText(
        find.byKey(const Key('reader-editor')),
        'Unique phrase.',
      );
      await tester.pump();
      await tester.tap(find.byKey(const Key('reader-done')));
      await tester.pumpAndSettle();
      await tester.pageBack();
      await tester.pumpAndSettle();

      final book = library.books.single;
      expect(book.category, 'Notes');
      expect(find.text('Notes'), findsOneWidget);
      expect(find.byTooltip('Audio not generated'), findsOneWidget);
      expect(find.byType(SliverGrid), findsOneWidget);
      expect(find.byTooltip('List view'), findsOneWidget);
      await tester.tap(find.byKey(const Key('library-layout')));
      await tester.pumpAndSettle();
      expect(find.byType(SliverGrid), findsNothing);
      await tester.tap(find.byKey(const Key('library-layout')));
      await tester.pumpAndSettle();
      expect(find.byType(SliverGrid), findsOneWidget);
      expect(find.text('Just now'), findsOneWidget);
      await tester.enterText(find.byType(TextField), 'unique phrase');
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.byKey(Key('library-card-${book.id}')), findsOneWidget);
      await tester.testTextInput.receiveAction(TextInputAction.search);
      await tester.pumpAndSettle();

      final card = find.byKey(Key('library-card-${book.id}'));
      final miniPlayer = find.byKey(const Key('mini-player-bar'));
      final player = find.byType(PlayerScreen);
      final export = find.byKey(const Key('player-export'));
      final generating = find.byTooltip('Generating audio…');
      final waiting = find.text('Waiting for audio… 0/1 sections ready');
      Finder within(Finder parent, Finder child) =>
          find.descendant(of: parent, matching: child);

      await tester.tap(find.byKey(Key('library-play-${book.id}')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 350));
      expect(within(player, waiting), findsOneWidget);
      await tester.tap(find.byKey(const Key('player-minimize')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 350));
      expect(within(card, generating), findsOneWidget);
      expect(within(card, find.byIcon(Icons.hourglass_top)), findsOneWidget);
      expect(
        within(miniPlayer, find.text('Waiting for audio… 0/1')),
        findsOneWidget,
      );
      expect(find.text('Generating audio…'), findsNothing);
      await tester.tap(card);
      await tester.pumpAndSettle();
      expect(within(player, waiting), findsOneWidget);
      expect(find.byTooltip('Generating'), findsOneWidget);
      expect(tester.widget<IconButton>(export).onPressed, isNull);

      synthesis.release.complete();
      await tester.pumpAndSettle();
      expect(find.byTooltip('Generated'), findsOneWidget);
      expect(within(export, find.byIcon(Icons.outbox_outlined)), findsOneWidget);
      expect(tester.widget<IconButton>(export).onPressed, isNotNull);
      await tester.tap(find.byKey(const Key('player-minimize')));
      await tester.pumpAndSettle();
      expect(find.byTooltip('Ready to play'), findsOneWidget);
      expect(library.books.single.updatedAt, book.updatedAt);
      await tester.tap(find.text('On Device'));
      await tester.pumpAndSettle();
      expect(find.byTooltip('Ready to play'), findsOneWidget);

      playback.setDocument('Other document', 'Another sentence.');
      await tester.pumpAndSettle();
      expect(find.byTooltip('Ready to play'), findsOneWidget);
      playback.setVoice(id: 'other', name: 'Other voice');
      await tester.pumpAndSettle();
      expect(find.byTooltip('Audio not generated'), findsOneWidget);
      expect(find.text('0/1 finished'), findsOneWidget);
    },
  );
}

class _PendingSynthesis extends FakeSynthesisClient
    implements CachedSynthesisClient {
  final release = Completer<void>();
  final _cache = <(String, String?), AudioAsset>{};

  @override
  Future<AudioAsset> generate(
    String text, {
    double speed = 1,
    String? voiceId,
    String? voiceName,
    String? language,
  }) async {
    await release.future;
    return _cache[(text, voiceId)] = await super.generate(text);
  }

  @override
  Future<AudioAsset?> lookupCached(
    String text, {
    required double speed,
    String? voiceId,
    String? voiceName,
    String? language,
  }) async => _cache[(text, voiceId)];
}
