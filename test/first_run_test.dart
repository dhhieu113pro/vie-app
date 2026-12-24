import 'dart:convert';
import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vie_app/app.dart';
import 'package:vie_app/data/library.dart';
import 'package:vie_app/data/reader_examples.dart';
import 'package:vie_app/screens/library_screen.dart';
import 'package:vie_app/screens/player_screen.dart';
import 'package:vie_app/screens/reader_screen.dart';
import 'package:vie_app/services/cit_playback.dart';
import 'package:vie_app/services/engine_packs.dart';
import 'package:vie_app/services/library_store.dart';
import 'package:vie_app/screens/welcome_screen.dart';
import 'package:vie_app/services/model_download.dart';
import 'package:vie_app/services/playback.dart';
import 'package:vie_app/services/setup_store.dart';

import 'support/fakes.dart';

class _FakeClient implements ModelDownloadClient {
  _FakeClient({this.ready = false});

  bool ready;
  int startCalls = 0;
  bool paused = false;

  @override
  Future<DownloadStatus> status() async => ready
      ? const DownloadStatus(
          state: 'ready',
          percent: 100,
          message: 'Đã tải xong',
        )
      : DownloadStatus(
          state: paused ? 'cancelled' : 'downloading',
          percent: 10,
        );

  @override
  Future<void> start() async {
    startCalls++;
    paused = false;
  }

  @override
  Future<void> cancel() async => paused = true;
}

class _FailingStore implements SetupStore {
  @override
  bool get isComplete => false;

  @override
  Future<void> setComplete() async => throw StateError('read-only app dir');
}

Future<void> _showLastSlide(WidgetTester tester) async {
  for (var step = 0; step < 3; step++) {
    await tester.tap(find.byKey(const Key('welcome-next')));
    await tester.pumpAndSettle();
  }
}

void main() {
  testWidgets('completion enters shell even when marker write fails', (
    tester,
  ) async {
    await tester.pumpWidget(
      App(
        setupStore: _FailingStore(),
        downloadClient: _FakeClient(ready: true),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('welcome-start')));
    await tester.pumpAndSettle();
    expect(find.byType(WelcomeScreen), findsOneWidget);
    await _showLastSlide(tester);
    await tester.tap(find.byKey(const Key('welcome-continue')));
    await tester.pumpAndSettle();
    expect(find.byType(WelcomeScreen), findsNothing);
    expect(find.byKey(const ValueKey('Kệ sách')), findsOneWidget);
  });

  testWidgets(
    'welcome tour advances during a download and finishes only when ready',
    (tester) async {
      final store = MemorySetupStore();
      final client = _FakeClient();
      await tester.pumpWidget(App(setupStore: store, downloadClient: client));
      await tester.pumpAndSettle();
      expect(find.byType(WelcomeScreen), findsOneWidget);

      await tester.tap(find.byKey(const Key('welcome-start')));
      await tester.pumpAndSettle();
      expect(find.byType(WelcomeScreen), findsOneWidget);
      expect(find.text('Đọc ngoại tuyến'), findsOneWidget);
      expect(find.textContaining('10%'), findsOneWidget);
      expect(
        find.image(const AssetImage('assets/onboarding/offline.webp')),
        findsOneWidget,
      );
      expect(
        tester
            .widget<LinearProgressIndicator>(
              find.byType(LinearProgressIndicator),
            )
            .value,
        0.1,
      );
      expect(client.startCalls, 1);
      expect(store.isComplete, isFalse);

      await tester.tap(find.byKey(const Key('welcome-pause-vieneu')));
      await tester.pumpAndSettle();
      expect(client.paused, isTrue);
      expect(find.textContaining('Đã tạm dừng'), findsOneWidget);

      await tester.tap(find.byKey(const Key('welcome-resume-vieneu')));
      await tester.pumpAndSettle();
      expect(client.startCalls, 2);
      expect(client.paused, isFalse);

      final next = find.byKey(const Key('welcome-next'));
      for (final (title, image) in [
        ('Chọn giọng đọc', 'voice'),
        ('Quản lý tài liệu', 'library'),
        ('Nghe theo cách của bạn', 'player'),
      ]) {
        await tester.tap(next);
        await tester.pumpAndSettle();
        expect(find.text(title), findsOneWidget);
        expect(
          find.image(AssetImage('assets/onboarding/$image.webp')),
          findsOneWidget,
        );
        expect(find.textContaining('10%'), findsOneWidget);
      }
      final finish = find.byKey(const Key('welcome-continue'));
      expect(tester.widget<FilledButton>(finish).onPressed, isNull);
      expect(client.startCalls, 2);
      await tester.tap(find.byKey(const Key('welcome-back')));
      await tester.pumpAndSettle();
      expect(find.text('Quản lý tài liệu'), findsOneWidget);
      await tester.tap(next);
      await tester.pumpAndSettle();
      client.ready = true;
      await tester.pump(const Duration(seconds: 1));
      await tester.pumpAndSettle();
      expect(tester.widget<FilledButton>(finish).onPressed, isNotNull);
      expect(store.isComplete, isFalse);
      await tester.tap(finish);
      await tester.pumpAndSettle();
      expect(store.isComplete, isTrue);
    },
  );

  for (final engine in EnginePack.downloadableEngines) {
    testWidgets('first setup starts the ${engine.label} example in Player', (
      tester,
    ) async {
      final store = MemorySetupStore();
      final client = _FakeClient(ready: true);
      final synthesis = FakeSynthesisClient();
      final audio = FakeAudioSink();
      final launch = DateTime(2026, 11, 26);
      final library = LibraryStore(null, exampleDate: launch);
      final playback = PlaybackController(
        synthesis: synthesis,
        audio: audio,
        history: FakeHistoryStore(),
        actions: FakeAudioActions(),
        loadReaderEngine: (_) async {},
      );
      ReaderEngine? requested;
      addTearDown(library.dispose);
      addTearDown(playback.dispose);
      await tester.pumpWidget(
        App(
          setupStore: store,
          playback: playback,
          libraryStore: library,
          createDownloadClient: (pack) {
            requested = pack.engine;
            return client;
          },
        ),
      );
      await tester.pumpAndSettle();
      expect(library.books, isEmpty);
      final engineOption = find.byKey(Key('welcome-engine-${engine.name}'));
      await tester.ensureVisible(engineOption);
      await tester.pump();
      await tester.tap(engineOption.hitTestable());
      await tester.pump();
      await tester.tap(find.byKey(const Key('welcome-start')));
      await tester.pumpAndSettle();
      expect(requested, engine);
      expect(playback.readerEngine, isNull);
      expect(store.isComplete, isFalse);
      expect(find.byType(WelcomeScreen), findsOneWidget);
      expect(find.byType(PlayerScreen), findsNothing);
      expect(library.books.map((book) => book.id), [welcomeExampleId(engine)]);

      await _showLastSlide(tester);
      await tester.tap(find.byKey(const Key('welcome-continue')));
      await tester.pumpAndSettle();
      final example = welcomeExampleDocument(engine, launch)!;
      expect(playback.readerEngine, engine);
      expect(playback.title, example.title);
      expect(playback.text, example.text);
      expect(playback.sections.map((section) => section.paragraph).toSet(), {
        1,
        2,
      });
      expect(synthesis.calls, playback.sections.map((section) => section.text));
      expect(audio.played, isNotEmpty);
      expect(store.isComplete, isTrue);
      expect(library.recent, isEmpty);
      expect(find.byType(WelcomeScreen), findsNothing);
      expect(find.byType(PlayerScreen), findsOneWidget);
      expect(find.text(example.title), findsOneWidget);
    });
  }

  testWidgets('first screen is Welcome when the active engine is missing', (
    tester,
  ) async {
    final client = _FakeClient(ready: true);
    final library = LibraryStore(
      null,
      initialDocuments: () async => [_example(DateTime(2026, 11, 26))],
    );
    addTearDown(library.dispose);
    await tester.pumpWidget(
      App(
        setupStore: MemorySetupStore(isComplete: true),
        initialSetupRequired: true,
        libraryStore: library,
        downloadClient: client,
      ),
    );
    expect(find.byType(WelcomeScreen), findsOneWidget);
    expect(find.byType(LibraryScreen), findsNothing);
    await tester.tap(find.byKey(const Key('welcome-start')));
    await tester.pumpAndSettle();
    expect(find.byType(LibraryScreen), findsNothing);
    await _showLastSlide(tester);
    await tester.tap(find.byKey(const Key('welcome-continue')));
    await tester.pumpAndSettle();
    expect(find.byType(LibraryScreen), findsOneWidget);
    expect(find.byType(WelcomeScreen), findsNothing);
    await tester.tap(find.byKey(const ValueKey('Kệ sách')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('library-card-example-0')), findsOneWidget);
    expect(library.books.single.id, 'example-0');
  });

  testWidgets(
    'an installed unconfirmed engine can proceed without downloading',
    (tester) async {
      final client = _FakeClient();
      final store = MemorySetupStore();
      await tester.pumpWidget(
        App(
          setupStore: store,
          downloadClient: client,
          loadEngines: () async => const EngineCatalog(null, [
            EngineOption(ReaderEngine.kokoro, installed: true),
          ]),
        ),
      );
      await tester.pumpAndSettle();
      expect(store.isComplete, isFalse);
      await tester.tap(find.byKey(const Key('welcome-start')));
      await tester.pumpAndSettle();
      expect(find.text('Đọc ngoại tuyến'), findsOneWidget);
      await _showLastSlide(tester);
      await tester.tap(find.byKey(const Key('welcome-continue')));
      await tester.pumpAndSettle();
      expect(client.startCalls, 0);
      expect(store.isComplete, isTrue);
      expect(find.byType(LibraryScreen), findsOneWidget);
    },
  );

  testWidgets('an available engine bypasses Welcome without a marker', (
    tester,
  ) async {
    await tester.pumpWidget(
      App(setupStore: MemorySetupStore(), initialSetupRequired: false),
    );
    expect(find.byType(WelcomeScreen), findsNothing);
    expect(find.byType(LibraryScreen), findsOneWidget);
  });

  test('upgrade reconciles examples and tracks later installs', () async {
    final root = await Directory.systemTemp.createTemp('vtts-first-launch');
    addTearDown(() => root.delete(recursive: true));
    final launch = DateTime(2026, 11, 26, 9);
    final later = launch.add(const Duration(days: 1));
    expect(await FileSetupStore(root).firstLaunchDate(launch), launch);
    expect(await FileSetupStore(root).firstLaunchDate(later), launch);

    final kokoro = welcomeExampleDocument(ReaderEngine.kokoro, launch)!;
    final vieneu = welcomeExampleDocument(ReaderEngine.vieneu, launch)!;
    final supertonic = welcomeExampleDocument(ReaderEngine.supertonic, launch)!;
    final storage = FakeLibraryStorage()
      ..value = jsonEncode({
        'welcomeExamplesAdded': true,
        'documents': [
          for (var i = 0; i < 3; i++)
            _example(DateTime.fromMillisecondsSinceEpoch(0))
                .copyWith(id: 'example-$i')
                .toJson(),
          _example(launch).copyWith(id: 'user-document').toJson(),
          kokoro.toJson(),
          vieneu.toJson(),
          supertonic.copyWith(favorite: true).toJson(),
        ],
      });
    final store = LibraryStore(
      storage,
      exampleDate: launch,
      initialExampleEngines: [ReaderEngine.vieneu],
    );
    addTearDown(store.dispose);
    await store.load();
    expect(store.books.map((book) => book.id), [
      'user-document',
      vieneu.id,
      supertonic.id,
    ]);
    expect(store.recent.map((book) => book.id), ['user-document']);

    await Future.wait([
      store.addInstalledExample(ReaderEngine.kokoro),
      store.addInstalledExample(ReaderEngine.kokoro),
    ]);
    expect(store.books.where((book) => book.id == kokoro.id), hasLength(1));
    await store.remove(kokoro.id);

    final reopened = LibraryStore(
      storage,
      exampleDate: launch,
      initialExampleEngines: [ReaderEngine.vieneu, ReaderEngine.kokoro],
    );
    addTearDown(reopened.dispose);
    await reopened.load();
    expect(reopened.books.map((book) => book.id), [
      'user-document',
      vieneu.id,
      supertonic.id,
    ]);
    expect(reopened.books.last.favorite, isTrue);
  });

  testWidgets('Reader and Library Play select the example engine and voice', (
    tester,
  ) async {
    final library = LibraryStore(
      null,
      exampleDate: DateTime(2026),
      initialExampleEngines: [ReaderEngine.kokoro],
    );
    final requested = <ReaderEngine>[];
    final synthesis = _VoiceRecordingSynthesis();
    final playback = PlaybackController(
      synthesis: synthesis,
      audio: FakeAudioSink(),
      history: FakeHistoryStore(),
      actions: FakeAudioActions(),
      readerEngine: ReaderEngine.vieneu,
      loadReaderEngine: (engine) async => requested.add(engine),
    );
    addTearDown(library.dispose);
    addTearDown(playback.dispose);
    await tester.pumpWidget(App(libraryStore: library, playback: playback));
    await tester.pumpAndSettle();
    await tester.tap(find.byIcon(Icons.local_library).first);
    await tester.pumpAndSettle();

    final id = welcomeExampleId(ReaderEngine.kokoro);
    await tester.tap(find.byKey(Key('library-card-$id')));
    await tester.pumpAndSettle();
    expect(requested, [ReaderEngine.kokoro]);
    expect(playback.selectedVoiceId, 'af_heart');
    final openedPlayer = find.byType(PlayerScreen).evaluate().isNotEmpty;
    if (openedPlayer) {
      await tester.tap(find.byKey(const Key('player-toggle')));
    } else {
      await tester.tap(find.byKey(const Key('play-toggle')));
    }
    await tester.pumpAndSettle();
    expect(synthesis.voices, isNotEmpty);
    expect(synthesis.voices.toSet(), {'af_heart'});

    if (openedPlayer) {
      await tester.tap(find.byKey(const Key('player-minimize')));
      await tester.pumpAndSettle();
    } else {
      tester.state<NavigatorState>(find.byType(Navigator)).pop();
      await tester.pumpAndSettle();
      expect(find.byType(ReaderScreen), findsOneWidget);
      tester.state<NavigatorState>(find.byType(Navigator)).pop();
      await tester.pumpAndSettle();
    }
    playback.setVoice(id: 'af_bella', name: 'Bella');
    final previousCalls = synthesis.voices.length;
    await tester.tap(find.byKey(Key('library-play-$id')));
    await tester.pumpAndSettle();
    expect(playback.selectedVoiceId, 'af_heart');
    expect(synthesis.voices.length, greaterThan(previousCalls));
    expect(synthesis.voices.toSet(), {'af_heart'});
  });

  testWidgets('New document lists the current Example category', (
    tester,
  ) async {
    final library = LibraryStore(null);
    addTearDown(library.dispose);
    await library.add(
      _example(DateTime(2026)).copyWith(
        id: 'chosen',
        title: 'Saved example',
        category: readerExampleCategory,
      ),
    );
    await library.add(
      _example(
        DateTime(2026),
      ).copyWith(id: 'other', title: 'Personal document', category: 'Personal'),
    );
    await tester.pumpWidget(App(libraryStore: library));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('nav-add-document')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('add-new-document')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('reader-examples')));
    await tester.pumpAndSettle();

    final sheet = find.byType(BottomSheet);
    expect(
      find.descendant(of: sheet, matching: find.text('Saved example')),
      findsOneWidget,
    );
    expect(
      find.descendant(of: sheet, matching: find.text('Personal document')),
      findsNothing,
    );
    expect(
      find.descendant(
        of: sheet,
        matching: find.text('A first listen with Kokoro'),
      ),
      findsNothing,
    );
  });

  testWidgets('completed setup skips welcome', (tester) async {
    await tester.pumpWidget(
      App(
        setupStore: MemorySetupStore(isComplete: true),
        downloadClient: _FakeClient(),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byType(WelcomeScreen), findsNothing);
    expect(find.byKey(const ValueKey('Kệ sách')), findsOneWidget);
  });
}

LibraryBook _example(DateTime addedAt) => LibraryBook(
  id: 'example-0',
  title: 'Example document',
  author: '',
  format: 'txt',
  sourcePath: '',
  text: 'Sample text.',
  addedAt: addedAt,
);

class _VoiceRecordingSynthesis extends FakeSynthesisClient {
  final voices = <String?>[];

  @override
  Future<AudioAsset> generate(
    String text, {
    double speed = 1.0,
    String? voiceId,
    String? voiceName,
    String? language,
  }) {
    voices.add(voiceId);
    return super.generate(text);
  }
}
