import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vie_app/l10n/strings.dart';
import 'package:vie_app/screens/player_screen.dart';
import 'package:vie_app/theme/app_theme.dart';
import 'package:vie_app/theme/design_tokens.dart';
import 'package:vie_app/services/playback.dart';

import 'support/fakes.dart';

Widget _wrap(
  Widget child, {
  ThemeData? theme,
  Locale locale = const Locale('vi'),
}) => MaterialApp(
  theme: theme,
  locale: locale,
  home: Scaffold(body: child),
);

class _PendingTurboAudio extends FakeSynthesisClient
    implements TurboStreamingSynthesisClient {
  final pending = Completer<AudioAsset>();

  @override
  TurboAudioStream streamTurboSection(
    String text, {
    String? voiceId,
    String? voiceName,
  }) => (
    live: const Stream.empty(),
    audio: pending.future,
    cancel: () {},
  );
}

void main() {
  testWidgets('empty player has no example content or timeline', (tester) async {
    await tester.pumpWidget(_wrap(const PlayerScreen(locale: Locale('vi'))));
    for (final label in <String>[
      'Vie',
      'Đã tạm dừng',
      'Giọng đọc AI',
      '1.00x',
      'Chưa có âm thanh',
    ]) {
      expect(find.text(label), findsOneWidget, reason: 'missing "$label"');
    }
    expect(find.text('00:00'), findsNWidgets(2));
    expect(tester.widget<Slider>(find.byType(Slider)).onChanged, isNull);
    expect(find.byKey(const Key('reader-examples')), findsNothing);
    expect(find.byIcon(Icons.outbox_outlined), findsOneWidget);
    expect(find.byIcon(Icons.copy), findsNothing);
    expect(find.byIcon(Icons.add), findsNothing);
    expect(find.byIcon(Icons.delete), findsNothing);
    final minimize = find.byKey(const Key('player-minimize'));
    final export = find.byTooltip('Xuất âm thanh');
    expect(minimize, findsOneWidget);
    expect(export, findsOneWidget);
    expect(tester.getCenter(export).dy, tester.getCenter(minimize).dy);
    expect(
      tester.getCenter(export).dx,
      greaterThan(tester.getCenter(minimize).dx),
    );
  });

  testWidgets('unfinished sections are muted until audio is ready', (
    tester,
  ) async {
    final playback = PlaybackController(
      synthesis: FakeSynthesisClient(),
      audio: FakeAudioSink(),
      history: FakeHistoryStore(),
      actions: FakeAudioActions(),
    )..setDocument('Doc', 'Một câu. Hai câu.');
    addTearDown(playback.dispose);

    await tester.pumpWidget(
      _wrap(PlayerScreen(locale: const Locale('vi'), playback: playback)),
    );
    final ready = find.text('Một câu.');
    final pending = find.text('Hai câu.');
    final muted = Theme.of(tester.element(pending)).colorScheme.outline;
    expect(tester.widget<Text>(ready).style!.color, muted);
    expect(tester.widget<Text>(pending).style!.color, muted);

    await playback.generateSection(0);
    await tester.pump();
    expect(tester.widget<Text>(ready).style!.color, isNot(muted));
    expect(tester.widget<Text>(pending).style!.color, muted);
  });

  testWidgets('player explains how many sections are ready while waiting', (
    tester,
  ) async {
    final client = _PendingTurboAudio();
    final playback = PlaybackController(
      synthesis: client,
      audio: FakeAudioSink(),
      history: FakeHistoryStore(),
      actions: FakeAudioActions(),
      readerEngine: ReaderEngine.vieneu,
    )..setDocument('Doc', 'Một câu.');
    addTearDown(playback.dispose);
    await tester.pumpWidget(
      _wrap(PlayerScreen(locale: const Locale('en'), playback: playback)),
    );
    final playing = playback.playDocument();
    await tester.pump();
    final status = find.text('Waiting for audio… 0/1 sections ready');
    expect(status, findsOneWidget);
    client.pending.complete(
      const AudioAsset(
        id: '',
        audioUrl: '',
        localPath: '/ready.wav',
        duration: 1,
      ),
    );
    await playing;
    await tester.pump();
    expect(status, findsNothing);
  });

  testWidgets('pencil opens the document view when a document is playing',
      (tester) async {
    var edits = 0;
    final playback = PlaybackController(
      synthesis: FakeSynthesisClient(),
      audio: FakeAudioSink(),
      history: FakeHistoryStore(),
      actions: FakeAudioActions(),
    )..setDocument('Doc', 'Một đoạn.');
    addTearDown(playback.dispose);
    await tester.pumpWidget(_wrap(PlayerScreen(
      locale: const Locale('vi'),
      playback: playback,
      onEdit: () => edits++,
    )));
    expect(find.byKey(const Key('player-edit')), findsOneWidget);
    await tester.tap(find.byKey(const Key('player-edit')));
    await tester.pump();
    expect(edits, 1);
  });

  testWidgets('empty player has no edit action', (tester) async {
    await tester.pumpWidget(_wrap(PlayerScreen(
      locale: const Locale('vi'),
      onEdit: () {},
    )));
    expect(find.byKey(const Key('player-edit')), findsNothing);
  });

  testWidgets('minimize chevron invokes callback', (tester) async {
    var minimized = false;
    await tester.pumpWidget(_wrap(PlayerScreen(
      locale: const Locale('vi'),
      onMinimize: () => minimized = true,
    )));
    await tester.tap(find.byKey(const Key('player-minimize')));
    await tester.pump();
    expect(minimized, isTrue);
  });

  testWidgets('player fits a 320px screen', (tester) async {
    tester.view.physicalSize = const Size(320, 640);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() => tester.view.resetPhysicalSize());
    await tester.pumpWidget(_wrap(const PlayerScreen(locale: Locale('vi'))));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });

  testWidgets('player follows the ambient theme and locale', (tester) async {
    await tester.pumpWidget(_wrap(
      const PlayerScreen(locale: Locale('en')),
      theme: AppTheme.dark(),
    ));
    final context = tester.element(find.byType(PlayerScreen));
    expect(Theme.of(context).brightness, Brightness.dark);
    expect(
      find.text(AppStrings(const Locale('en')).playbackPaused),
      findsOneWidget,
    );
  });

  testWidgets('slider follows the loaded audio through its exact duration',
      (tester) async {
    final audio = _FractionalAudioSink();
    final playback = PlaybackController(
      synthesis: FakeSynthesisClient(),
      audio: audio,
      history: FakeHistoryStore(),
      actions: FakeAudioActions(),
    )..setDocument('Doc', 'Một câu.');
    addTearDown(playback.dispose);
    await playback.playSection(0);
    await tester.pumpWidget(_wrap(PlayerScreen(
      locale: const Locale('vi'),
      playback: playback,
    )));

    audio.emit(const Duration(milliseconds: 3250));
    await tester.pumpAndSettle();
    expect(tester.widget<Slider>(find.byType(Slider)).value, 0.5);
    expect(find.text('00:06'), findsOneWidget);

    audio.emit(const Duration(milliseconds: 6500));
    await tester.pumpAndSettle();
    expect(tester.widget<Slider>(find.byType(Slider)).value, 1.0);
  });

  testWidgets('document progress follows drag, section taps and playback',
      (tester) async {
    final audio = FakeAudioSink();
    final playback = PlaybackController(
      synthesis: FakeSynthesisClient(),
      audio: audio,
      history: FakeHistoryStore(),
      actions: FakeAudioActions(),
    )..setDocument('Doc', 'Một. Hai. Ba.');
    addTearDown(playback.dispose);
    await playback.playDocument();
    await tester.pumpWidget(_wrap(PlayerScreen(
      locale: const Locale('vi'),
      playback: playback,
    )));

    final slider = find.byType(Slider);
    expect(find.text('00:36'), findsOneWidget);
    expect(audio.played.single, '/tmp/a1.wav');

    audio.emitIndex(1);
    audio.emit(const Duration(seconds: 2));
    await tester.pumpAndSettle();
    expect(playback.activeIndex, 1);
    expect(find.text('00:14'), findsOneWidget);

    await tester.tap(find.byKey(const Key('player-section-2')));
    await tester.pumpAndSettle();
    expect(audio.playlistSeeks.last, (2, Duration.zero));
    expect(find.text('00:24'), findsOneWidget);

    final bounds = tester.getRect(slider);
    await tester.dragFrom(
      Offset(bounds.left + bounds.width * 2 / 3, bounds.center.dy),
      Offset(-bounds.width / 6, 0),
    );
    await tester.pumpAndSettle();
    final (index, offset) = audio.playlistSeeks.last;
    expect(index, 1);
    expect(offset.inMilliseconds, closeTo(6000, 1500));
    expect(playback.activeIndex, 1);

    audio.emitIndex(2);
    audio.emitCompleted();
    await tester.pumpAndSettle();
    expect(tester.widget<Slider>(slider).value, 1.0);
    expect(playback.isPlaying, isFalse);
  });

  testWidgets('seek buttons follow elapsed and remaining document time',
      (tester) async {
    final audio = FakeAudioSink();
    final playback = PlaybackController(
      synthesis: FakeSynthesisClient(),
      audio: audio,
      history: FakeHistoryStore(),
      actions: FakeAudioActions(),
    )..setDocument('Doc', 'Một. Hai. Ba.');
    addTearDown(playback.dispose);
    await playback.playDocument();
    audio.emit(const Duration(seconds: 6));
    await tester.pumpWidget(_wrap(PlayerScreen(
      locale: const Locale('vi'),
      playback: playback,
    )));

    final forward = find.byKey(const Key('player-forward'));
    final back = find.byKey(const Key('player-replay'));
    expect(find.text('−5s'), findsOneWidget);
    expect(find.text('+15s'), findsOneWidget);

    await tester.tap(forward);
    await tester.pumpAndSettle();
    expect(audio.playlistSeeks.last, (1, const Duration(seconds: 9)));
    expect(find.text('00:21'), findsOneWidget);

    audio.emitIndex(2);
    audio.emit(const Duration(seconds: 8));
    await tester.pumpAndSettle();
    expect(find.text('+4s'), findsOneWidget);
    await tester.tap(forward);
    await tester.pumpAndSettle();
    expect(playback.position, playback.duration);
    expect(tester.widget<IconButton>(forward).onPressed, isNull);

    await tester.tap(back);
    await tester.pumpAndSettle();
    expect(playback.position, const Duration(seconds: 31));

    await playback.seek(const Duration(seconds: 15));
    await tester.pumpAndSettle();
    await tester.tap(back);
    await tester.pumpAndSettle();
    expect(audio.playlistSeeks.last, (0, const Duration(seconds: 10)));

    await playback.seek(const Duration(seconds: 3));
    await tester.pumpAndSettle();
    expect(find.text('−3s'), findsOneWidget);
    await tester.tap(back);
    await tester.pumpAndSettle();
    expect(playback.position, Duration.zero);
    expect(tester.widget<IconButton>(back).onPressed, isNull);
  });

  testWidgets('Stop selects the first section and Play restarts there', (
    tester,
  ) async {
    final audio = FakeAudioSink();
    final playback = PlaybackController(
      synthesis: FakeSynthesisClient(),
      audio: audio,
      history: FakeHistoryStore(),
      actions: FakeAudioActions(),
    )..setDocument('Doc', 'Một. Hai. Ba.');
    addTearDown(playback.dispose);
    await playback.playSection(2);
    expect(playback.sections.first.audioPath, isEmpty);
    await tester.pumpWidget(_wrap(PlayerScreen(
      locale: const Locale('vi'),
      playback: playback,
    )));
    expect(playback.activeIndex, 2);

    await tester.tap(find.byKey(const Key('player-stop')));
    audio.emit(const Duration(seconds: 7));
    await tester.pumpAndSettle();

    expect(audio.stopCalls, 1);
    expect(playback.isPlaying, isFalse);
    expect(playback.activeIndex, 0);
    expect(playback.position, Duration.zero);
    final first = tester.widget<Container>(
      find.byKey(const Key('player-section-0')),
    );
    expect(
      (first.decoration! as BoxDecoration).color,
      isNot(AppColors.highlight),
    );

    await tester.tap(find.byKey(const Key('player-toggle')));
    await tester.pumpAndSettle();
    expect(playback.activeIndex, 0);
    expect(playback.isPlaying, isTrue);
  });

  group('with a real playback controller', () {
    late FakeAudioSink audio;
    late FakeAudioActions actions;
    late PlaybackController playback;

    setUp(() async {
      audio = FakeAudioSink();
      actions = FakeAudioActions();
      playback = PlaybackController(
        synthesis: FakeSynthesisClient(),
        audio: audio,
        history: FakeHistoryStore(),
        actions: actions,
      )..setDocument('Doc', 'Đoạn một. Đoạn hai.');
      await playback.playSection(0);
      await playback.seek(const Duration(seconds: 6));
    });

    testWidgets('slider and clock follow real position', (tester) async {
      await tester.pumpWidget(_wrap(PlayerScreen(
        locale: const Locale('vi'),
        playback: playback,
      )));
      final slider = tester.widget<Slider>(find.byType(Slider));
      expect(slider.value, closeTo(0.5, 0.01));
      expect(find.text('00:06'), findsOneWidget);
      expect(find.text('00:12'), findsOneWidget);
    });

    testWidgets('toggle and section selection drive the controller', (tester) async {
      await tester.pumpWidget(_wrap(PlayerScreen(
        locale: const Locale('vi'),
        playback: playback,
      )));
      await tester.tap(find.byKey(const Key('player-toggle')));
      await tester.pumpAndSettle();
      expect(audio.pauseCalls, 1);

      await tester.tap(find.byKey(const Key('player-section-1')));
      await tester.pumpAndSettle();
      expect(playback.activeIndex, 1);
    });

    testWidgets('text card follows the active section', (tester) async {
      await tester.pumpWidget(_wrap(PlayerScreen(
        locale: const Locale('vi'),
        playback: playback,
      )));
      expect(find.text('Đoạn một.'), findsOneWidget);
      expect(find.text('148 ký tự'), findsNothing);
      expect(find.byTooltip('Đã tạo'), findsOneWidget);
      expect(find.byTooltip('Chờ tạo'), findsOneWidget);
      await tester.tap(find.byKey(const Key('player-section-1')));
      await tester.pumpAndSettle();
      expect(find.text('Đoạn hai.'), findsOneWidget);
      expect(find.text('Đoạn một.'), findsOneWidget);
      expect(find.byTooltip('Đã tạo'), findsNWidgets(2));
      expect(find.byTooltip('Chờ tạo'), findsNothing);
    });

    testWidgets('the spoken section is highlighted after section selection',
        (tester) async {
      await tester.pumpWidget(_wrap(PlayerScreen(
        locale: const Locale('vi'),
        playback: playback,
      )));
      Container row(int i) =>
          tester.widget<Container>(find.byKey(Key('player-section-$i')));
      expect((row(0).decoration! as BoxDecoration).color, AppColors.highlight);
      final paragraphColor = (row(1).decoration! as BoxDecoration).color;
      expect(paragraphColor, isNot(AppColors.highlight));

      await tester.tap(find.byKey(const Key('player-section-1')));
      await tester.pumpAndSettle();
      expect((row(0).decoration! as BoxDecoration).color, paragraphColor);
      expect((row(1).decoration! as BoxDecoration).color, AppColors.highlight);
    });

    testWidgets('export defaults to full audio and can split by paragraph', (tester) async {
      final controller = PlaybackController(
        synthesis: FakeSynthesisClient(),
        audio: FakeAudioSink(),
        history: FakeHistoryStore(),
        actions: actions,
        setPlaybackSpeed: (_) async {},
      )..setDocument('Doc', 'Câu một. Câu hai.\n\nĐoạn sau.');
      addTearDown(controller.dispose);
      controller.setSpeed(1.5);
      controller.setParagraphPause(3);
      await controller.playDocument();
      await tester.pumpWidget(_wrap(PlayerScreen(
        locale: const Locale('vi'),
        playback: controller,
      )));

      final export = find.byKey(const Key('player-export'));
      expect(find.byKey(const Key('player-share')), findsNothing);
      expect(find.byKey(const Key('player-history')), findsNothing);
      await tester.tap(export);
      await tester.pumpAndSettle();
      expect(find.text('Toàn bộ âm thanh'), findsOneWidget);
      await tester.tap(find.byKey(const Key('export-files')));
      await tester.pumpAndSettle();

      final full = actions.exports.single;
      expect(full.paragraphs, [['/tmp/a1.wav', '/tmp/a2.wav'], ['/tmp/a3.wav']]);
      expect(full.rate, 1.5);
      expect(full.pauseSeconds, 3);
      expect(full.separate, isFalse);
      expect(full.destination, AudioExportDestination.files);

      await tester.tap(export);
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('export-format')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Mỗi đoạn văn một tệp').last);
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('export-library')));
      await tester.pumpAndSettle();
      expect(actions.exports.last.separate, isTrue);
      expect(actions.exports.last.destination, AudioExportDestination.library);
    });
  });
}

class _FractionalAudioSink extends FakeAudioSink {
  @override
  Future<Duration> duration() async => const Duration(milliseconds: 6500);
}
