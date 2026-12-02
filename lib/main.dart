import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui show AppLifecycleState;

import 'package:audio_service/audio_service.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';
import 'package:vie_app/app.dart';
import 'package:vie_app/app_brand.dart';
import 'package:vie_app/app_startup.dart';
import 'package:vie_app/data/library.dart';
import 'package:vie_app/services/android_engine_download.dart';
import 'package:vie_app/services/app_paths.dart';
import 'package:vie_app/services/app_preferences.dart';
import 'package:vie_app/services/app_storage.dart';
import 'package:vie_app/services/engine_pack_download.dart';
import 'package:vie_app/services/engine_packs.dart';
import 'package:vie_app/services/ios_engine_archives.dart';
import 'package:vie_app/services/model_download.dart';
import 'package:vie_app/services/cit_playback.dart';
import 'package:vie_app/services/library_store.dart';
import 'package:vie_app/services/native_reader.dart';
import 'package:vie_app/services/media_notification.dart';
import 'package:vie_app/services/platform_audio.dart';
import 'package:vie_app/services/playback.dart';
import 'package:vie_app/services/playback_buffer.dart';
import 'package:vie_app/services/setup_store.dart';
import 'package:vie_app/services/voice_clone.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  LicenseRegistry.addLicense(() async* {
    yield LicenseEntryWithLineBreaks(
      const ['Vie native runtime'],
      await rootBundle.loadString('assets/licenses/vie-apache-2.0.txt'),
    );
    yield LicenseEntryWithLineBreaks(
      const ['Vie speech engines and models'],
      await rootBundle.loadString('assets/licenses/engine-credits.txt'),
    );
  });
  final startedAt = DateTime.now();
  try {
    runApp(await _loadApp(startedAt));
    _releaseNativeSplashAfterFirstFrame();
  } catch (error, stackTrace) {
    debugPrint('App startup failed: $error');
    debugPrintStack(stackTrace: stackTrace);
    runApp(AppStartup(load: () => _loadApp(startedAt)));
    _releaseNativeSplashAfterFirstFrame();
  }
}

void _releaseNativeSplashAfterFirstFrame() {
  WidgetsBinding.instance.addPostFrameCallback((_) {
    unawaited(_releaseNativeSplash());
  });
}

Future<void> _releaseNativeSplash() async {
  try {
    await const MethodChannel('vieneu/startup').invokeMethod<void>('complete');
  } on MissingPluginException {
    // Other platforms do not use the Android system splash hold.
  }
}

@pragma('vm:entry-point')
Future<void> engineDownloadBackground() => runEngineDownloadService();

Future<App> _loadApp(DateTime startedAt) async {
  final support = await getApplicationSupportDirectory();
  final root = await pickWritableRoot(['${support.path}/vieneu-models']);
  final legacyRoot = Platform.isAndroid ? await appDataRoot() : root;
  final setup = FileSetupStore(support);
  final firstLaunch = await setup.firstLaunchDate(startedAt);
  final history = LocalHistoryStore(support);
  final models = Directory(root);
  final library = LibraryStore(
    FileLibraryStorage(support.path),
    exampleDate: firstLaunch,
    initialExampleEngines: EnginePack.downloadableEngines.where(
      (engine) => _hasModel(models, engine.modelId),
    ),
    initialDocuments: () async {
      final legacyLibrary = LibraryStore(FileLibraryStorage(legacyRoot));
      await legacyLibrary.load();
      List<HistoryItem> entries = const [];
      try {
        entries = await history.localDocuments();
      } catch (error) {
        debugPrint('Reading legacy documents failed: $error');
      }
      return [
        ...legacyLibrary.books,
        for (final entry in entries)
          LibraryBook(
            id: entry.id,
            title: entry.title,
            author: '',
            format: 'txt',
            sourcePath: '',
            text: entry.text,
            addedAt: DateTime.fromMillisecondsSinceEpoch(entry.timestamp),
          ),
      ];
    },
  );
  final (modelId, preferences) = await (
    _activeModel(
      support,
      models,
      useDefault:
          setup.isComplete ||
          FileSetupStore(models).isComplete ||
          FileSetupStore(Directory(legacyRoot)).isComplete,
    ),
    AppPreferences.load(
      File('${support.path}/preferences.json'),
      systemLocale: WidgetsBinding.instance.platformDispatcher.locale,
    ),
  ).wait;
  final engine = modelId == null ? null : ReaderEngine.fromModelId(modelId);
  final audio = JustAudioSink();
  final sectionCache = Directory('${support.path}/section_audio');
  final native = NativeReader(Directory(root));
  final synthesis = LocalSynthesisClient(
    native: native,
    support: support,
    initialEngine: engine,
    audioDir: Directory('$root/audio'),
    cacheDir: sectionCache,
  );
  final voiceClones = VoiceCloneClient(
    modelsRoot: Directory(root),
    native: native,
    selectedModel: () => synthesis.activeModel,
  );
  final playback = PlaybackController(
    synthesis: synthesis,
    audio: audio,
    readerEngine: engine,
    loadReaderEngine: synthesis.switchReaderEngine,
    bufferSettings: PlaybackBuffer(
      file: File('${support.path}/playback_buffer.txt'),
    ),
    voiceName: engine?.isVieNeu == true ? 'Ngọc Huyền' : '',
    setPlaybackSpeed: audio.player.setSpeed,
    history: history,
    actions: SharePlusActions(),
  );
  if (Platform.isAndroid) {
    await AudioService.init(
      builder: () => ReadingMediaHandler(
        playback,
        artworkLoader: () => ReadingMediaHandler.loadArtwork(support),
      ),
      config: const AudioServiceConfig(
        androidNotificationChannelId: 'com.dhhieu113pro.vie_app.playback',
        androidNotificationChannelName: '$appName playback',
        androidResumeOnClick: false,
      ),
    );
  }
  playback.setSpeed(preferences.speed);
  playback.setParagraphPause(preferences.paragraphPauseSeconds);
  final localDownloads = <ReaderEngine, EnginePackDownloadClient>{};
  ModelDownloadClient downloadClient(EnginePack pack) => Platform.isAndroid
      ? AndroidEngineDownloadClient(root, pack)
      : localDownloads.putIfAbsent(
          pack.engine,
          () => EnginePackDownloadClient(
            root: root,
            pack: pack,
            iosArchives: Platform.isIOS ? const IosEngineArchives() : null,
            canInstall: () =>
                WidgetsBinding.instance.lifecycleState == ui.AppLifecycleState.resumed,
          ),
        );

  if (Platform.isIOS) {
    await Future.wait([
      for (final engine in EnginePack.downloadableEngines)
        (downloadClient(EnginePack.forEngine(engine)) as EnginePackDownloadClient)
            .restore(),
    ]);
  }

  Future<void> prepareEngineDeletion(ReaderEngine engine) async {
    for (final candidate in EnginePack.downloadableEngines) {
      if (candidate != engine && !(engine.isVieNeu && candidate.isVieNeu)) continue;
      final client = downloadClient(EnginePack.forEngine(candidate));
      if ((await client.status()).isActive) throw const EngineDownloadInProgress();
    }
    if (playback.readerEngine != engine) return;
    if (playback.isSwitchingEngine || playback.isExporting) {
      throw StateError('The reading engine is busy');
    }
    await playback.stop();
    final replacement = ReaderEngine.values.where((candidate) {
      return candidate != engine && LocalSynthesisClient.modelInstalled(models, candidate);
    }).firstOrNull;
    if (replacement == null) {
      await playback.clearReaderEngine(synthesis.clearReaderEngine);
    } else {
      await playback.switchReaderEngine(replacement);
    }
  }

  return App(
    setupStore: setup,
    initialSetupRequired: modelId == null,
    preferences: preferences,
    storage: AppStorage(
      modelsRoot: Directory(root),
      support: support,
      audioDir: synthesis.audioDir,
      sectionCache: sectionCache,
      waitForAudioWrites: synthesis.waitForAudioWrites,
      deleteReaderAudio: history.deleteReaderAudio,
      prepareEngineDeletion: prepareEngineDeletion,
    ),
    loadEngines: synthesis.listEngines,
    createDownloadClient: downloadClient,
    playback: playback,
    libraryStore: library,
    voiceClones: Platform.isAndroid ? null : voiceClones,
    loadVoices: () async {
      final engine = playback.readerEngine;
      final catalog = await synthesis.listVoices(engine: engine);
      if (engine?.isVieNeu != true) return catalog;
      final saved = {
        for (final voice in await voiceClones.list()) voice.id: voice,
      };
      if (saved.isEmpty) return catalog;
      if (Platform.isAndroid) {
        return catalog.where((voice) => !saved.containsKey(voice.id)).toList();
      }
      final model = await voiceClones.activeModel();
      return [
        for (final voice in catalog)
          if (saved[voice.id] == null)
            voice
          else if (saved[voice.id] case final clone? when clone.model == model)
            VoiceOption(
              id: clone.id,
              name: clone.name,
              description: 'Giọng nhân bản',
            ),
      ];
    },
  );
}

Future<String?> _activeModel(
  Directory support,
  Directory models, {
  required bool useDefault,
}) async {
  try {
    final saved = jsonDecode(
      await File('${support.path}/engine.json').readAsString(),
    );
    final id = saved is Map ? saved['model_id'] : null;
    if (id is String && _hasModel(models, id)) {
      return id;
    }
  } on FileSystemException {
    // The server defaults to Supertonic when there is no saved model.
  } on FormatException {
    // The server also ignores an invalid model selection file.
  }
  return useDefault &&
          _hasModel(models, ReaderEngine.supertonic.modelId)
      ? ReaderEngine.supertonic.modelId
      : null;
}

bool _hasModel(Directory models, String modelId) {
  final engine = ReaderEngine.values
      .where((engine) => engine.modelId == modelId)
      .firstOrNull;
  return engine != null && LocalSynthesisClient.modelInstalled(models, engine);
}
