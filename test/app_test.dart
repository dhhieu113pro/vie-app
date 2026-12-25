import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart';
import 'package:http/testing.dart';
import 'package:vie_app/app.dart';
import 'package:vie_app/app_shell.dart';
import 'package:vie_app/data/library.dart';
import 'package:vie_app/screens/create_voice_screen.dart';
import 'package:vie_app/screens/player_screen.dart';
import 'package:vie_app/screens/reader_screen.dart';
import 'package:vie_app/screens/online_screen.dart';
import 'package:vie_app/screens/record_voice_screen.dart';
import 'package:vie_app/screens/settings_screen.dart';
import 'package:vie_app/screens/voice_clone_screen.dart';
import 'package:vie_app/screens/voice_list_screen.dart';
import 'package:vie_app/screens/welcome_screen.dart';
import 'package:vie_app/widgets/mini_player.dart';
import 'package:vie_app/widgets/vie_logo.dart';
import 'package:vie_app/services/library_store.dart';
import 'package:vie_app/services/playback.dart';
import 'package:vie_app/services/cit_playback.dart';
import 'package:vie_app/services/comics.dart';
import 'package:vie_app/services/online_catalog.dart';

import 'support/fakes.dart';

const tabLabels = [
  'Kệ sách',
  'Truyện tranh',
  if (AppShell.onlineTabEnabled) 'Cộng đồng',
  'Giọng đọc',
  'Cài đặt',
];

Finder shellStack() => find.byKey(const Key('app-destinations'));

void main() {
  testWidgets('shell respects the Community flag and opens on the bookshelf',
      (tester) async {
    await tester.pumpWidget(const App());
    final labels = <String>[];
    for (final t in tester.widgetList<Text>(find.byType(Text))) {
      final s = t.data ?? '';
      if (tabLabels.contains(s) && !labels.contains(s)) labels.add(s);
    }
    expect(labels, tabLabels);
    expect(
      find.byType(OnlineScreen, skipOffstage: false),
      AppShell.onlineTabEnabled ? findsOneWidget : findsNothing,
    );
    expect(find.byKey(const Key('nav-add-document')), findsOneWidget);
    expect(find.byKey(const Key('library-search-field')), findsOneWidget);
    final app = tester.widget<MaterialApp>(find.byType(MaterialApp));
    expect(app.theme?.brightness, Brightness.light);
    expect(app.themeMode, ThemeMode.dark);
  });

  testWidgets('the Vie logo appears on each main tab', (tester) async {
    await tester.pumpWidget(const App());
    expect(find.byType(VieLogo).hitTestable(), findsOneWidget);
    for (final label in tabLabels.skip(1)) {
      await tester.tap(find.text(label).last);
      await tester.pumpAndSettle();
      expect(find.byType(VieLogo).hitTestable(), findsOneWidget, reason: label);
    }
  });

  testWidgets('mini-player pauses, resumes and closes active playback',
      (tester) async {
    final audio = FakeAudioSink();
    final playback = PlaybackController(
      synthesis: FakeSynthesisClient(),
      audio: audio,
      history: FakeHistoryStore(),
      actions: FakeAudioActions(),
    )..setDocument('Doc', 'Một đoạn.');
    addTearDown(playback.dispose);
    await playback.playDocument();
    await tester.pumpWidget(App(playback: playback));

    await tester.pumpAndSettle();
    expect(find.byType(MiniPlayer), findsOneWidget);
    await tester.tap(find.byKey(const Key('mini-play')));
    await tester.pumpAndSettle();
    expect(playback.isPlaying, isFalse);
    expect(audio.pauseCalls, 1);
    expect(
      find.descendant(of: find.byType(MiniPlayer), matching: find.byIcon(Icons.play_arrow)),
      findsOneWidget,
    );

    await tester.tap(find.byKey(const Key('mini-play')));
    await tester.pumpAndSettle();
    expect(playback.isPlaying, isTrue);
    expect(audio.resumeCalls, 1);

    await tester.tap(find.byKey(const Key('mini-close')));
    await tester.pumpAndSettle();
    expect(audio.stopCalls, 1);
    expect(find.byType(MiniPlayer), findsNothing);
  });

  testWidgets('mini-player is hidden on all tabs until playback starts',
      (tester) async {
    final playback = PlaybackController(
      synthesis: FakeSynthesisClient(),
      audio: FakeAudioSink(),
      history: FakeHistoryStore(),
      actions: FakeAudioActions(),
    );
    addTearDown(playback.dispose);
    final comics = ComicsClient(
      fetch: (_, {fresh = false}) => throw StateError('offline'),
    );
    await tester.pumpWidget(App(playback: playback, comicsClient: comics));

    final miniPlayer = find.byType(MiniPlayer);
    for (final tab in tabLabels) {
      await tester.tap(find.byKey(ValueKey(tab)));
      // Not pumpAndSettle: Comics shows a spinner while it loads its list.
      await tester.pump();
      expect(miniPlayer, findsNothing);
    }

    playback.setDocument('Doc', 'Một đoạn.');
    await playback.playDocument();
    await tester.pumpAndSettle();
    expect(miniPlayer, findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('Cài đặt')));
    await tester.pumpAndSettle();
    expect(miniPlayer, findsOneWidget);

    await playback.pause();
    await tester.pumpAndSettle();
    expect(miniPlayer, findsOneWidget);

    await playback.stop();
    await tester.pumpAndSettle();
    expect(miniPlayer, findsNothing);
  });

  testWidgets('tab switching keeps enabled screens mounted', (tester) async {
    await tester.pumpWidget(const App());
    final finder = shellStack();
    expect(finder, findsOneWidget);
    await tester.tap(find.text('Cài đặt'));
    await tester.pumpAndSettle();
    final stack = tester.widget<IndexedStack>(finder);
    expect(stack.children.length, tabLabels.length);
    expect(stack.index, tabLabels.length - 1);
    expect(find.byType(SettingsScreen), findsOneWidget);
  });

  testWidgets('player opened from Settings minimizes back to Settings',
      (tester) async {
    final playback = PlaybackController(
      synthesis: FakeSynthesisClient(),
      audio: FakeAudioSink(),
      history: FakeHistoryStore(),
      actions: FakeAudioActions(),
    )..setDocument('Doc', 'Một đoạn.');
    addTearDown(playback.dispose);
    await playback.playDocument();
    await tester.pumpWidget(App(playback: playback));
    await tester.tap(find.text('Cài đặt'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('mini-player-bar')));
    await tester.pumpAndSettle();
    expect(find.byType(PlayerScreen), findsOneWidget);
    await tester.tap(find.byKey(const Key('player-minimize')));
    await tester.pumpAndSettle();
    expect(find.byType(PlayerScreen), findsNothing);
    expect(find.byType(MiniPlayer), findsOneWidget);
    expect(tester.widget<IndexedStack>(shellStack()).index, tabLabels.length - 1);
  });

  testWidgets('player pencil edits directly and confirms discarding changes',
      (tester) async {
    final audio = FakeAudioSink();
    final playwright = PlaybackController(
      synthesis: FakeSynthesisClient(),
      audio: audio,
      history: FakeHistoryStore(),
      actions: FakeAudioActions(),
    )..setDocument('Bài đọc', 'Đoạn một. Đoạn hai.');
    addTearDown(playwright.dispose);
    await playwright.playDocument();
    await tester.pumpWidget(App(playback: playwright));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Cài đặt'));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('mini-player-bar')));
    await tester.pumpAndSettle();
    expect(find.byType(PlayerScreen), findsOneWidget);

    await tapPlayerMenu(tester, 'edit');
    await tester.pumpAndSettle();
    expect(find.byType(ReaderScreen), findsOneWidget);
    final editor = find.byKey(const Key('reader-editor'));
    expect(tester.widget<TextField>(editor).controller!.text, 'Đoạn một. Đoạn hai.');
    await tester.enterText(editor, 'Chưa lưu.');
    await tester.pump();
    await tester.pageBack();
    await tester.pumpAndSettle();
    await tester.tap(find.text('Tiếp tục sửa'));
    await tester.pumpAndSettle();
    expect(tester.widget<TextField>(editor).controller!.text, 'Chưa lưu.');
    await tester.tap(find.byKey(const Key('reader-cancel')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Tiếp tục sửa'));
    await tester.pumpAndSettle();
    expect(tester.widget<TextField>(editor).controller!.text, 'Chưa lưu.');
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    await tester.tap(find.text('Bỏ thay đổi'));
    await tester.pumpAndSettle();
    expect(find.byType(PlayerScreen), findsOneWidget);
    expect(playwright.text, 'Đoạn một. Đoạn hai.');
    expect(playwright.playbackTitle, isNotNull);
    expect(audio.stopCalls, 0);
  });

  testWidgets('documents and Settings fit a small screen without a History entry',
      (tester) async {
    tester.view.physicalSize = const Size(320, 640);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() => tester.view.resetPhysicalSize());
    final playback = PlaybackController(
      synthesis: FakeSynthesisClient(),
      audio: FakeAudioSink(),
      history: FakeHistoryStore(),
      actions: FakeAudioActions(),
    );
    addTearDown(playback.dispose);
    await tester.pumpWidget(App(playback: playback));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('Kệ sách')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('library-search-field')), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.tap(find.text('Cài đặt'));
    await tester.pumpAndSettle();
    expect(find.byType(SettingsScreen), findsOneWidget);
    expect(find.byKey(const Key('settings-history')), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('settings -> voice clone -> create voice -> record voice',
      (tester) async {
    await tester.pumpWidget(App(voiceClones: FakeVoiceClones()));
    await tester.tap(find.text('Cài đặt'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('settings-voice-clone')));
    await tester.pumpAndSettle();
    expect(find.byType(VoiceCloneScreen), findsOneWidget);
    await tester.tap(find.text('Tạo giọng mới').first);
    await tester.pumpAndSettle();
    expect(find.byType(CreateVoiceScreen), findsOneWidget);
    await tester.enterText(find.byType(TextField), 'Giọng thử');
    await tester.tap(find.byKey(const Key('voice-create-consent')));
    await tester.pump();
    await tester.tap(find.byKey(const Key('voice-create-record')));
    await tester.pumpAndSettle();
    expect(find.byType(RecordVoiceScreen), findsOneWidget);
    await tester.tap(find.byKey(const Key('record-close')));
    await tester.pumpAndSettle();
    expect(find.byType(CreateVoiceScreen), findsOneWidget);
  });

  testWidgets('Voices selection supplies the portrait and name across the reader',
      (tester) async {
    const portrait = 'assets/voices/vieneu/manh_dung.webp';
    final playback = PlaybackController(
      synthesis: FakeSynthesisClient(),
      audio: FakeAudioSink(),
      history: FakeHistoryStore(),
      actions: FakeAudioActions(),
    )..setDocument('Doc', 'Một đoạn.');
    addTearDown(playback.dispose);
    await tester.pumpWidget(App(
      playback: playback,
      loadVoices: () async => const [
        VoiceOption(id: 'M1', name: 'Mạnh Dũng', avatarAsset: portrait),
      ],
    ));
    await tester.tap(find.byKey(const ValueKey('Giọng đọc')));
    await tester.pumpAndSettle();
    expect(find.byType(VoiceListScreen), findsOneWidget);
    await tester.tap(find.byKey(const Key('voice-row-M1')));
    await tester.pumpAndSettle();
    expect(playback.voiceId, 'M1');
    expect(find.byType(VoiceListScreen), findsOneWidget);

    void expectVoiceIn(String key) {
      final control = find.byKey(Key(key));
      expect(find.descendant(of: control, matching: find.text('Mạnh Dũng')),
          findsOneWidget);
      final image = find.descendant(of: control, matching: find.byType(Image));
      expect(tester.widget<Image>(image).image, const AssetImage(portrait));
    }

    await tester.tap(find.text('Cài đặt'));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('settings-voices')), findsNothing);
    await tester.tap(find.byKey(const ValueKey('Kệ sách')));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('nav-add-document')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('add-new-document')));
    await tester.pumpAndSettle();
    expectVoiceIn('reader-edit-voice');
    await tester.pageBack();
    await tester.pumpAndSettle();

    await playback.playDocument();
    await tester.tap(find.byKey(const ValueKey('Kệ sách')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('mini-player-bar')));
    await tester.pumpAndSettle();
    expectVoiceIn('player-voice');
  });

  testWidgets('settings opens Welcome without leaving the app', (tester) async {
    await tester.pumpWidget(const App());
    await tester.tap(find.text('Cài đặt'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('settings-welcome')));
    await tester.pumpAndSettle();
    expect(find.byType(WelcomeScreen), findsOneWidget);
    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(find.byType(SettingsScreen), findsOneWidget);
  });

  testWidgets('voice clone tips sheet stays in the route', (tester) async {
    await tester.pumpWidget(App(voiceClones: FakeVoiceClones()));
    await tester.tap(find.text('Cài đặt'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('settings-voice-clone')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('voice-clone-tips')));
    await tester.pumpAndSettle();
    expect(find.text('Mẹo thu âm chuẩn'), findsOneWidget);
    await tester.tap(find.byKey(const Key('voice-clone-tips-done')));
    await tester.pumpAndSettle();
    expect(find.byType(VoiceCloneScreen), findsOneWidget);
    expect(find.text('Mẹo thu âm chuẩn'), findsNothing);
  });

  testWidgets('the main add menu presents all actions and pastes a new draft', (tester) async {
    final messenger = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
      if (call.method == 'Clipboard.getData') return {'text': 'A pasted document.'};
      return null;
    });
    addTearDown(() => messenger.setMockMethodCallHandler(SystemChannels.platform, null));

    await tester.pumpWidget(const App());
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('home-import-file')), findsNothing);
    expect(find.byKey(const Key('home-paste-text')), findsNothing);
    expect(find.byKey(const Key('home-new-document')), findsNothing);
    await tester.tap(find.byKey(const Key('nav-add-document')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('add-import-file')), findsOneWidget);
    expect(find.byKey(const Key('add-new-document')), findsOneWidget);
    await tester.tap(find.byKey(const Key('add-paste-text')));
    await tester.pumpAndSettle();

    final editor = find.byKey(const Key('reader-editor'));
    expect(tester.widget<TextField>(editor).controller!.text, 'A pasted document.');
  });

  testWidgets('paste explains itself when nothing was copied', (tester) async {
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(SystemChannels.platform, (_) async => null);
    addTearDown(
      () => messenger.setMockMethodCallHandler(SystemChannels.platform, null),
    );
    await tester.pumpWidget(const App());
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('nav-add-document')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('add-paste-text')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('reader-editor')), findsNothing);
    expect(
      find.text('Hãy sao chép văn bản trước rồi dán vào đây'),
      findsOneWidget,
    );
  });

  testWidgets('the voice panel keeps reading from the same sentence', (
    tester,
  ) async {
    final synthesis = FakeSynthesisClient();
    final playback = PlaybackController(
      synthesis: synthesis,
      audio: FakeAudioSink(),
      history: FakeHistoryStore(),
      actions: FakeAudioActions(),
      voiceId: 'F1',
    )..setDocument('Doc', 'Một. Hai. Ba.');
    addTearDown(playback.dispose);
    await playback.playDocument(startAt: 1);
    await tester.pumpWidget(
      App(playback: playback, loadVoices: fakeVoiceCatalog),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('mini-player-bar')));
    await tester.pumpAndSettle();

    // A small phone with very large text.
    tester.view.physicalSize = const Size(320, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('player-voice')));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    tester.platformDispatcher.clearTextScaleFactorTestValue();
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey(1.5)));
    await tester.pumpAndSettle();
    expect(playback.speed, 1.5);
    expect(tester.takeException(), isNull);
    synthesis.calls.clear();
    final row = find.byKey(const Key('voice-row-M1'));
    await tester.ensureVisible(row);
    await tester.tap(row);
    await tester.pumpAndSettle();
    expect(row, findsNothing);
    expect(playback.voiceName, 'Mạnh Dũng');
    expect((playback.activeIndex, playback.isPlaying), (1, true));
    expect(synthesis.calls.first, 'Hai.');

    // The paused reader stays paused, and the full list is one tap further.
    await playback.pause();
    await tester.tap(find.byKey(const Key('player-speed')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('voice-panel-more')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('voice-search-tab')), findsOneWidget);
    await tester.tap(find.byKey(const Key('voice-list-back')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('player-toggle')), findsOneWidget);
    expect(playback.isPlaying, isFalse);
  });

  testWidgets('the voice panel respects a sleep timer that ran out', (
    tester,
  ) async {
    final playback = PlaybackController(
      synthesis: FakeSynthesisClient(),
      audio: FakeAudioSink(),
      history: FakeHistoryStore(),
      actions: FakeAudioActions(),
      voiceId: 'F1',
    )..setDocument('Doc', 'Một. Hai. Ba.');
    addTearDown(playback.dispose);
    await playback.playDocument();
    await tester.pumpWidget(
      App(playback: playback, loadVoices: fakeVoiceCatalog),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('mini-player-bar')));
    await tester.pumpAndSettle();
    playback.setSleepTimer(minutes: 1);
    await tester.tap(find.byKey(const Key('player-voice')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey(1.5)));
    await tester.pump(const Duration(minutes: 1));
    await tester.tapAt(const Offset(10, 10));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('voice-panel-more')), findsNothing);
    expect(playback.sleepMinutes, isNull);
    expect(playback.isPlaying, isFalse);
  });

  testWidgets('deleting the open book asks first, then closes it', (
    tester,
  ) async {
    final playback = PlaybackController(
      synthesis: FakeSynthesisClient(),
      audio: FakeAudioSink(),
      history: FakeHistoryStore(),
      actions: FakeAudioActions(),
    );
    addTearDown(playback.dispose);
    final store = LibraryStore(FakeLibraryStorage());
    await store.add(
      LibraryBook(
        id: 'book',
        title: 'Truyện',
        author: '',
        format: 'txt',
        sourcePath: '',
        text: 'Câu một.',
        addedAt: DateTime(2026),
      ),
    );
    await tester.pumpWidget(App(playback: playback, libraryStore: store));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('library-play-book')));
    await tester.pumpAndSettle();
    await tapPlayerMenu(tester, 'delete');
    await tester.pumpAndSettle();
    expect(find.text('Xóa “Truyện”?'), findsOneWidget);
    await tester.tap(find.text('Hủy'));
    await tester.pumpAndSettle();
    expect(store.books, hasLength(1));
    expect(find.byType(PlayerScreen), findsOneWidget);

    await tapPlayerMenu(tester, 'delete');
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('player-delete-confirm')));
    await tester.pumpAndSettle();
    expect(store.books, isEmpty);
    expect(find.byType(PlayerScreen), findsNothing);
    expect(playback.isPlaying, isFalse);
    expect(find.byKey(const Key('mini-player-bar')), findsNothing);
  });

  testWidgets('a closed book continues from the bookshelf where it stopped', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final audio = FakeAudioSink();
    final playback = PlaybackController(
      synthesis: FakeCachedSynthesisClient(),
      audio: audio,
      history: FakeHistoryStore(),
      actions: FakeAudioActions(),
    );
    addTearDown(playback.dispose);
    final store = LibraryStore(FakeLibraryStorage());
    await store.add(
      LibraryBook(
        id: 'book',
        title: 'Truyện dài',
        author: '',
        format: 'txt',
        sourcePath: '',
        text: 'Câu một. Câu hai. Câu ba.',
        addedAt: DateTime(2026),
      ),
    );
    await tester.pumpWidget(App(playback: playback, libraryStore: store));
    await tester.pumpAndSettle();
    final resume = find.byKey(const Key('library-continue'));
    expect(resume, findsNothing);

    await tester.tap(find.byKey(const Key('library-play-book')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('player-minimize')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('mini-next')));
    await tester.pumpAndSettle();
    expect(playback.activeIndex, 1);
    expect(store.books.single.progress, closeTo(0.32, 0.05));
    expect(resume, findsNothing);
    await tester.tap(find.byKey(const Key('mini-close')));
    await tester.pumpAndSettle();
    expect(playback.activeIndex, 0);

    expect(resume.hitTestable(), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.tap(resume);
    await tester.pumpAndSettle();
    expect(find.byType(PlayerScreen), findsOneWidget);
    expect(playback.activeIndex, 1);
    expect(playback.isPlaying, isTrue);
  });

  testWidgets('Community fetches the shared catalog only when enabled', (
    tester,
  ) async {
    var requests = 0;
    final client = OnlineCatalogClient(
      client: MockClient((request) async {
        requests++;
        return Response(
          '{"version":1,"documents":[{"id":"shared","title":"Truyện chia sẻ","sections":[]}]}',
          200,
          headers: const {'content-type': 'application/json; charset=utf-8'},
        );
      }),
    );
    await tester.pumpWidget(App(onlineCatalogClient: client));
    await tester.pumpAndSettle();
    expect(requests, AppShell.onlineTabEnabled ? 1 : 0);
    if (AppShell.onlineTabEnabled) {
      await tester.tap(find.text('Cộng đồng'));
      await tester.pumpAndSettle();
      expect(find.byType(OnlineScreen), findsOneWidget);
      expect(find.byKey(const Key('online-card-shared')), findsOneWidget);
      expect(find.byIcon(Icons.history), findsNothing);
    }
  });
}
