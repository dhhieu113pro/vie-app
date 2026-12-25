import 'dart:async';
import 'dart:typed_data';

import 'package:audio_service/audio_service.dart';
import 'package:flutter/widgets.dart' show Brightness, WidgetsBinding;
import 'package:flutter_test/flutter_test.dart';
import 'package:vie_app/services/media_notification.dart';
import 'package:vie_app/services/playback.dart';
import 'package:vie_app/services/playback_buffer.dart';

import 'support/fakes.dart';

PlaybackController controller({
  SynthesisClient? synthesis,
  AudioSink? audio,
  HistoryStore? history,
  AudioActions? actions,
}) =>
    PlaybackController(
      synthesis: synthesis ?? FakeSynthesisClient(),
      audio: audio ?? FakeAudioSink(),
      history: history ?? FakeHistoryStore(),
      actions: actions ?? FakeAudioActions(),
    );

class _FailingHistoryStore implements HistoryStore {
  @override
  Future<List<HistoryItem>> list() async => throw StateError('offline');

  @override
  Future<void> saveDocument({
    required String title,
    required String text,
    ({String title, String text})? previous,
  }) async => throw StateError('offline');

  @override
  Future<void> clear() async => throw StateError('offline');
}

class _StreamingSynthesis extends FakeSynthesisClient
    implements TurboStreamingSynthesisClient {
  final _sections = <String, Completer<AudioAsset>>{};
  final _live = <String, StreamController<Uint8List>>{};
  int cancellations = 0;

  Completer<AudioAsset> _section(String text) =>
      _sections.putIfAbsent(text, Completer<AudioAsset>.new);
  StreamController<Uint8List> _pcm(String text) =>
      _live.putIfAbsent(text, StreamController<Uint8List>.broadcast);

  /// Generates one more second of [text].
  Future<void> say(String text) async {
    _pcm(text).add(Uint8List(48000 * 2));
    await Future<void>.delayed(Duration.zero);
  }

  void finish(String text) {
    unawaited(_pcm(text).close());
    _section(text).complete(
      AudioAsset(id: '', audioUrl: '', localPath: '/$text.wav', duration: 1),
    );
  }

  void failSection(String text) {
    unawaited(_pcm(text).close());
    _section(text).completeError(StateError('broken'));
  }

  @override
  TurboAudioStream streamTurboSection(
    String text, {
    String? voiceId,
    String? voiceName,
  }) {
    final pending = _section(text);
    return (
      live: _pcm(text).stream,
      audio: pending.future,
      cancel: () {
        cancellations++;
        unawaited(_pcm(text).close());
        if (!pending.isCompleted)
          pending.completeError(StateError('cancelled'));
      },
    );
  }
}

void main() {
  group('live Turbo', () {
    late _StreamingSynthesis client;
    late FakeAudioSink audio;
    PlaybackController start(String text, {int buffer = 1}) {
      client = _StreamingSynthesis();
      audio = FakeAudioSink();
      final c = PlaybackController(
        synthesis: client,
        audio: audio,
        history: FakeHistoryStore(),
        actions: FakeAudioActions(),
        readerEngine: ReaderEngine.vieneu,
        bufferSettings: PlaybackBuffer(sections: buffer),
      )..setDocument('Doc', text);
      addTearDown(c.dispose);
      return c;
    }

    test('plays a section while the rest is generated', () async {
      final c = start('Một.\n\nHai.');
      final reading = c.playDocument();
      await Future<void>.delayed(Duration.zero);
      await client.say('Một.');
      expect(audio.played, isEmpty);
      await client.say('Một.');
      expect(audio.played, ['clip-0']);
      expect(c.sections.first.state, 'generating');
      expect(c.isBuffering, isFalse);

      client.finish('Một.');
      client.finish('Hai.');
      await reading;
      expect(audio.playlists.single, [
        'clip-0',
        'clip-1',
        '/Một..wav', // Only the pause between paragraphs.
        '/Hai..wav',
      ]);
      expect(
        audio.playlistSections.single.map(
          (s) => (
            s.offset.inSeconds,
            s.speechDuration.inSeconds,
            s.pauseAfter.inSeconds,
          ),
        ),
        [(0, 1, 0), (1, 1, 0), (2, 0, 1), (0, 1, 0)],
      );
      expect(c.sections.every((s) => s.state == 'ready'), isTrue);
      expect(c.duration, const Duration(seconds: 4));
      await c.playDocument(startAt: 1);
      expect(audio.playlistSeeks.last, (1, Duration.zero));
    });

    test('waits for more audio when it runs dry mid-section', () async {
      final c = start('Một.');
      final reading = c.playDocument();
      await Future<void>.delayed(Duration.zero);
      await client.say('Một.');
      await client.say('Một.');
      audio.emit(const Duration(milliseconds: 950));
      audio.emitCompleted();
      await Future<void>.delayed(Duration.zero);
      expect(c.isPlaying, isTrue);
      expect(c.playbackBufferProgress, (ready: 0, target: 1));

      await client.say('Một.');
      expect(audio.resumeCalls, 0);
      await client.say('Một.');
      expect(c.isBuffering, isFalse);
      expect(audio.playlistSeeks, [(0, const Duration(seconds: 1))]);
      expect(audio.resumeCalls, 1);

      client.finish('Một.');
      await reading;
      expect(c.duration, const Duration(seconds: 4));
    });

    test('plays what is left when generation ends after running dry', () async {
      final c = start('Một.');
      final reading = c.playDocument();
      await Future<void>.delayed(Duration.zero);
      await client.say('Một.');
      await client.say('Một.');
      audio.emit(const Duration(seconds: 1));
      audio.emitCompleted();
      await Future<void>.delayed(Duration.zero);
      client.finish('Một.');
      await reading;
      expect(audio.playlistSeeks, [(0, const Duration(seconds: 1))]);
      expect(audio.resumeCalls, 1);
      expect(c.isPlaying, isTrue);
    });

    test('a larger buffer still waits for whole sections', () async {
      final c = start('Một. Hai.', buffer: 2);
      final reading = c.playDocument();
      await Future<void>.delayed(Duration.zero);
      await client.say('Một.');
      await client.say('Một.');
      expect(audio.playlists, isEmpty);
      client.finish('Một.');
      client.finish('Hai.');
      await reading;
      expect(audio.playlists.single, ['/Một..wav', '/Hai..wav']);
    });

    test('reports a failure after live audio started', () async {
      final c = start('Một.');
      final reading = c.playDocument();
      await Future<void>.delayed(Duration.zero);
      await client.say('Một.');
      await client.say('Một.');
      client.failSection('Một.');
      await reading;
      expect(c.message, contains('broken'));
      expect(c.sections.single.state, 'error');
    });
  });

  test(
    'Turbo caps the required buffer at the number of remaining sections',
    () async {
      final client = _StreamingSynthesis();
      final audio = FakeAudioSink();
      final c = PlaybackController(
        synthesis: client,
        audio: audio,
        history: FakeHistoryStore(),
        actions: FakeAudioActions(),
        readerEngine: ReaderEngine.vieneu,
        bufferSettings: PlaybackBuffer(sections: 4),
      )..setDocument('Doc', 'Một câu để thử.');
      addTearDown(c.dispose);
      final reading = c.playDocument();
      await Future<void>.delayed(Duration.zero);
      expect(c.playbackBufferProgress, (ready: 0, target: 1));
      expect(audio.playlists, isEmpty);

      client.finish('Một câu để thử.');
      await reading;
      expect(c.playbackBufferProgress, isNull);
      expect(audio.played, ['/Một câu để thử..wav']);
    },
  );

  test('Turbo waits at startup, through a seek and after a gap', () async {
    final client = _StreamingSynthesis();
    final audio = FakeAudioSink();
    final c = PlaybackController(
      synthesis: client,
      audio: audio,
      history: FakeHistoryStore(),
      actions: FakeAudioActions(),
      readerEngine: ReaderEngine.vieneu,
      bufferSettings: PlaybackBuffer(sections: 2),
    )..setDocument('Doc', 'Một. Hai. Ba.');
    addTearDown(c.dispose);
    final playback = c.playDocument();
    client.finish('Một.');
    await Future<void>.delayed(Duration.zero);
    expect(c.playbackBufferProgress, (ready: 1, target: 2));
    await c.seek(const Duration(milliseconds: 150));
    expect(audio.resumeCalls, 0);
    expect(audio.playlistSeeks, isEmpty);

    client.finish('Hai.');
    await Future<void>.delayed(Duration.zero);
    expect(audio.resumeCalls, 1);
    expect(audio.playlistSeeks.last, (0, const Duration(milliseconds: 150)));
    expect(audio.playlists.single, ['/Một..wav', '/Hai..wav']);

    audio.emitIndex(1);
    await Future<void>.delayed(Duration.zero);
    audio.emitCompleted();
    await Future<void>.delayed(Duration.zero);
    expect(c.playbackBufferProgress, (ready: 0, target: 1));
    expect(audio.resumeCalls, 1);
    client.finish('Ba.');
    await playback;
    expect(audio.resumeCalls, 2);
    expect(c.playbackBufferProgress, isNull);
  });

  test('stopping Turbo cancels the active synthesis request', () async {
    final client = _StreamingSynthesis();
    final c = PlaybackController(
      synthesis: client,
      audio: FakeAudioSink(),
      history: FakeHistoryStore(),
      actions: FakeAudioActions(),
      readerEngine: ReaderEngine.vieneu,
    )..setDocument('Doc', 'Một câu để thử.');
    addTearDown(c.dispose);
    final reading = c.playDocument();
    await Future<void>.delayed(Duration.zero);
    await c.stop();
    await reading;
    expect(client.cancellations, 1);
    expect(c.sections.single.state, 'idle');
  });

  test(
    'paragraph gaps count on the timeline and only follow paragraph ends',
    () async {
      final audio = FakeAudioSink();
      final rates = <double>[];
      final c = PlaybackController(
        synthesis: FakeSynthesisClient(),
        audio: audio,
        history: FakeHistoryStore(),
        actions: FakeAudioActions(),
        readerEngine: ReaderEngine.vieneu,
        setPlaybackSpeed: (speed) async => rates.add(speed),
      )..setDocument('Doc', 'First. Second.\r\nThird line\r\n  \r\nLast.');
      addTearDown(c.dispose);
      c.setSpeed(1.5);
      c.setParagraphPause(3);
      await c.playDocument();

    expect(c.sections.map((section) => section.number), ['1.1', '1.2', '1.3', '2.1']);
    expect(rates, [1.5]);
    expect(
      audio.playlistSections.single.map((section) => section.pauseAfter),
      [Duration.zero, Duration.zero, const Duration(milliseconds: 4500), Duration.zero],
    );
    expect(c.duration, const Duration(milliseconds: 52500));
    await c.seek(const Duration(seconds: 38));
    expect(audio.playlistSeeks.last, (2, const Duration(seconds: 14)));
    await c.next();
    expect(audio.playlistSeeks.last, (3, Duration.zero));
  });

  test('paragraph pause stays in effect when switching engines', () async {
    final audio = FakeAudioSink();
    final controller = PlaybackController(
      synthesis: FakeSynthesisClient(),
      audio: audio,
      history: FakeHistoryStore(),
      actions: FakeAudioActions(),
      loadReaderEngine: (_) async {},
      setPlaybackSpeed: (_) async {},
    )..setDocument('Doc', 'First paragraph.\n\nSecond paragraph.');
    addTearDown(controller.dispose);
    controller.setParagraphPause(3);
    controller.setSpeed(1.5);

    for (final engine in ReaderEngine.values) {
      await controller.switchReaderEngine(engine);
      await controller.playDocument();
      expect(controller.paragraphPauseSeconds, 3, reason: engine.label);
      expect(
        audio.playlistSections.last.map((section) => section.pauseAfter),
        [Duration(milliseconds: engine.isVieNeu ? 4500 : 3000), Duration.zero],
        reason: engine.label,
      );
      await controller.stop();
    }
  });

  testWidgets('active media artwork follows Android brightness', (tester) async {
    final c = controller()..setDocument('My reading', 'Một.');
    addTearDown(c.dispose);
    addTearDown(tester.platformDispatcher.clearPlatformBrightnessTestValue);
    final light = Uri.file('/light.png');
    final dark = Uri.file('/dark.png');
    tester.platformDispatcher.platformBrightnessTestValue = Brightness.light;
    final media = ReadingMediaHandler(c, artwork: (light: light, dark: dark));
    addTearDown(() => WidgetsBinding.instance.removeObserver(media));
    await c.playDocument();

    expect(media.mediaItem.value?.artUri, light);
    tester.platformDispatcher.platformBrightnessTestValue = Brightness.dark;
    expect(media.mediaItem.value?.artUri, dark);
    expect(media.mediaItem.value?.title, 'My reading');
    expect(c.isPlaying, isTrue);
  });
  test('media controls share reading title and pause, resume and stop playback',
      () async {
    final audio = FakeAudioSink();
    final c = controller(audio: audio)..setDocument('My reading', 'Một. Hai.');
    addTearDown(c.dispose);
    final media = ReadingMediaHandler(c);
    expect(media.mediaItem.value, isNull);
    await c.playDocument();
    expect(media.mediaItem.value?.title, 'My reading');
    expect(media.playbackState.value.controls, [MediaControl.pause, MediaControl.stop]);

    await media.pause();
    expect(c.isPlaying, isFalse);
    expect(media.playbackState.value.controls, [MediaControl.play, MediaControl.stop]);
    await media.play();
    expect(c.isPlaying, isTrue);
    expect(audio.resumeCalls, 1);
    await media.stop();
    expect(c.isPlaying, isFalse);
    expect(audio.stopCalls, 1);
    expect(c.position, Duration.zero);
    expect(media.mediaItem.value, isNull);
    expect(media.playbackState.value.processingState, AudioProcessingState.idle);

    await c.toggle();
    expect(c.isPlaying, isTrue);
    expect(audio.playlists, hasLength(2));
  });

  test('media stop cancels a reading while more sections are being generated',
      () async {
    final audio = FakeAudioSink();
    final synthesis = _DelayedSecondSection();
    final c = controller(synthesis: synthesis, audio: audio)
      ..setDocument('My reading', 'Một. Hai.');
    addTearDown(c.dispose);
    final media = ReadingMediaHandler(c);
    final reading = c.playDocument();
    await synthesis.secondStarted.future;
    await media.stop();
    synthesis.finishSecond.complete();
    await reading;
    expect(media.mediaItem.value, isNull);
    expect(audio.played, hasLength(1));
    expect(audio.playlists.single, hasLength(1));
  });

  test('playback-only speed preserves generated sections', () async {
    final rates = <double>[];
    final c = PlaybackController(
      synthesis: FakeSynthesisClient(),
      audio: FakeAudioSink(),
      history: FakeHistoryStore(),
      actions: FakeAudioActions(),
      setPlaybackSpeed: (rate) async => rates.add(rate),
    )..setDocument('Doc', 'Một đoạn.');
    addTearDown(c.dispose);
    await c.playSection(0);
    final path = c.active?.audioPath;
    c.setSpeed(1.25);
    expect(rates, [1.25]);
    expect(c.active?.audioPath, path);
    expect(c.isPlaying, isTrue);
  });

  test('splitSections makes one section per sentence', () {
    final c = controller();
    c.setDocument('Doc', 'Một. Hai! Ba?');
    expect(c.sections.map((s) => s.text), ['Một.', 'Hai!', 'Ba?']);

    c.setDocument('Doc', 'Một câu duy nhất');
    expect(c.sections, hasLength(1));
  });

  test('sentence splitting handles initials, dialogue and punctuation spacing', () {
    final sections = PlaybackController.splitDocument(
      'Mr. Bennet met Mrs. Long and J. Austen . They left. “Why?” she asked. '
      '“No.” He stayed!\nAnother line .',
    );
    expect(sections.map((s) => s.text), [
      'Mr. Bennet met Mrs. Long and J. Austen.',
      'They left.',
      '“Why?” she asked.',
      '“No.”',
      'He stayed!',
      'Another line.',
    ]);
  });

  test('generateSection marks ready, picks the section and notifies', () async {
    final c = controller();
    c.setDocument('Doc', 'Một. Hai. Ba.');
    var notices = 0;
    c.addListener(() => notices++);

    await c.generateSection(1);

    expect(c.sections[1].state, 'ready');
    expect(c.sections[1].audioPath, '/tmp/a1.wav');
    expect(c.activeIndex, 1);
    expect(notices, greaterThan(0));
  });

  test('generateSection records an error instead of staying generating',
      () async {
    final c = controller(synthesis: FakeSynthesisClient(fail: true));
    c.setDocument('Doc', 'Một. Hai.');

    await c.generateSection(0);

    expect(c.sections[0].state, 'error');
    expect(c.message, contains('server boom'));
  });

  test('replay of a ready section does not generate it twice', () async {
    final synthesis = FakeSynthesisClient();
    final c = controller(synthesis: synthesis);
    c.setDocument('Doc', 'Một. Hai.');

    await c.generateSection(0);
    await c.generateSection(0);

    expect(synthesis.calls, hasLength(1));
  });

  test('play, pause and next work from the shared controller', () async {
    final audio = FakeAudioSink();
    final c = controller(audio: audio);
    c.setDocument('Doc', 'Một. Hai.');

    await c.playSection(0);
    expect(audio.played, ['/tmp/a1.wav']);
    expect(c.isPlaying, isTrue);

    await c.toggle();
    expect(audio.pauseCalls, 1);
    expect(c.isPlaying, isFalse);

    await c.next();
    expect(c.activeIndex, 1);
    expect(audio.played, ['/tmp/a1.wav', '/tmp/a2.wav']);
  });

  test('plays the first section while later audio is generated', () async {
    final audio = FakeAudioSink();
    final synthesis = _DelayedSecondSection();
    final c = controller(audio: audio, synthesis: synthesis);
    addTearDown(c.dispose);
    c.setDocument('Doc', 'Một. Hai. Ba.');

    expect(c.activeDocumentAudio(c.title, c.text), DocumentAudioState.idle);
    expect(c.documentAudioProgress, (finished: 0, total: 3));
    final preparation = c.playDocument();
    expect(c.activeDocumentAudio(c.title, c.text), DocumentAudioState.queued);
    await synthesis.secondStarted.future;
    expect(c.activeDocumentAudio(c.title, c.text), DocumentAudioState.generating);
    expect(c.documentAudioProgress, (finished: 1, total: 3));
    expect(c.isPreparing, isTrue);
    expect(c.isPlaying, isTrue);
    expect(c.duration, const Duration(seconds: 12));
    expect(audio.playlists.single, ['/tmp/a1.wav']);

    await c.seek(const Duration(seconds: 3));
    expect(audio.playlistSeeks.last, (0, const Duration(seconds: 3)));

    audio.emitCompleted();
    await Future<void>.delayed(Duration.zero);
    expect(c.position, const Duration(seconds: 12));
    expect(c.isPlaying, isTrue);

    synthesis.finishSecond.complete();
    await preparation;
    expect(c.activeDocumentAudio(c.title, c.text), DocumentAudioState.ready);
    expect(c.documentAudioProgress, (finished: 3, total: 3));
    expect(c.isPreparing, isFalse);
    expect(c.duration, const Duration(seconds: 36));
    expect(audio.playlists.single, ['/tmp/a1.wav', '/tmp/a2.wav', '/tmp/a3.wav']);
    expect(audio.playlistSeeks.last, (1, Duration.zero));
    expect(audio.resumeCalls, 1);
  });

  test('Turbo starts after the first section by default', () async {
    final audio = FakeAudioSink();
    final synthesis = _GatedSections(['Hai.']);
    final c = PlaybackController(
      synthesis: synthesis,
      audio: audio,
      history: FakeHistoryStore(),
      actions: FakeAudioActions(),
      turboVoices: true,
    )..setDocument('Doc', 'Một. Hai.');
    addTearDown(c.dispose);

    final preparation = c.playDocument();
    await synthesis.started('Hai.');
    expect(c.isBuffering, isFalse);
    expect(audio.played, isNotEmpty);

    synthesis.release('Hai.');
    await preparation;
  });

  test('Turbo uses a two-section preference at startup and after a gap', () async {
    final audio = FakeAudioSink();
    final synthesis = _GatedSections(['Hai.', 'Ba.', 'Bốn.', 'Năm.']);
    final c = PlaybackController(
      synthesis: synthesis,
      audio: audio,
      history: FakeHistoryStore(),
      actions: FakeAudioActions(),
      turboVoices: true,
      bufferSettings: PlaybackBuffer(sections: 2),
    )..setDocument('Doc', 'Một. Hai. Ba. Bốn. Năm.');
    addTearDown(c.dispose);

    final preparation = c.playDocument();
    await synthesis.started('Hai.');
    expect(c.isBuffering, isTrue);
    expect(c.duration, const Duration(seconds: 12));
    expect(audio.played, isEmpty);
    expect(audio.resumeCalls, 0);

    synthesis.release('Hai.');
    await synthesis.started('Ba.');
    expect(audio.resumeCalls, 1);
    expect(c.isBuffering, isFalse);

    audio.emitIndex(1);
    audio.emitCompleted();
    await Future<void>.delayed(Duration.zero);
    expect(c.isBuffering, isTrue);
    expect(audio.pauseCalls, 1);

    synthesis.release('Ba.');
    await synthesis.started('Bốn.');
    expect(audio.resumeCalls, 1);
    expect(c.isBuffering, isTrue);

    synthesis.release('Bốn.');
    await synthesis.started('Năm.');
    expect(audio.playlistSeeks.last, (2, Duration.zero));
    expect(audio.resumeCalls, 2);
    expect(c.isBuffering, isFalse);

    audio.emitIndex(3);
    audio.emitCompleted();
    await Future<void>.delayed(Duration.zero);
    synthesis.release('Năm.');
    await preparation;
    expect(audio.playlistSeeks.last, (4, Duration.zero));
    expect(audio.resumeCalls, 3);
    expect(c.isBuffering, isFalse);
  });

  test('history loads, clears and replays a real entry', () async {
    final synthesis = FakeSynthesisClient();
    final audio = FakeAudioSink();
    final store = FakeHistoryStore([historyItem('h1', '/api/history/h1/audio')]);
    final c = controller(
      synthesis: synthesis,
      audio: audio,
      history: store,
    );

    await c.refreshHistory();
    expect(c.history.map((h) => h.id), ['h1']);

    await c.clearHistory();
    expect(store.clearCalls, 1);
    expect(c.history, isEmpty);

    await c.playHistory(historyItem('h2', '/api/history/h2/audio'));
    expect(synthesis.fetched, ['/api/history/h2/audio']);
    expect(audio.played, ['/tmp/history.wav']);
  });

  test('playHistory surfaces a failed audio fetch as an error', () async {
    final c = controller();
    await c.playHistory(historyItem('bad', '/api/history/missing/audio'));
    expect(c.message, contains('404'));
    expect(c.isPlaying, isFalse);
  });

  test('share and save are safe with no generated audio', () async {
    final c = controller();
    await c.share();
    await c.save();
    expect(c.message, isNotEmpty);
  });

  test('live position from the audio sink updates the controller', () async {
    final audio = FakeAudioSink();
    final c = controller(audio: audio);
    c.setDocument('Doc', 'Một.');
    await c.playSection(0);

    audio.emit(const Duration(seconds: 3));
    await Future<void>.delayed(Duration.zero);

    expect(c.position, const Duration(seconds: 3));
  });

  test('a failed history refresh is reported instead of thrown', () async {
    final c = controller(history: _FailingHistoryStore());
    await c.refreshHistory();
    expect(c.message, contains('offline'));
    expect(c.history, isEmpty);
  });

  test('share and save use the active section audio', () async {
    final actions = FakeAudioActions();
    final c = controller(actions: actions);
    c.setDocument('Doc', 'Một.');
    await c.generateSection(0);

    await c.share();
    await c.save();

    expect(actions.shared, ['/tmp/a1.wav']);
    expect(actions.saved, ['/tmp/a1.wav']);
  });

  group('reading progress', () {
    const text = 'Một hai. Ba bốn.\n\nNăm sáu. Bảy tám.';
    const split = 16;
    const parts = [
      (start: 0, end: split, number: 1, title: 'Một'),
      (start: split + 2, end: text.length, number: 2, title: 'Hai'),
    ];

    PlaybackController controller(SynthesisClient synthesis, FakeAudioSink audio) {
      final c = PlaybackController(
        synthesis: synthesis,
        audio: audio,
        history: FakeHistoryStore(),
        actions: FakeAudioActions(),
      );
      addTearDown(c.dispose);
      return c;
    }

    test('every sentence of every chapter restores to itself', () async {
      final synthesis = FakeCachedSynthesisClient();
      final c = controller(synthesis, FakeAudioSink());
      for (final part in parts) {
        for (final sentence in [0, 1]) {
          c.setDocument('Doc', text, part: part, documentParts: parts);
          await c.playDocument(startAt: sentence);
          final progress = c.documentProgress!;
          await c.stop();
          c.setDocument('Doc', text, part: parts.first, documentParts: parts);
          c.restoreProgress(progress);
          expect((c.documentPart, c.activeIndex), (part, sentence));
        }
      }
    });

    test('nothing is reported until audio is loaded', () {
      final c = controller(FakeSynthesisClient(), FakeAudioSink())
        ..setDocument('Doc', text);
      expect(c.documentProgress, isNull);
    });

    test('the end of the last chapter counts as finished', () async {
      final audio = FakeAudioSink();
      final c = controller(FakeSynthesisClient(), audio)
        ..setDocument('Doc', 'Một câu.');
      await c.playDocument();
      expect(c.documentProgress, 0);
      audio.emitCompleted();
      await pumpEventQueue();
      expect(c.isPlaying, isFalse);
      expect(c.documentProgress, 1);
    });

    test('resuming speaks the saved sentence before generating others', () async {
      final synthesis = FakeSynthesisClient();
      final audio = FakeAudioSink();
      final c = controller(synthesis, audio)..setDocument('Doc', text);
      await c.playDocument(startAt: 2);
      final place = c.documentProgress!;
      c.setDocument('Another', 'Khác.');
      c.setDocument('Doc', text);
      synthesis.calls.clear();
      c.restoreProgress(place);
      await c.resume();
      expect(c.activeIndex, 2);
      expect(synthesis.calls, ['Năm sáu.', 'Bảy tám.', 'Một hai.', 'Ba bốn.']);
      expect(audio.playlists.last, hasLength(2));
      expect(c.canExport, isTrue);
    });

    test('a place in the middle keeps the whole timeline', () async {
      final audio = FakeAudioSink();
      final c = controller(FakeSynthesisClient(), audio)
        ..setDocument('Doc', text);
      await c.playDocument(startAt: 2);
      expect(c.position, greaterThan(Duration.zero));
      expect(c.duration, c.position + const Duration(seconds: 24));

      audio.emitIndex(1);
      audio.emit(const Duration(seconds: 3));
      await pumpEventQueue();
      expect(c.activeIndex, 3);
      expect(c.position, c.duration - const Duration(seconds: 9));

      await c.previous();
      expect(c.activeIndex, 2);
      expect(audio.playlistSeeks.last, (0, Duration.zero));
      await c.previous();
      expect(c.activeIndex, 1);
      expect(c.isPlaying, isTrue);
      expect(audio.playlists.last, hasLength(4));
      await c.pause();
      await c.seek(Duration.zero);
      expect((c.activeIndex, c.isPlaying), (0, false));
      await c.previous();
      expect(c.activeIndex, 0);
    });

    test('next stops at the last sentence instead of starting over', () async {
      final c = controller(FakeSynthesisClient(), FakeAudioSink())
        ..setDocument('Doc', text);
      await c.playDocument(startAt: 3);
      await c.next();
      expect(c.activeIndex, 3);
    });

    test('changing the voice or speed keeps the place', () async {
      final c = controller(FakeSynthesisClient(), FakeAudioSink())
        ..setDocument('Doc', text);
      await c.playDocument(startAt: 2);
      c.setVoice(id: 'other', name: 'Khác');
      expect(c.activeIndex, 2);
      c.setSpeed(1.5);
      expect(c.activeIndex, 2);
      await c.resume();
      expect((c.activeIndex, c.isPlaying), (2, true));
    });

    test('sleeping at the end of a chapter waits at the next one', () async {
      final audio = FakeAudioSink();
      final c = controller(FakeSynthesisClient(), audio)
        ..setDocument('Doc', text, part: parts.first, documentParts: parts);
      await c.playDocument(startAt: 1);
      c.setSleepTimer(atPartEnd: true);
      audio.emitCompleted();
      await pumpEventQueue();
      expect(c.sleepAtPartEnd, isFalse);
      expect((c.documentPart, c.isPlaying), (parts.last, false));
      await c.resume();
      expect(c.active!.text, 'Năm sáu.');
    });

    test('jumping ahead drops the sentences in between', () async {
      final synthesis = _GatedSections(['Ba bốn.', 'Bảy tám.']);
      final audio = FakeAudioSink();
      final c = controller(synthesis, audio)..setDocument('Doc', text);
      final reading = c.playDocument();
      await synthesis.started('Ba bốn.');
      final jump = c.playDocument(startAt: 3);
      await synthesis.started('Bảy tám.');
      synthesis.release('Bảy tám.');
      await pumpEventQueue();
      expect((c.activeIndex, c.isPlaying), (3, true));
      expect(audio.playlists.last, hasLength(1));
      synthesis.release('Ba bốn.');
      await Future.wait([reading, jump]);
      expect(c.activeIndex, 3);
      expect(c.sections.every((s) => s.state == 'ready'), isTrue);
    });

    testWidgets('the sleep timer pauses once', (tester) async {
      final c = controller(FakeSynthesisClient(), FakeAudioSink())
        ..setDocument('Doc', text);
      await c.playDocument();
      c.setSleepTimer(minutes: 10);
      await tester.pump(const Duration(minutes: 9));
      expect((c.sleepMinutes, c.isPlaying), (1, true));
      await tester.pump(const Duration(minutes: 1));
      expect((c.sleepMinutes, c.isPlaying), (null, false));
      await c.resume();
      await tester.pump(const Duration(minutes: 20));
      expect(c.isPlaying, isTrue);
    });

  });
}

class _DelayedSecondSection extends FakeSynthesisClient {
  final secondStarted = Completer<void>();
  final finishSecond = Completer<void>();

  @override
  Future<AudioAsset> generate(
    String text, {
    double speed = 1.0,
    String? voiceId,
    String? voiceName,
    String? language,
  }) async {
    if (text == 'Hai.') {
      secondStarted.complete();
      await finishSecond.future;
    }
    return super.generate(text);
  }
}

class _GatedSections extends FakeSynthesisClient {
  _GatedSections(List<String> sections)
      : _started = {for (final text in sections) text: Completer<void>()},
        _released = {for (final text in sections) text: Completer<void>()};

  final Map<String, Completer<void>> _started;
  final Map<String, Completer<void>> _released;

  Future<void> started(String text) => _started[text]!.future;
  void release(String text) => _released[text]!.complete();

  @override
  Future<AudioAsset> generate(
    String text, {
    double speed = 1.0,
    String? voiceId,
    String? voiceName,
    String? language,
  }) async {
    final gate = _released[text];
    if (gate != null) {
      _started[text]!.complete();
      await gate.future;
    }
    return super.generate(
      text,
      speed: speed,
      voiceId: voiceId,
      voiceName: voiceName,
      language: language,
    );
  }
}
