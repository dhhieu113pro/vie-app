import 'dart:async';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:vie_app/screens/player_screen.dart';
import 'package:vie_app/services/app_preferences.dart';
import 'package:vie_app/services/night_reading.dart';
import 'package:vie_app/services/playback.dart';
import 'package:vie_app/theme/app_theme.dart';
import 'package:vie_app/widgets/night_reading.dart';

import 'support/fakes.dart';

void main() {
  const scheduled = NightReadingSettings(mode: NightReadingMode.scheduled);
  DateTime at(int day, int hour, [int minute = 0]) =>
      DateTime(2026, 12, day, hour, minute);

  test('custom window crosses midnight and excludes the end minute', () {
    bool active(DateTime time) => scheduled.activeAt(time, systemDark: false);
    expect(active(at(8, 20, 59)), isFalse);
    expect(active(at(8, 21)), isTrue);
    expect(active(at(9, 0)), isTrue);
    expect(active(at(9, 5, 59)), isTrue);
    expect(active(at(9, 6)), isFalse);
    expect(scheduled.nextChangeAfter(at(8, 21)), at(9, 6));
    final daytime = scheduled.copyWith(startMinute: 600, endMinute: 720);
    expect(daytime.activeAt(at(8, 11), systemDark: true), isTrue);
    expect(daytime.activeAt(at(8, 12), systemDark: true), isFalse);
    final same = scheduled.copyWith(startMinute: scheduled.endMinute);
    expect(same.activeAt(at(8, 12), systemDark: true), isFalse);
  });

  test('scheduled override expires even if both boundaries elapsed', () {
    var now = at(8, 22);
    final controller = NightReadingController(
      settings: scheduled,
      systemDark: false,
      clock: () => now,
      automatic: false,
    );
    addTearDown(controller.dispose);
    controller.toggle();
    expect(controller.settings, scheduled);
    expect(controller.active, isFalse);
    now = at(9, 5, 59);
    controller.refresh();
    expect(controller.active, isFalse);
    now = at(9, 22);
    controller.refresh();
    expect(controller.active, isTrue);
  });

  test('system follows OS brightness until its next change; manual is independent', () {
    final controller = NightReadingController(
      settings: const NightReadingSettings(mode: NightReadingMode.system),
      systemDark: false,
      automatic: false,
    );
    addTearDown(controller.dispose);
    expect(controller.active, isFalse);
    controller.refresh(systemDark: true);
    expect(controller.active, isTrue);
    controller.toggle();
    expect(controller.active, isFalse);
    controller.refresh(systemDark: true);
    expect(controller.active, isFalse);
    controller.refresh(systemDark: false);
    controller.refresh(systemDark: true);
    expect(controller.active, isTrue);
    controller.setSettings(const NightReadingSettings());
    controller.toggle();
    controller.refresh(systemDark: false);
    expect(controller.settings.mode, NightReadingMode.on);
    expect(controller.active, isTrue);
  });

  test('preferences preserve the schedule without changing the app theme', () async {
    final dir = await Directory.systemTemp.createTemp('vie-night-test');
    addTearDown(() => dir.delete(recursive: true));
    final file = File('${dir.path}/preferences.json');
    await file.writeAsString('{"theme":"light","language":"en"}');
    final prefs = await AppPreferences.load(file);
    expect(prefs.nightReading.mode, NightReadingMode.off);
    final setting = scheduled.copyWith(startMinute: 22 * 60 + 15);
    await prefs.save(prefs.locale, prefs.theme, prefs.speed,
        prefs.paragraphPauseSeconds, nightReading: setting);
    final restored = await AppPreferences.load(file);
    expect(restored.nightReading, setting);
    expect(restored.theme, ThemeMode.light);
  });

  test('page colour and text size survive a restart', () async {
    final dir = await Directory.systemTemp.createTemp('vie-page-test');
    addTearDown(() => dir.delete(recursive: true));
    final file = File('${dir.path}/preferences.json');
    final prefs = await AppPreferences.load(file);
    await prefs.save(prefs.locale, prefs.theme, prefs.speed,
        prefs.paragraphPauseSeconds,
        nightReading: scheduled.copyWith(page: ReadingPage.white, textSize: 21));
    final restored = (await AppPreferences.load(file)).nightReading;
    expect((restored.page, restored.textSize), (ReadingPage.white, 21));
    await file.writeAsString('{"nightReading":{"page":"pink","textSize":900}}');
    final damaged = (await AppPreferences.load(file)).nightReading;
    expect((damaged.page, damaged.textSize), (null, 29));
  });

  test('changing the text size keeps a manual override of the schedule', () {
    final controller = NightReadingController(
      settings: const NightReadingSettings(mode: NightReadingMode.system),
      systemDark: true,
      automatic: false,
    );
    addTearDown(controller.dispose);
    controller.setPage(ReadingPage.paper);
    expect(controller.active, isFalse);
    controller.setTextSize(23);
    expect(controller.active, isFalse);
    expect(controller.settings.mode, NightReadingMode.system);
  });

  testWidgets('page colour and text size change the whole player', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final controller = NightReadingController(
      settings: const NightReadingSettings(),
      systemDark: false,
    );
    final playback = PlaybackController(
      synthesis: FakeSynthesisClient(),
      audio: FakeAudioSink(),
      history: FakeHistoryStore(),
      actions: FakeAudioActions(),
    )..setDocument('Sample', 'The room is quiet.');
    addTearDown(playback.dispose);
    addTearDown(controller.dispose);
    await tester.pumpWidget(MaterialApp(
      theme: AppTheme.dark(),
      builder: (_, child) => NightReadingScope(
        controller: controller,
        locale: const Locale('en'),
        child: child!,
      ),
      home: PlayerScreen(locale: const Locale('en'), playback: playback),
    ));
    final sentence = find.text('The room is quiet.');
    ThemeData page() => Theme.of(tester.element(sentence));
    expect(page().brightness, Brightness.dark);

    await tester.tap(find.byKey(const Key('reading-display')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('reading-page-white')));
    await tester.pumpAndSettle();
    expect(page().scaffoldBackgroundColor, Colors.white);
    await tester.tap(find.byKey(const Key('reading-page-paper')));
    await tester.pumpAndSettle();
    expect(page().scaffoldBackgroundColor, AppTheme.light().scaffoldBackgroundColor);
    await tester.tap(find.byKey(const Key('reading-page-dark')));
    await tester.pumpAndSettle();
    expect(page().scaffoldBackgroundColor, NightReadingSurface.canvas);
    expect(controller.active, isTrue);

    final before = tester.widget<Text>(sentence).style!.fontSize!;
    await tester.drag(
      find.byKey(const Key('reading-text-size')),
      const Offset(80, 0),
    );
    await tester.pumpAndSettle();
    expect(tester.widget<Text>(sentence).style!.fontSize, greaterThan(before));
    expect(tester.takeException(), isNull);
  });

  testWidgets('moon stays on each route and changes only the reading surface', (tester) async {
    final controller = NightReadingController(
      settings: const NightReadingSettings(),
      systemDark: false,
    );
    final audio = FakeAudioSink();
    final playback = PlaybackController(
      synthesis: FakeSynthesisClient(),
      audio: audio,
      history: FakeHistoryStore(),
      actions: FakeAudioActions(),
    )..setDocument('Sample', 'The room is quiet.');
    addTearDown(playback.dispose);
    addTearDown(controller.dispose);
    final navigator = GlobalKey<NavigatorState>();
    await tester.pumpWidget(MaterialApp(
      navigatorKey: navigator,
      theme: AppTheme.light(),
      builder: (_, child) => NightReadingScope(
        controller: controller,
        locale: const Locale('en'),
        child: child!,
      ),
      home: Scaffold(
        appBar: AppBar(actions: const [NightReadingButton()]),
        body: const Text('Home view'),
      ),
    ));
    final button = find.byKey(const Key('night-reading-toggle'));
    expect(button, findsOneWidget);
    unawaited(navigator.currentState!.push<void>(
      MaterialPageRoute<void>(builder: (_) => PlayerScreen(
        locale: const Locale('en'),
        playback: playback,
      )),
    ));
    await tester.pumpAndSettle();
    await playback.playDocument();
    await tester.pumpAndSettle();
    expect(playback.isPlaying, isTrue);
    final sentence = find.text('The room is quiet.');
    final editRoute = tester.element(find.byType(PlayerScreen));
    final originalPart = playback.documentPart;
    final originalText = playback.text;
    final played = List<String>.of(audio.played);
    final pauseCalls = audio.pauseCalls;
    final stopCalls = audio.stopCalls;
    expect(Theme.of(tester.element(sentence)).brightness, Brightness.light);
    await tester.tap(button);
    await tester.pumpAndSettle();
    expect(Theme.of(tester.element(sentence)).colorScheme.surface, NightReadingSurface.canvas);
    expect(Theme.of(editRoute).brightness, Brightness.light);
    expect(playback.documentPart, originalPart);
    expect(playback.text, originalText);
    expect(playback.isPlaying, isTrue);
    expect(audio.played, played);
    expect(audio.pauseCalls, pauseCalls);
    expect(audio.stopCalls, stopCalls);
    navigator.currentState!.pop();
    await tester.pumpAndSettle();
    expect(find.text('Home view'), findsOneWidget);
    expect(Theme.of(tester.element(find.text('Home view'))).brightness, Brightness.light);
    expect(button, findsOneWidget);
  });
}

