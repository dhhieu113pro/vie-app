import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart';
import 'package:http/testing.dart';
import 'package:vie_app/app.dart';
import 'package:vie_app/app_shell.dart';
import 'package:vie_app/screens/create_voice_screen.dart';
import 'package:vie_app/screens/home_scene.dart';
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
import 'package:vie_app/widgets/document_text_editor.dart';
import 'package:vie_app/services/playback.dart';
import 'package:vie_app/services/cit_playback.dart';
import 'package:vie_app/services/online_catalog.dart';

import 'support/fakes.dart';

const tabLabels = [
  'Đọc',
  'Trên thiết bị',
  if (AppShell.onlineTabEnabled) 'Cộng đồng',
  'Giọng đọc',
  'Cài đặt',
];

Finder shellStack() => find.byKey(const Key('app-destinations'));

void main() {
  testWidgets('shell respects the Community flag and keeps Add centered',
      (tester) async {
    await tester.pumpWidget(const App());
    final labels = <String>[];
    for (final t in tester.widgetList<Text>(find.byType(Text))) {
      final s = t.data ?? '';
      if (tabLabels.contains(s)) {
        labels.add(s);
      }
    }
    expect(labels, tabLabels);
    expect(
      find.byType(OnlineScreen, skipOffstage: false),
      AppShell.onlineTabEnabled ? findsOneWidget : findsNothing,
    );
    final plus = tester.getCenter(find.byKey(const Key('nav-add-document')));
    expect(plus.dx, tester.getSize(find.byType(Scaffold)).width / 2);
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

    expect(find.byType(MiniPlayer), findsNothing);
    await tester.tap(find.text('Trên thiết bị'));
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
    await tester.pumpWidget(App(playback: playback));

    final miniPlayer = find.byType(MiniPlayer);
    for (final tab in tabLabels) {
      await tester.tap(find.text(tab));
      await tester.pumpAndSettle();
      expect(miniPlayer, findsNothing);
    }

    await tester.tap(find.text('Đọc'));
    await tester.pumpAndSettle();
    playback.setDocument('Doc', 'Một đoạn.');
    await playback.playDocument();
    await tester.pumpAndSettle();
    expect(miniPlayer, findsNothing);
    await tester.tap(find.text('Cài đặt'));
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

    await tester.tap(find.byKey(const Key('player-edit')));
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
    await tester.tap(find.text('Trên thiết bị'));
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
    await tester.tap(find.text('Đọc'));
    await tester.pumpAndSettle();
    expectVoiceIn('reader-voice');

    await tester.tap(find.byKey(const Key('nav-add-document')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('add-new-document')));
    await tester.pumpAndSettle();
    expectVoiceIn('reader-edit-voice');
    await tester.pageBack();
    await tester.pumpAndSettle();

    await playback.playDocument();
    await tester.tap(find.text('Trên thiết bị'));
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

  testWidgets('Home plays text directly and saves it to Search recents',
      (tester) async {
    tester.view.physicalSize = const Size(320, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetViewInsets);
    final synthesis = FakeSynthesisClient();
    final playback = PlaybackController(
      synthesis: synthesis,
      audio: FakeAudioSink(),
      history: FakeHistoryStore(),
      actions: FakeAudioActions(),
    );
    addTearDown(playback.dispose);
    await tester.pumpWidget(App(playback: playback));
    await tester.pumpAndSettle();

    final input = find.byKey(const Key('home-text'));
    final play = find.byKey(const Key('home-play'));
    expect(find.text('Vie. Offline AI Voice'), findsOneWidget);
    expect(
      find.image(const AssetImage('assets/brand/vie-logo.png')),
      findsOneWidget,
    );
    expect(find.text('Tài liệu gần đây'), findsNothing);
    expect(find.byType(DocumentTextEditor), findsOneWidget);
    for (final action in ['copy', 'paste', 'clear']) {
      expect(find.byKey(Key('home-editor-$action')), findsOneWidget);
    }
    expect(playback.paragraphPauseSeconds, 1);
    expect(tester.widget<FilledButton>(play).onPressed, isNull);
    final homeSpeed = find.byKey(const Key('home-speed'));
    await tester.ensureVisible(homeSpeed);
    await tester.tap(homeSpeed);
    await tester.pumpAndSettle();
    await tester.tap(find.text('1.50x').last);
    await tester.pumpAndSettle();
    expect(playback.speed, 1.5);
    final homePause = find.byKey(const Key('home-paragraph-pause'));
    await tester.ensureVisible(homePause);
    await tester.tap(homePause);
    await tester.pumpAndSettle();
    await tester.tap(find.text('2 s').last);
    await tester.pumpAndSettle();
    expect(playback.paragraphPauseSeconds, 2);
    await tester.ensureVisible(input);
    expect(tester.getSize(input).height, greaterThan(100));
    await tester.enterText(input, 'Một đoạn. Hai đoạn.');
    tester.view.viewInsets = const FakeViewPadding(bottom: 280);
    await tester.pumpAndSettle();
    expect(play.hitTestable(), findsOneWidget);
    await tester.tap(play);
    tester.view.resetViewInsets();
    await tester.pumpAndSettle();

    expect(find.byType(PlayerScreen), findsOneWidget);
    expect(synthesis.calls, ['Một đoạn.', 'Hai đoạn.']);
    expect(playback.isPlaying, isTrue);
    await tester.tap(find.byKey(const Key('player-toggle')));
    await tester.pumpAndSettle();
    expect(playback.isPlaying, isFalse);
    await tester.tap(find.byKey(const Key('player-minimize')));
    await tester.pumpAndSettle();

    final continueListening = find.byKey(const Key('home-continue'));
    await tester.scrollUntilVisible(
      continueListening,
      -180,
      scrollable: find
          .descendant(
            of: find.byType(HomeScene),
            matching: find.byType(Scrollable),
          )
          .first,
    );
    await tester.pumpAndSettle();
    expect(continueListening.hitTestable(), findsOneWidget);
    await tester.tap(continueListening);
    await tester.pumpAndSettle();
    expect(playback.isPlaying, isTrue);
    await tester.tap(find.byKey(const Key('player-minimize')));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Trên thiết bị'));
    await tester.pumpAndSettle();
    expect(find.text('Thư viện tài liệu'), findsOneWidget);
    await tester.tap(find.text('Tài liệu 1').first);
    await tester.pumpAndSettle();
    expect(find.byType(PlayerScreen), findsOneWidget);
    expect(synthesis.calls, ['Một đoạn.', 'Hai đoạn.']);
    await tester.tap(find.byKey(const Key('player-minimize')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Đọc'));
    await tester.pumpAndSettle();
    expect(tester.widget<TextField>(input).controller!.text, 'Một đoạn. Hai đoạn.');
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
