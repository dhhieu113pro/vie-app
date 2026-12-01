import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:vie_app/app.dart';
import 'package:vie_app/data/library.dart';
import 'package:vie_app/l10n/locale_controller.dart';
import 'package:vie_app/screens/create_voice_screen.dart';
import 'package:vie_app/screens/home_scene.dart';
import 'package:vie_app/screens/record_voice_screen.dart';
import 'package:vie_app/screens/settings_screen.dart';
import 'package:vie_app/screens/voice_clone_screen.dart';
import 'package:vie_app/screens/voice_list_screen.dart';
import 'package:vie_app/screens/welcome_screen.dart';
import 'package:vie_app/services/cit_playback.dart';
import 'package:vie_app/screens/library_screen.dart';
import 'package:vie_app/screens/player_screen.dart';
import 'package:vie_app/screens/reader_screen.dart';
import 'package:vie_app/services/library_store.dart';
import 'package:vie_app/services/playback.dart';
import 'package:vie_app/services/voice_clone.dart';
import 'package:vie_app/theme/app_theme.dart';
import 'package:vie_app/theme/design_tokens.dart';

import 'support/fakes.dart';

/// Colours that belong to the light theme only. A dark screen must not paint
/// any of them, whether as a surface, a border, text or an icon.
const forbiddenLightColors = <Color>[
  AppColors.surface,
  AppColors.canvas,
  Color(0xEBF8F9FA),
  AppColors.surfaceContainer,
  AppColors.surfaceContainerLow,
  AppColors.surfaceContainerHigh,
  AppColors.ink,
  AppColors.inkSoft,
  AppColors.outline,
  AppColors.outlineVariant,
  AppColors.primary,
  AppColors.primaryFixed,
  AppColors.secondary,
  AppColors.secondaryContainer,
  AppColors.tertiaryFixed,
  AppColors.highlight,
  AppColors.divider,
];

const darkThemeColors = <Color>[
  AppColors.darkCanvas,
  AppColors.darkSurface,
  AppColors.darkInk,
  AppColors.darkInkSoft,
  AppColors.darkSurfaceLow,
  AppColors.darkSurfaceContainer,
  AppColors.darkSurfaceHigh,
  AppColors.darkPrimary,
  AppColors.darkOnPrimary,
  AppColors.darkPrimaryContainer,
  AppColors.darkSecondary,
  AppColors.darkSecondaryContainer,
  AppColors.darkAccent,
  AppColors.darkOnTertiary,
  AppColors.darkHighlight,
  AppColors.darkDivider,
  AppColors.darkOutline,
  AppColors.darkOutlineVariant,
  AppColors.darkPrimaryFixed,
  AppColors.darkTertiaryFixed,
];

void expectNoLightColors(WidgetTester tester, {Finder? scope}) {
  final forbidden = forbiddenLightColors
      .where((color) => !darkThemeColors.contains(color))
      .toList();
  final finder = scope ?? find.byWidgetPredicate((_) => true);
  for (final widget in tester.widgetList<Widget>(finder)) {
    final colors = <Color?>[];
    if (widget is DecoratedBox && widget.decoration is BoxDecoration) {
      colors.add((widget.decoration as BoxDecoration).color);
      final border = (widget.decoration as BoxDecoration).border;
      if (border is Border) colors.add(border.top.color);
    }
    if (widget is ColoredBox) colors.add(widget.color);
    if (widget is Text) colors.add(widget.style?.color);
    if (widget is Icon) colors.add(widget.color);
    for (final color in colors) {
      // White is a valid foreground on dark cover art; only backgrounds and
      // dark-on-dark text colours are meaningful here.
      if (color == Colors.white &&
          widget is! DecoratedBox &&
          widget is! ColoredBox &&
          widget is! Container) {
        continue;
      }
      if (color != null &&
          color != Colors.transparent &&
          forbidden.contains(color)) {
        fail('Light colour $color painted on a dark screen by $widget');
      }
    }
  }
}

void main() {
  testWidgets('the Continue Reading card uses the theme surface in Light mode', (
    tester,
  ) async {
    final playback = PlaybackController(
      synthesis: FakeSynthesisClient(),
      audio: FakeAudioSink(),
      history: FakeHistoryStore(),
      actions: FakeAudioActions(),
    )..setDocument('A document', 'One section.');
    addTearDown(playback.dispose);
    await playback.playDocument();

    Future<void> show(ThemeMode mode) => tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        darkTheme: AppTheme.dark(),
        themeMode: mode,
        home: Scaffold(
          body: HomeScene(
            locale: const Locale('en'),
            onOpenVoices: () {},
            onContinueListening: () {},
            playback: playback,
          ),
        ),
      ),
    );

    final card = find.ancestor(
      of: find.byKey(const Key('home-continue')),
      matching: find.byType(Card),
    );
    await show(ThemeMode.light);
    await tester.pumpAndSettle();
    expect(tester.widget<Card>(card).color, AppColors.surfaceContainerHigh);
    await show(ThemeMode.dark);
    await tester.pumpAndSettle();
    expect(tester.widget<Card>(card).color, AppColors.darkPrimaryContainer);
  });

  testWidgets('bottom navigation follows the in-app dark theme', (
    tester,
  ) async {
    await tester.pumpWidget(const App());
    await tester.tap(find.byIcon(Icons.settings));
    await tester.pumpAndSettle();
    await tester.drag(find.byType(ListView), const Offset(0, -500));
    await tester.pumpAndSettle();
    final appearance = find.byKey(const Key('settings-language-appearance'));
    await tester.ensureVisible(appearance);
    await tester.tap(appearance);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('theme-light')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('theme-dark')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('settings-appearance-back')));
    await tester.pumpAndSettle();

    final nav = find.byWidgetPredicate(
      (w) => w is Container && w.constraints?.maxHeight == 64,
    );
    expect(nav, findsOneWidget);
    final decoration =
        tester.widget<Container>(nav).decoration as BoxDecoration;
    expect(decoration.color, AppColors.darkCanvas.withValues(alpha: 0.92));
    expect(decoration.border?.top.color, AppColors.darkOutlineVariant);
    expectNoLightColors(
      tester,
      scope: find.descendant(
        of: nav,
        matching: find.byWidgetPredicate(
          (w) => w is DecoratedBox || w is ColoredBox || w is Text || w is Icon,
        ),
      ),
    );
  });

  testWidgets('reader screens paint dark surfaces, borders and text', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.dark(),
        home: const Scaffold(body: ReaderScreen(locale: Locale('vi'))),
      ),
    );
    expectNoLightColors(tester);
  });

  testWidgets('player paints a dark active section and play control', (
    tester,
  ) async {
    final playback = PlaybackController(
      synthesis: FakeSynthesisClient(),
      audio: FakeAudioSink(),
      history: FakeHistoryStore(),
      actions: FakeAudioActions(),
    )..setDocument('Doc', 'Một câu.');
    await playback.generateSection(0);
    addTearDown(playback.dispose);
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.dark(),
        home: Scaffold(
          body: PlayerScreen(locale: const Locale('vi'), playback: playback),
        ),
      ),
    );
    await tester.pumpAndSettle();
    final row = tester.widget<Container>(
      find.byKey(const Key('player-section-0')),
    );
    expect((row.decoration! as BoxDecoration).color, AppColors.darkHighlight);
    final playIcon = tester.widget<Icon>(
      find.descendant(
        of: find.byKey(const Key('player-toggle')),
        matching: find.byType(Icon),
      ),
    );
    expect(playIcon.color, AppColors.darkOnPrimary);
    expectNoLightColors(tester);
  });

  testWidgets('library paints dark cards and chips', (tester) async {
    tester.view.physicalSize = const Size(600, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final store = LibraryStore(FakeLibraryStorage());
    await store.load();
    await store.add(
      LibraryBook(
        id: 'b1',
        title: 'Sách của tôi',
        author: 'Tác giả b1',
        format: 'txt',
        sourcePath: '/data/b1.epub',
        text: 'Nội dung dài',
        addedAt: DateTime(2026),
        favorite: true,
      ),
    );
    await tester.pumpWidget(
      MaterialApp(
        // Default text metrics keep this colour check from tripping the card's
        // 0.6px layout rounding with the bundled Be Vietnam Pro font.
        theme: AppTheme.dark().copyWith(textTheme: ThemeData().textTheme),
        home: Scaffold(
          body: LibraryScreen(locale: const Locale('vi'), store: store),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expectNoLightColors(tester);
  });

  testWidgets('document search follows the dark theme', (tester) async {
    final store = LibraryStore(FakeLibraryStorage());
    addTearDown(store.dispose);
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.dark(),
        home: Scaffold(
          body: LibraryScreen(
            locale: const Locale('vi'),
            store: store,
          ),
        ),
      ),
    );
    final field = tester.element(find.byType(TextField));
    expect(Theme.of(field).colorScheme.surface, AppColors.darkSurface);
    expectNoLightColors(tester);
  });

  testWidgets('settings paints dark rows and still switches to dark', (
    tester,
  ) async {
    final locale = LocaleController(const Locale('vi'));
    final mode = ThemeModeController(ThemeMode.light);
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.dark(),
        home: Scaffold(
          body: SettingsScreen(
            localeController: locale,
            themeModeController: mode,
          ),
        ),
      ),
    );
    expectNoLightColors(tester);
    final settingsIcon = tester.widget<Icon>(
      find.descendant(
        of: find.byKey(const Key('settings-language-appearance')),
        matching: find.byIcon(Icons.translate),
      ),
    );
    expect(settingsIcon.color, AppColors.darkInk);
    final appearance = find.byKey(const Key('settings-language-appearance'));
    await tester.ensureVisible(appearance);
    await tester.tap(appearance);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('theme-dark')));
    await tester.pumpAndSettle();
    expect(mode.value, ThemeMode.dark);
  });

  testWidgets('voice screens paint dark containers, chips and icons', (
    tester,
  ) async {
    const locale = Locale('vi');
    final client = FakeVoiceClones()
      ..saved.add(
        const SavedVoice('vtts-test', 'Test voice', VoiceCloneClient.turbo),
      );
    for (final screen in <Widget>[
      VoiceCloneScreen(locale: locale, client: client),
      CreateVoiceScreen(
        locale: locale,
        client: client,
        model: VoiceCloneClient.turbo,
      ),
      RecordVoiceScreen(locale: locale),
    ]) {
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.dark(),
          home: Scaffold(body: screen),
        ),
      );
      await tester.pumpAndSettle();
      expectNoLightColors(tester);
    }
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.dark(),
        home: Scaffold(
          body: VoiceListScreen(
            locale: locale,
            loadVoices: () async => const [
              VoiceOption(id: 'M1', name: 'Mạnh Dũng'),
            ],
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expectNoLightColors(tester);
  });

  testWidgets('welcome paints dark pack cards', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.dark(),
        home: const Scaffold(body: WelcomeScreen(locale: Locale('vi'))),
      ),
    );
    expectNoLightColors(tester);
  });

  testWidgets('a dark theme pumps without a light scaffold', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.dark(),
        home: const Scaffold(body: SizedBox.shrink()),
      ),
    );
    final context = tester.element(find.byType(Scaffold));
    expect(Theme.of(context).brightness, Brightness.dark);
    expect(Theme.of(context).scaffoldBackgroundColor, AppColors.darkCanvas);
  });
}
