import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:vieneu_app/screens/engine_settings_screen.dart';
import 'package:vieneu_app/services/android_engine_download.dart';
import 'package:vieneu_app/services/cit_playback.dart';
import 'package:vieneu_app/services/model_download.dart';
import 'package:vieneu_app/services/playback.dart';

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
            readDownload: () async =>
                status.state == 'idle' ? null : (engine, status),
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

  test(
    'checking Settings progress keeps the completion notification',
    () async {
      const channel = MethodChannel('vieneu/engine-download');
      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      final methods = <String>[];
      messenger.setMockMethodCallHandler(channel, (call) async {
        methods.add(call.method);
        return call.arguments == 'kokoro'
            ? {'state': 'ready', 'percent': 100}
            : null;
      });
      addTearDown(() => messenger.setMockMethodCallHandler(channel, null));

      final download = await AndroidEngineDownloadClient.pendingStatus();
      expect(download?.$1, ReaderEngine.kokoro);
      expect(download?.$2.state, 'ready');
      expect(methods, ['status', 'status']);
    },
  );
}
