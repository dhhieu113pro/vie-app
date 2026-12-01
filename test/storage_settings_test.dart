import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:vie_app/app.dart';
import 'package:vie_app/services/app_storage.dart';
import 'package:vie_app/services/playback.dart';

import 'support/fakes.dart';

class TestStorage extends AppStorage {
  TestStorage()
    : super(
        modelsRoot: Directory.systemTemp,
        support: Directory.systemTemp,
        audioDir: Directory.systemTemp,
        sectionCache: Directory.systemTemp,
        waitForAudioWrites: () async {},
        deleteReaderAudio: (_) async {},
      );

  int audioBytes = 3500;
  int clearCalls = 0;
  final engines = {ReaderEngine.kokoro: 300000000};
  final deleted = <ReaderEngine>[];

  @override
  Future<Map<ReaderEngine, int>> engineSizes() async => Map.of(engines);

  @override
  Future<void> deleteEngine(ReaderEngine engine) async {
    deleted.add(engine);
    engines.remove(engine);
  }

  @override
  Future<StorageUsage> measure() async =>
      (engineBytes: 700000000, audioBytes: audioBytes);

  @override
  Future<void> clearGeneratedAudio() async {
    clearCalls++;
    audioBytes = 0;
  }
}

void main() {
  testWidgets('Storage deletes an engine only after confirmation', (
    tester,
  ) async {
    final storage = TestStorage();
    await tester.pumpWidget(App(storage: storage));
    await tester.tap(find.text('Cài đặt'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('settings-storage')));
    await tester.pumpAndSettle();

    final delete = find.byKey(const Key('storage-delete-kokoro'));
    await tester.tap(delete);
    await tester.pumpAndSettle();
    expect(find.text('Xóa Kokoro?'), findsOneWidget);
    await tester.tap(find.text('Hủy'));
    await tester.pumpAndSettle();
    expect(storage.deleted, isEmpty);

    await tester.tap(delete);
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Xóa bộ đọc'));
    await tester.pumpAndSettle();
    expect(storage.deleted, [ReaderEngine.kokoro]);
    expect(delete, findsNothing);
    expect(storage.clearCalls, 0);
  });

  testWidgets('Storage confirms deletion and refreshes the audio total', (
    tester,
  ) async {
    final storage = TestStorage();
    final audio = FakeAudioSink();
    final synthesis = FakeSynthesisClient();
    final playback = PlaybackController(
      synthesis: synthesis,
      audio: audio,
      history: FakeHistoryStore(),
      actions: FakeAudioActions(),
    )..setDocument('Doc', 'Một đoạn.');
    addTearDown(playback.dispose);
    await playback.playDocument();

    await tester.pumpWidget(App(storage: storage, playback: playback));
    await tester.tap(find.text('Cài đặt'));
    await tester.pumpAndSettle();
    final settingsRow = find.byKey(const Key('settings-storage'));
    await tester.ensureVisible(settingsRow);
    await tester.tap(settingsRow);
    await tester.pumpAndSettle();

    final clear = find.byKey(const Key('storage-clear-audio'));
    expect(find.text('Bộ nhớ'), findsOneWidget);
    expect(find.text('700.0 MB'), findsOneWidget);
    expect(find.text('3.5 KB'), findsOneWidget);
    await tester.tap(clear);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Hủy'));
    await tester.pumpAndSettle();
    expect(storage.clearCalls, 0);
    expect(playback.isPlaying, isTrue);

    await tester.tap(clear);
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Xóa âm thanh đã tạo'));
    await tester.pumpAndSettle();
    expect(storage.clearCalls, 1);
    expect(audio.stopCalls, 1);
    expect(playback.playbackTitle, isNull);
    expect(playback.title, 'Doc');
    expect(playback.active?.state, 'idle');
    expect(find.text('0 B'), findsOneWidget);
    expect(tester.widget<OutlinedButton>(clear).onPressed, isNull);

    await playback.playDocument();
    expect(synthesis.calls, ['Một đoạn.', 'Một đoạn.']);
  });
}
