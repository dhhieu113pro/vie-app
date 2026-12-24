import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vie_app/app.dart';
import 'package:vie_app/l10n/locale_controller.dart';
import 'package:vie_app/screens/settings_screen.dart';
import 'package:vie_app/services/app_preferences.dart';
import 'package:vie_app/services/cit_playback.dart';
import 'package:vie_app/services/playback.dart';
import 'package:vie_app/services/playback_buffer.dart';
import 'package:vie_app/theme/app_theme.dart';

import 'support/fakes.dart';

Widget _wrap(Widget child) => MaterialApp(home: Scaffold(body: child));

void main() {
  testWidgets('language and appearance open one level below Settings', (
    tester,
  ) async {
    final l = LocaleController(const Locale('vi'));
    final t = ThemeModeController(ThemeMode.light);
    await tester.pumpWidget(
      _wrap(SettingsScreen(localeController: l, themeModeController: t)),
    );
    expect(find.byKey(const Key('lang-en')), findsNothing);
    expect(find.byKey(const Key('theme-light')), findsNothing);
    expect(find.text('Tiếng Việt · Sáng'), findsOneWidget);
    final row = find.byKey(const Key('settings-language-appearance'));
    await tester.ensureVisible(row);
    await tester.tap(row);
    await tester.pumpAndSettle();

    expect(find.text('Ngôn ngữ'), findsOneWidget);
    expect(find.text('Giao diện'), findsOneWidget);
    expect(find.byIcon(Icons.check), findsNWidgets(2));
    await tester.tap(find.byKey(const Key('lang-en')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('theme-dark')));
    await tester.pumpAndSettle();
    expect(l.value.languageCode, 'en');
    expect(t.value, ThemeMode.dark);
    await tester.tap(find.byKey(const Key('settings-appearance-back')));
    await tester.pumpAndSettle();
    expect(find.text('English · Dark'), findsOneWidget);
  });

  testWidgets('Settings opens the privacy policy and credits before the license list', (
    tester,
  ) async {
    final locale = LocaleController(const Locale('en'));
    final theme = ThemeModeController(ThemeMode.light);
    addTearDown(locale.dispose);
    addTearDown(theme.dispose);
    await tester.pumpWidget(
      _wrap(SettingsScreen(localeController: locale, themeModeController: theme)),
    );
    final privacy = find.byKey(const Key('settings-privacy-policy'));
    await tester.ensureVisible(privacy);
    await tester.tap(privacy);
    await tester.pumpAndSettle();
    expect(find.text('Privacy policy'), findsOneWidget);
    expect(find.text('Offline reading'), findsOneWidget);
    final catalog = find.byKey(const Key('privacy-engine-catalog'));
    await tester.scrollUntilVisible(catalog, 200);
    expect(find.text('https://termux.io.vn/tts-engine/v1.json'), findsOneWidget);
    expect(find.textContaining('Community'), findsNothing);
    Navigator.of(tester.element(find.text('Privacy policy'))).pop();
    await tester.pumpAndSettle();

    final credits = find.byKey(const Key('settings-open-source-credits'));
    await tester.ensureVisible(credits);
    await tester.tap(credits);
    await tester.pumpAndSettle();
    expect(find.textContaining('Kokoro by hexgrad'), findsOneWidget);
    expect(find.text('Vie third-party notices'), findsOneWidget);
    expect(find.byType(LicensePage), findsNothing);

    await tester.tap(find.text('Software licenses'));
    await tester.pumpAndSettle();
    expect(find.byType(LicensePage), findsOneWidget);
    await tester.pageBack();
    await tester.pumpAndSettle();
    await tester.pageBack();
    await tester.pumpAndSettle();

    locale.setLocale(const Locale('vi'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(privacy);
    await tester.tap(privacy);
    await tester.pumpAndSettle();
    expect(find.text('Chính sách quyền riêng tư'), findsOneWidget);
    expect(find.text('Đọc ngoại tuyến'), findsOneWidget);
    await tester.scrollUntilVisible(catalog, 200);
    expect(find.text('Danh mục tệp bộ đọc'), findsOneWidget);
  });

  testWidgets('settings shows grouped navigation rows', (tester) async {
    final l = LocaleController(const Locale('vi'));
    final t = ThemeModeController(ThemeMode.light);
    await tester.pumpWidget(
      _wrap(SettingsScreen(
        localeController: l,
        themeModeController: t,
        onOpenEngines: () {},
      )),
    );
    expect(find.text('Cài đặt'), findsOneWidget);
    expect(find.text('Giọng đọc & Trình đọc'), findsOneWidget);
    expect(find.text('Danh sách giọng đọc'), findsNothing);
    expect(find.text('Ngôn ngữ & giao diện'), findsOneWidget);
    expect(find.text('vTTS Premium'), findsNothing);
    expect(find.text('vTTS Reader v2.4.0'), findsNothing);
  });

  testWidgets('Settings sorts the displayed titles in English and Vietnamese', (
    tester,
  ) async {
    final locale = LocaleController(const Locale('en'));
    final theme = ThemeModeController(ThemeMode.light);
    addTearDown(locale.dispose);
    addTearDown(theme.dispose);
    await tester.pumpWidget(_wrap(SettingsScreen(
      localeController: locale,
      themeModeController: theme,
    )));
    void expectOrder(List<String> titles) {
      final positions = titles.map((title) => tester.getTopLeft(find.text(title)).dy);
      expect(positions, orderedEquals(positions.toList()..sort()));
    }

    expectOrder([
      'Appearance & language',
      'Open source credits',
      'Permissions & Notifications',
      'Privacy policy',
      'Welcome',
    ]);
    locale.setLocale(const Locale('vi'));
    await tester.pumpAndSettle();
    expectOrder([
      'Chào mừng',
      'Chính sách quyền riêng tư',
      'Ghi công mã nguồn mở',
      'Ngôn ngữ & giao diện',
      'Quyền và thông báo',
    ]);
  });

  testWidgets(
    'Settings defaults paragraph pauses to 1 second and can change them',
    (tester) async {
      final playback = PlaybackController(
        synthesis: FakeSynthesisClient(),
        audio: FakeAudioSink(),
        history: FakeHistoryStore(),
        actions: FakeAudioActions(),
      );
      addTearDown(playback.dispose);
      await tester.pumpWidget(
        _wrap(
          SettingsScreen(
            localeController: LocaleController(const Locale('en')),
            themeModeController: ThemeModeController(ThemeMode.light),
            playback: playback,
          ),
        ),
      );
      expect(find.byKey(const Key('settings-reading-speed')), findsNothing);
      expect(find.text('Pause between paragraphs'), findsOneWidget);
      final pause = find.byKey(const Key('settings-paragraph-pause'));
      expect(tester.widget<DropdownButton<int>>(pause).value, 1);
      await tester.tap(pause);
      await tester.pumpAndSettle();
      await tester.tap(find.text('5 s').last);
      await tester.pumpAndSettle();
      expect(playback.paragraphPauseSeconds, 5);
      expect(tester.widget<DropdownButton<int>>(pause).value, 5);
    },
  );

  test(
    'language, theme, speed and pause survive reloading preferences',
    () async {
      final directory = await Directory.systemTemp.createTemp(
        'vtts-preferences',
      );
      addTearDown(() => directory.delete(recursive: true));
      final file = File('${directory.path}/preferences.json');
      final settings = await AppPreferences.load(file);
      expect(settings.paragraphPauseSeconds, 1);
      await settings.save(const Locale('en'), ThemeMode.dark, 1.5, 0);
      final restored = await AppPreferences.load(file);
      expect(restored.locale.languageCode, 'en');
      expect(restored.theme, ThemeMode.dark);
      expect(restored.speed, 1.5);
      expect(restored.paragraphPauseSeconds, 0);
    },
  );

  testWidgets('engine list hides Nano and activates Kokoro', (tester) async {
    var current = ReaderEngine.vieneu;
    final playback = PlaybackController(
      synthesis: FakeSynthesisClient(),
      audio: FakeAudioSink(),
      history: FakeHistoryStore(),
      actions: FakeAudioActions(),
      readerEngine: current,
      loadReaderEngine: (engine) async {
        current = engine;
      },
    );
    addTearDown(playback.dispose);
    await tester.pumpWidget(
      App(
        playback: playback,
        loadEngines: () async => EngineCatalog(current.modelId, const [
          EngineOption(ReaderEngine.vieneu, installed: true),
          EngineOption(ReaderEngine.nano, installed: true),
          EngineOption(ReaderEngine.kokoro, installed: true),
          EngineOption(ReaderEngine.supertonic, installed: false),
        ]),
      ),
    );
    await tester.tap(find.text('Cài đặt'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('settings-engines')));
    await tester.pumpAndSettle();

    final turbo = find.byKey(const Key('settings-engine-vieneu-turbo'));
    final kokoro = find.byKey(const Key('settings-engine-kokoro'));
    expect(find.byKey(const Key('settings-engine-vieneu-nano')), findsNothing);
    expect(tester.widget<ListTile>(turbo).selected, isTrue);
    expect(find.textContaining('Có thể tải xuống'), findsOneWidget);
    await tester.tap(kokoro);
    await tester.pumpAndSettle();
    expect(playback.readerEngine, ReaderEngine.kokoro);
    expect(tester.widget<ListTile>(kokoro).selected, isTrue);
    expect(tester.widget<ListTile>(turbo).selected, isFalse);
    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(
      find.descendant(
        of: find.byKey(const Key('settings-engines')),
        matching: find.text('Kokoro'),
      ),
      findsOneWidget,
    );
  });

  testWidgets('buffer setting defaults to four and persists changes', (
    tester,
  ) async {
    final root = Directory.systemTemp.createTempSync('vieneu-buffer-');
    addTearDown(() => root.deleteSync(recursive: true));
    final file = File('${root.path}/buffer.txt');
    final preference = PlaybackBuffer(file: file);
    addTearDown(preference.dispose);
    final playback = PlaybackController(
      synthesis: FakeSynthesisClient(),
      audio: FakeAudioSink(),
      history: FakeHistoryStore(),
      actions: FakeAudioActions(),
      turboVoices: true,
      bufferSettings: preference,
    );
    addTearDown(playback.dispose);
    await tester.pumpWidget(App(playback: playback));
    await tester.tap(find.text('Cài đặt'));
    await tester.pumpAndSettle();

    final dropdown = find.byKey(const Key('settings-playback-buffer'));
    await tester.ensureVisible(dropdown);
    await tester.pumpAndSettle();
    expect(tester.widget<DropdownButton<int>>(dropdown).value, 4);
    await tester.tap(dropdown);
    await tester.pumpAndSettle();
    await tester.tap(find.text('6').last);
    await tester.pumpAndSettle();
    expect(tester.widget<DropdownButton<int>>(dropdown).value, 6);
    final reopened = PlaybackBuffer(file: file);
    expect(reopened.value, 6);
    reopened.dispose();
  });

  testWidgets('settings navigation rows invoke their callbacks', (
    tester,
  ) async {
    final opened = <String>[];
    await tester.pumpWidget(
      _wrap(
        SettingsScreen(
          localeController: LocaleController(const Locale('vi')),
          themeModeController: ThemeModeController(ThemeMode.light),
          onOpenEngines: () => opened.add('engines'),
          onOpenVoiceClone: () => opened.add('clone'),
          onOpenWelcome: () => opened.add('welcome'),
        ),
      ),
    );
    for (final key in [
      'settings-engines',
      'settings-voice-clone',
      'settings-welcome',
    ]) {
      await tester.ensureVisible(find.byKey(Key(key)));
      await tester.tap(find.byKey(Key(key)));
      await tester.pump();
    }
    expect(opened, ['engines', 'clone', 'welcome']);
  });

  testWidgets('language flip re-renders the shell labels end to end', (
    tester,
  ) async {
    await tester.pumpWidget(const App());
    expect(find.byKey(const ValueKey('Kệ sách')), findsOneWidget);
    await tester.tap(find.text('Cài đặt'));
    await tester.pumpAndSettle();
    final row = find.byKey(const Key('settings-language-appearance'));
    await tester.scrollUntilVisible(
      row,
      140,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pumpAndSettle();
    await tester.tap(row);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('lang-en')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('settings-appearance-back')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('Bookshelf')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('Bookshelf')), findsWidgets);
    expect(find.byKey(const ValueKey('Kệ sách')), findsNothing);
  });
}
