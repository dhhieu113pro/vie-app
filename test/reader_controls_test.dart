import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vie_app/app.dart';
import 'package:vie_app/screens/reader_screen.dart';
import 'package:vie_app/screens/voice_list_screen.dart';
import 'package:vie_app/services/cit_playback.dart';
import 'package:vie_app/services/playback.dart';

import 'support/fakes.dart';

class _RecordingSynthesis extends FakeSynthesisClient {
  double? speed;
  String? voiceId;
  String? voiceName;
  String? language;

  @override
  Future<AudioAsset> generate(
    String text, {
    double speed = 1.0,
    String? voiceId,
    String? voiceName,
    String? language,
  }) async {
    this.speed = speed;
    this.voiceId = voiceId;
    this.voiceName = voiceName;
    this.language = language;
    return super.generate(text, speed: speed);
  }
}

Widget _wrap(Widget child) => MaterialApp(
      theme: ThemeData(colorScheme: ColorScheme.fromSeed(seedColor: Colors.blue)),
      home: Scaffold(body: child),
    );

void main() {
  testWidgets('Read and Voices share the active engine and its voice picker',
      (tester) async {
    tester.view.physicalSize = const Size(320, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final synthesis = _RecordingSynthesis();
    var active = ReaderEngine.vieneu;
    final playback = PlaybackController(
      synthesis: synthesis,
      audio: FakeAudioSink(),
      history: FakeHistoryStore(),
      actions: FakeAudioActions(),
      readerEngine: active,
      loadReaderEngine: (engine) async {
        if (engine == ReaderEngine.supertonic) {
          throw const PlaybackException('unavailable', statusCode: 400);
        }
        active = engine;
      },
    )..setDocument('Doc', 'Hello.');
    await tester.pumpWidget(App(
      playback: playback,
      loadVoices: () async => active == ReaderEngine.kokoro
          ? const [VoiceOption(id: 'bf_emma', name: 'Emma')]
          : const [VoiceOption(id: 'ngoc_huyen', name: 'Ngọc Huyền')],
    ));
    final menu = find.byKey(const Key('reader-engine'));
    await tester.tap(menu);
    await tester.pumpAndSettle();
    expect(find.text('English / Tiếng Việt · Supertonic 3'), findsOneWidget);
    final current = find.byKey(const Key('reader-engine-vieneu'));
    expect(tester.widget<CheckedPopupMenuItem<ReaderEngine>>(current).checked,
        isTrue);
    await tester.tap(find.byKey(const Key('reader-engine-kokoro')));
    await tester.pumpAndSettle();
    expect(playback.readerEngine, ReaderEngine.kokoro);
    expect(playback.selectedVoiceId, 'af_heart');

    await tester.tap(menu);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('reader-engine-supertonic')));
    await tester.pumpAndSettle();
    expect(playback.readerEngine, ReaderEngine.kokoro);
    expect(find.text('Cần cài đặt mô hình cho Supertonic 3.'), findsOneWidget);
    expect(find.text('Tải mô hình'), findsOneWidget);
    await tester.tap(find.widgetWithIcon(IconButton, Icons.close));
    await tester.pumpAndSettle();
    expect(find.text('Cần cài đặt mô hình cho Supertonic 3.'), findsNothing);
    expect(find.text('Tải mô hình'), findsNothing);

    expect(playback.voiceDisplayName, 'Hana');
    await tester.tap(find.byKey(const ValueKey('Giọng đọc')));
    await tester.pumpAndSettle();
    final voiceEngine = find.byKey(const Key('voice-engine'));
    await tester.tap(voiceEngine);
    await tester.pumpAndSettle();
    expect(find.text('English / Tiếng Việt · Supertonic 3'), findsOneWidget);
    expect(find.text('Tiếng Việt · VieNeu Turbo'), findsOneWidget);
    expect(
      find.descendant(
        of: find.byKey(const Key('voice-engine-kokoro')),
        matching: find.text('English · Kokoro'),
      ),
      findsOneWidget,
    );
    await tester.tap(find.byKey(const Key('voice-engine-vieneu')));
    await tester.pumpAndSettle();
    expect(playback.readerEngine, ReaderEngine.vieneu);
    expect(find.text('Ngọc Huyền'), findsOneWidget);
    await tester.tap(voiceEngine);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('voice-engine-kokoro')));
    await tester.pumpAndSettle();
    expect(playback.readerEngine, ReaderEngine.kokoro);
    expect(find.text('English · Kokoro'), findsOneWidget);
    expect(find.text('Ngọc Huyền'), findsNothing);
    await tester.tap(find.byKey(const Key('voice-preview-bf_emma')));
    await tester.pump();
    expect(synthesis.voiceId, 'bf_emma');
    expect(synthesis.language, 'en-gb');
    expect(playback.selectedVoiceId, 'af_heart');
    await tester.tap(find.text('Emma'));
    await tester.pumpAndSettle();
    expect(playback.selectedVoiceId, 'bf_emma');

    await playback.generateSection(0);
    expect(synthesis.voiceId, 'bf_emma');
    expect(synthesis.language, 'en-gb');
    expect(tester.takeException(), isNull);
  });

  test('Supertonic passes Vietnamese text to native language detection', () async {
    final synthesis = _RecordingSynthesis();
    final playback = PlaybackController(
      synthesis: synthesis,
      audio: FakeAudioSink(),
      history: FakeHistoryStore(),
      actions: FakeAudioActions(),
      readerEngine: ReaderEngine.supertonic,
    )..setDocument('Doc', 'Xin chào, mình là Maya.');
    addTearDown(playback.dispose);

    await playback.generateSection(0);
    expect(synthesis.calls, ['Xin chào, mình là Maya.']);
    expect(synthesis.language, isNull);
  });

  test('controller sends the selected speed and voice to synthesis', () async {
    final synthesis = _RecordingSynthesis();
    final c = PlaybackController(
      synthesis: synthesis,
      audio: FakeAudioSink(),
      history: FakeHistoryStore(),
      actions: FakeAudioActions(),
    )..setDocument('Doc', 'Một. Hai.');

    c.setSpeed(1.5);
    c.setVoice(id: 'ngoc_huyen', name: 'Ngọc Huyền');
    await c.generateSection(0);

    expect(synthesis.speed, 1.5);
    expect(synthesis.voiceId, 'ngoc_huyen');
    expect(synthesis.voiceName, 'Ngọc Huyền');
  });

  test('speed and voice changes invalidate already-generated audio', () async {
    final c = PlaybackController(
      synthesis: FakeSynthesisClient(),
      audio: FakeAudioSink(),
      history: FakeHistoryStore(),
      actions: FakeAudioActions(),
    )..setDocument('Doc', 'Một. Hai.');
    await c.generateSection(0);
    expect(c.sections[0].state, 'ready');

    c.setSpeed(1.25);
    expect(c.sections[0].state, 'idle');
    expect(c.sections[0].audioPath, '');

    await c.generateSection(0);
    c.setVoice(id: 'manh_dung', name: 'Mạnh Dũng');
    expect(c.sections[0].state, 'idle');
  });

  testWidgets('reader speed dropdown updates the controller', (tester) async {
    final c = PlaybackController(
      synthesis: FakeSynthesisClient(),
      audio: FakeAudioSink(),
      history: FakeHistoryStore(),
      actions: FakeAudioActions(),
    )..setDocument('Doc', 'Một. Hai.');
    await tester.pumpWidget(_wrap(ReaderScreen(locale: const Locale('vi'), playback: c)));
    await tester.tap(find.byType(DropdownButton<double>));
    await tester.pumpAndSettle();
    await tester.tap(find.text('1.50x').last);
    await tester.pumpAndSettle();
    expect(c.speed, 1.5);
    expect(find.text('1.50x'), findsOneWidget);
  });

  testWidgets('home shows the active voice when a voice is chosen',
      (tester) async {
    final c = PlaybackController(
      synthesis: FakeSynthesisClient(),
      audio: FakeAudioSink(),
      history: FakeHistoryStore(),
      actions: FakeAudioActions(),
    );
    await tester.pumpWidget(App(playback: c));
    expect(find.byKey(const Key('reader-voice')), findsOneWidget);

    c.setVoice(id: 'manh_dung', name: 'Mạnh Dũng');
    await tester.pumpAndSettle();
    expect(find.text('Mạnh Dũng'), findsOneWidget);
  });

  testWidgets('voice selection reports the chosen voice', (tester) async {
    String? picked;
    String? pickedId;
    await tester.pumpWidget(_wrap(VoiceListScreen(
      locale: const Locale('vi'),
      selectedVoiceId: 'F1',
      loadVoices: fakeVoiceCatalog,
      onSelectVoice: (voice) {
        picked = voice.name;
        pickedId = voice.id;
      },
    )));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('voice-row-M1')));
    await tester.pumpAndSettle();
    expect(picked, 'Mạnh Dũng');
    expect(pickedId, 'M1');
  });


}