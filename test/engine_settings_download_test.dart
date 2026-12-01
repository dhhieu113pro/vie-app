import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:vie_app/screens/engine_settings_screen.dart';
import 'package:vie_app/services/android_engine_download.dart';
import 'package:vie_app/services/cit_playback.dart';
import 'package:vie_app/services/model_download.dart';
import 'package:vie_app/services/playback.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets(
    'engine row updates progress and pauses or resumes the transfer',
    (tester) async {
      final semantics = tester.ensureSemantics();
      const engine = ReaderEngine.kokoro;
      var status = const DownloadStatus();
      final toggles = <bool>[];
      final row = find.byKey(const Key('settings-engine-kokoro'));
      await tester.pumpWidget(
        MaterialApp(
          home: EngineSettingsScreen(
            locale: const Locale('en'),
            load: () async => EngineCatalog(ReaderEngine.vieneu.modelId, [
              EngineOption(engine, installed: status.state == 'ready'),
            ]),
            activate: (_) async {},
            download: (_) async =>
                fail('Inline controls should stay on the list'),
            readDownloads: () async => {
              if (status.state != 'idle') engine: status,
            },
            toggleDownload: (pack, pause) async {
              expect(pack.engine, engine);
              toggles.add(pause);
              status = DownloadStatus(
                state: pause ? 'cancelled' : 'downloading',
                percent: status.percent,
              );
            },
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.textContaining('315.91 MB'), findsOneWidget);
      await tester.tap(find.byTooltip('Download model'));
      await tester.pumpAndSettle();

      status = const DownloadStatus(
        state: 'downloading',
        percent: 42,
        totalBytes: 326000000,
      );
      await tester.pump(const Duration(seconds: 1));
      await tester.pump();
      expect(find.text('Downloading engine · 42% · 326.00 MB'), findsOneWidget);
      final ring = tester.widget<CircularProgressIndicator>(
        find.descendant(
          of: row,
          matching: find.byType(CircularProgressIndicator),
        ),
      );
      expect(ring.value, 0.42);
      try {
        expect(find.bySemanticsLabel('Pause download'), findsOneWidget);
      } finally {
        semantics.dispose();
      }

      await tester.tap(find.byTooltip('Pause download'));
      await tester.pumpAndSettle();
      expect(find.text('Download paused · 42% · 315.91 MB'), findsOneWidget);
      await tester.tap(find.byTooltip('Resume download'));
      await tester.pumpAndSettle();
      expect(find.text('Downloading engine · 42% · 315.91 MB'), findsOneWidget);
      expect(toggles, [false, true, false]);

      status = const DownloadStatus(
        state: 'applying',
        phase: 'verifying',
        percent: 100,
      );
      await tester.pump(const Duration(seconds: 1));
      await tester.pump();
      expect(find.textContaining('100%'), findsOneWidget);
      expect(find.byTooltip('Pause download'), findsNothing);

      status = const DownloadStatus(state: 'ready', percent: 100);
      await tester.pump(const Duration(seconds: 1));
      await tester.pumpAndSettle();
      expect(find.text('Installed'), findsOneWidget);
      expect(find.byType(CircularProgressIndicator), findsNothing);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );

  testWidgets(
    'engine downloads progress independently and rows are alphabetical',
    (tester) async {
      const kokoro = ReaderEngine.kokoro;
      const turbo = ReaderEngine.vieneu;
      const supertonic = ReaderEngine.supertonic;
      final downloads = <ReaderEngine, DownloadStatus>{};
      final toggles = <(ReaderEngine, bool)>[];
      await tester.pumpWidget(
        MaterialApp(
          home: EngineSettingsScreen(
            locale: const Locale('en'),
            load: () async => EngineCatalog(null, [
              for (final engine in [turbo, kokoro, supertonic])
                EngineOption(
                  engine,
                  installed: downloads[engine]?.state == 'ready',
                ),
            ]),
            activate: (_) async {},
            download: (_) async =>
                fail('Tapping an available engine starts inline'),
            readDownloads: () async => Map.of(downloads),
            toggleDownload: (pack, pause) async {
              final engine = pack.engine;
              toggles.add((engine, pause));
              downloads[engine] = DownloadStatus(
                state: pause ? 'cancelled' : 'downloading',
                percent: engine == turbo ? 32 : 68,
              );
            },
          ),
        ),
      );
      await tester.pumpAndSettle();
      final kokoroRow = find.byKey(const Key('settings-engine-kokoro'));
      final turboRow = find.byKey(const Key('settings-engine-vieneu-turbo'));
      final supertonicRow = find.byKey(
        const Key('settings-engine-supertonic-3'),
      );
      expect(find.text('Recommended for Vietnamese'), findsOneWidget);
      expect(find.text('Recommended for English'), findsOneWidget);
      expect(find.text('Best for English. Also reads Vietnamese.'), findsOneWidget);
      expect(
        tester.getTopLeft(kokoroRow).dy,
        lessThan(tester.getTopLeft(supertonicRow).dy),
      );
      expect(
        tester.getTopLeft(supertonicRow).dy,
        lessThan(tester.getTopLeft(turboRow).dy),
      );
      await tester.tap(turboRow);
      await tester.pumpAndSettle();
      await tester.tap(kokoroRow);
      await tester.pumpAndSettle();
      expect(find.textContaining('Downloading engine · 32%'), findsOneWidget);
      expect(find.textContaining('Downloading engine · 68%'), findsOneWidget);
      final pauseTurbo = find.descendant(
        of: turboRow,
        matching: find.byTooltip('Pause download'),
      );
      await tester.tap(pauseTurbo);
      await tester.pumpAndSettle();
      expect(find.textContaining('Download paused · 32%'), findsOneWidget);
      expect(find.textContaining('Downloading engine · 68%'), findsOneWidget);

      downloads[kokoro] = const DownloadStatus(state: 'ready', percent: 100);
      await tester.pump(const Duration(seconds: 1));
      await tester.pumpAndSettle();
      expect(find.text('Installed'), findsOneWidget);
      expect(find.byTooltip('Resume download'), findsOneWidget);
      expect(toggles, [(turbo, false), (kokoro, false), (turbo, true)]);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );

  test(
    'Settings reads every active download without acknowledging completion',
    () async {
      const channel = MethodChannel('vieneu/engine-download');
      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      final methods = <String>[];
      messenger.setMockMethodCallHandler(channel, (call) async {
        methods.add(call.method);
        return switch (call.arguments) {
          'kokoro' => {'state': 'ready', 'percent': 100},
          'supertonic-3' => {'state': 'downloading', 'percent': 35},
          _ => null,
        };
      });
      addTearDown(() => messenger.setMockMethodCallHandler(channel, null));

      final downloads = await AndroidEngineDownloadClient.downloadStatuses();
      expect(downloads.keys, [ReaderEngine.kokoro, ReaderEngine.supertonic]);
      expect(downloads[ReaderEngine.kokoro]?.state, 'ready');
      expect(downloads[ReaderEngine.supertonic]?.percent, 35);
      expect(methods, ['status', 'status', 'status']);
    },
  );
}
