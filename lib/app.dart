import 'dart:async';

import 'package:flutter/foundation.dart'
    show TargetPlatform, defaultTargetPlatform;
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
import 'package:vie_app/services/online_catalog.dart';
import 'package:vie_app/services/playback.dart';
import 'package:vie_app/services/setup_store.dart';
import 'package:vie_app/services/voice_clone.dart';
import 'package:vie_app/theme/app_theme.dart';

/// Root widget: owns locale and theme controllers and configures MaterialApp.
class App extends StatefulWidget {
  const App({
    super.key,
    this.setupStore,
    this.initialSetupRequired,
    this.downloadClient,
    this.createDownloadClient,
    this.playback,
    this.libraryStore,
    this.loadVoices,
    this.voiceClones,
    this.loadEngines,
    this.storage,
    this.preferences,
    this.onlineCatalogClient,
  });

  final SetupStore? setupStore;
  final bool? initialSetupRequired;
  final ModelDownloadClient? downloadClient;
  final ModelDownloadClient Function(EnginePack)? createDownloadClient;
  final PlaybackController? playback;
  final LibraryStore? libraryStore;
  final VoiceLoader? loadVoices;
  final VoiceCloneClient? voiceClones;
  final Future<EngineCatalog> Function()? loadEngines;
  final AppStorage? storage;
  final AppPreferences? preferences;
  final OnlineCatalogClient? onlineCatalogClient;

  @override
  State<App> createState() => _AppState();
}

class _AppState extends State<App> {
  static const _screenChannel = MethodChannel('vie/reading-screen');
  late final LocaleController _locale;
  late final ThemeModeController _themeMode;
  AppLifecycleListener? _screenLifecycle;
  bool _screenAwake = false;

  @override
  void initState() {
    super.initState();
    _locale = LocaleController(widget.preferences?.locale ?? const Locale('vi'))
      ..addListener(_savePreferences);
    _themeMode = ThemeModeController(
      widget.preferences?.theme ?? AppTheme.defaultMode,
    )..addListener(_savePreferences);
    if (defaultTargetPlatform == TargetPlatform.iOS) {
      _screenLifecycle = AppLifecycleListener(
        onStateChange: (_) => _updateScreenAwake(),
      );
    }
    widget.playback?.addListener(_playbackChanged);
    _updateScreenAwake();
  }

  @override
  void didUpdateWidget(covariant App oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.playback != widget.playback) {
      oldWidget.playback?.removeListener(_playbackChanged);
      widget.playback?.addListener(_playbackChanged);
      _updateScreenAwake();
    }
  }

  void _playbackChanged() {
    _savePreferences();
    _updateScreenAwake();
  }

  void _updateScreenAwake() {
    if (_screenLifecycle == null) return;
    _setScreenAwake(
      WidgetsBinding.instance.lifecycleState == AppLifecycleState.resumed &&
          widget.playback?.isPlaying == true,
    );
  }

  void _setScreenAwake(bool awake) {
    if (_screenAwake == awake) return;
    _screenAwake = awake;
    unawaited(_applyScreenAwake(awake));
  }

  Future<void> _applyScreenAwake(bool awake) async {
    try {
      await _screenChannel.invokeMethod<void>('setAwake', awake);
    } on PlatformException catch (error) {
      debugPrint('Could not change the reading screen idle timer: $error');
    } on MissingPluginException catch (error) {
      debugPrint('Reading screen channel unavailable: $error');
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
    );
  }

  @override
  void dispose() {
    widget.playback?.removeListener(_playbackChanged);
    _screenLifecycle?.dispose();
    _setScreenAwake(false);
    _locale.dispose();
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
            child: child!,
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
            libraryStore: widget.libraryStore,
            loadVoices: widget.loadVoices,
            voiceClones: widget.voiceClones,
            loadEngines: widget.loadEngines,
            storage: widget.storage,
            onlineCatalogClient: widget.onlineCatalogClient,
          ),
        );
      },
    );
  }
}
