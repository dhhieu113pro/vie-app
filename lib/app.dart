import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:vie_app/app_brand.dart';
import 'package:vie_app/app_shell.dart';
import 'package:vie_app/l10n/locale_controller.dart';
import 'package:vie_app/services/app_storage.dart';
import 'package:vie_app/services/app_preferences.dart';
import 'package:vie_app/services/cit_playback.dart';
import 'package:vie_app/services/engine_packs.dart';
import 'package:vie_app/services/library_store.dart';
import 'package:vie_app/services/model_download.dart';
import 'package:vie_app/services/night_reading.dart';
import 'package:vie_app/services/online_catalog.dart';
import 'package:vie_app/services/comics.dart';
import 'package:vie_app/services/playback.dart';
import 'package:vie_app/services/playback_notification_launch.dart';
import 'package:vie_app/services/setup_store.dart';
import 'package:vie_app/services/voice_clone.dart';
import 'package:vie_app/theme/app_theme.dart';
import 'package:vie_app/widgets/night_reading.dart';

/// Root widget: owns locale and theme controllers and configures MaterialApp.
class App extends StatefulWidget {
  const App({
    super.key,
    this.setupStore,
    this.initialSetupRequired,
    this.downloadClient,
    this.createDownloadClient,
    this.playback,
    this.playbackNotificationLaunch,
    this.libraryStore,
    this.loadVoices,
    this.voiceClones,
    this.loadEngines,
    this.storage,
    this.preferences,
    this.onlineCatalogClient,
    this.comicsClient,
  });

  final SetupStore? setupStore;
  final bool? initialSetupRequired;
  final ModelDownloadClient? downloadClient;
  final ModelDownloadClient Function(EnginePack)? createDownloadClient;
  final PlaybackController? playback;
  final PlaybackNotificationLaunch? playbackNotificationLaunch;
  final LibraryStore? libraryStore;
  final VoiceLoader? loadVoices;
  final VoiceCloneClient? voiceClones;
  final Future<EngineCatalog> Function()? loadEngines;
  final AppStorage? storage;
  final AppPreferences? preferences;
  final OnlineCatalogClient? onlineCatalogClient;
  final ComicsClient? comicsClient;

  @override
  State<App> createState() => _AppState();
}

class _AppState extends State<App> with WidgetsBindingObserver {
  late final LocaleController _locale;
  late final ThemeModeController _themeMode;
  late final NightReadingController _nightReading;

  @override
  void initState() {
    super.initState();
    _locale = LocaleController(widget.preferences?.locale ?? const Locale('vi'))
      ..addListener(_savePreferences);
    _themeMode = ThemeModeController(
      widget.preferences?.theme ?? AppTheme.defaultMode,
    )..addListener(_savePreferences);
    _nightReading = NightReadingController(
      settings: widget.preferences?.nightReading ?? const NightReadingSettings(),
      systemDark: _systemDark,
    )..addListener(_savePreferences);
    WidgetsBinding.instance.addObserver(this);
    widget.playback?.addListener(_savePreferences);
  }

  bool get _systemDark =>
      WidgetsBinding.instance.platformDispatcher.platformBrightness ==
      Brightness.dark;

  @override
  void didChangePlatformBrightness() =>
      _nightReading.refresh(systemDark: _systemDark);

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _nightReading.refresh(systemDark: _systemDark);
    }
  }

  @override
  void didUpdateWidget(covariant App oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.playback != widget.playback) {
      oldWidget.playback?.removeListener(_savePreferences);
      widget.playback?.addListener(_savePreferences);
    }
  }

  void _savePreferences() {
    final playback = widget.playback;
    widget.preferences?.save(
      _locale.value,
      _themeMode.value,
      playback?.speed ?? 1.0,
      playback?.paragraphPauseSeconds ??
          PlaybackController.defaultParagraphPauseSeconds,
      nightReading: _nightReading.settings,
    );
  }

  @override
  void dispose() {
    widget.playback?.removeListener(_savePreferences);
    _locale.dispose();
    WidgetsBinding.instance.removeObserver(this);
    _nightReading.dispose();
    _themeMode.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Listenable.merge([_locale, _themeMode]),
      builder: (context, _) {
        final locale = _locale.value;
        return MaterialApp(
          debugShowCheckedModeBanner: false,
          locale: locale,
          title: appTitle,
          builder: (context, child) => AnnotatedRegion<SystemUiOverlayStyle>(
            value: AppTheme.systemBars(Theme.of(context).brightness),
            child: NightReadingScope(
              controller: _nightReading,
              locale: locale,
              child: child!,
            ),
          ),
          theme: AppTheme.light(),
          darkTheme: AppTheme.dark(),
          themeMode: _themeMode.value,
          home: AppShell(
            localeController: _locale,
            themeModeController: _themeMode,
            setupStore: widget.setupStore,
            initialSetupRequired: widget.initialSetupRequired,
            downloadClient: widget.downloadClient,
            createDownloadClient: widget.createDownloadClient,
            playback: widget.playback,
            playbackNotificationLaunch: widget.playbackNotificationLaunch,
            libraryStore: widget.libraryStore,
            loadVoices: widget.loadVoices,
            voiceClones: widget.voiceClones,
            loadEngines: widget.loadEngines,
            storage: widget.storage,
            onlineCatalogClient: widget.onlineCatalogClient,
            comicsClient: widget.comicsClient,
          ),
        );
      },
    );
  }
}
