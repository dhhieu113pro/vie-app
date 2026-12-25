import 'dart:async';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:vie_app/data/library.dart';
import 'package:vie_app/data/reader_examples.dart';
import 'package:vie_app/l10n/locale_controller.dart';
import 'package:vie_app/l10n/strings.dart';
import 'package:vie_app/screens/library_screen.dart';
import 'package:vie_app/screens/online_screen.dart';
import 'package:vie_app/screens/player_screen.dart';
import 'package:vie_app/screens/reader_screen.dart';
import 'package:vie_app/screens/download_init_screen.dart';
import 'package:vie_app/screens/engine_settings_screen.dart';
import 'package:vie_app/screens/settings_screen.dart';
import 'package:vie_app/screens/voice_clone_screen.dart';
import 'package:vie_app/screens/voice_list_screen.dart';
import 'package:vie_app/screens/welcome_screen.dart';
import 'package:vie_app/services/app_storage.dart';
import 'package:vie_app/services/android_engine_download.dart';
import 'package:vie_app/services/cit_playback.dart';
import 'package:vie_app/services/document_import.dart';
import 'package:vie_app/services/engine_packs.dart';
import 'package:vie_app/services/engine_pack_download.dart';
import 'package:vie_app/services/library_store.dart';
import 'package:vie_app/services/model_download.dart';
import 'package:vie_app/services/online_audio_player.dart';
import 'package:vie_app/services/online_catalog.dart';
import 'package:vie_app/services/playback.dart';
import 'package:vie_app/services/comics.dart';
import 'package:vie_app/screens/comics_screen.dart';
import 'package:vie_app/services/playback_notification_launch.dart';
import 'package:vie_app/services/setup_store.dart';
import 'package:vie_app/services/voice_clone.dart';
import 'package:vie_app/services/voice_profiles.dart';
import 'package:vie_app/theme/app_theme.dart';
import 'package:vie_app/theme/app_palette.dart';
import 'package:vie_app/theme/design_tokens.dart';
import 'package:vie_app/widgets/mini_player.dart';
import 'package:vie_app/widgets/night_reading.dart';
import 'package:vie_app/widgets/voice_panel_header.dart';

/// App navigation with a persistent mini-player above the tab bar.
class AppShell extends StatefulWidget {
  static const onlineTabEnabled = bool.fromEnvironment('VIE_ENABLE_ONLINE_TAB');

  const AppShell({
    super.key,
    required this.localeController,
    required this.themeModeController,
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
    this.onlineCatalogClient,
    this.comicsClient,
  });

  final LocaleController localeController;
  final ThemeModeController themeModeController;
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
  final OnlineCatalogClient? onlineCatalogClient;
  final ComicsClient? comicsClient;

  @override
  State<AppShell> createState() => _AppShellState();
}

enum _DocumentAction { importFile, paste, create }

class _AppShellState extends State<AppShell> {
  int _index = 0;
  Route<void>? _editorRoute;
  Route<void>? _playerEditorRoute;
  Route<void>? _playerRoute;
  bool _notificationOpenScheduled = false;
  bool _downloadRouteOpen = false;
  bool _welcomeOpen = false;
  late bool _needsSetup =
      widget.initialSetupRequired ?? widget.setupStore?.isComplete == false;
  late final LibraryStore _libraryStore =
      widget.libraryStore ?? LibraryStore(null);
  late final OnlineAudioPlayer _onlinePlayer = OnlineAudioPlayer();
  late final ComicsClient _comics = widget.comicsClient ?? ComicsClient();
  late final ComicProgress _comicProgress = ComicProgress(
    switch (widget.storage?.support) {
      final support? => File('${support.path}/comics-progress.json'),
      null => null,
    },
  );
  Object? _savedPlace;

  @override
  void initState() {
    super.initState();
    widget.playback?.addListener(_saveProgress);
    widget.playbackNotificationLaunch?.listen(_openPlayerFromNotification);
    if (Platform.isAndroid) {
      AndroidEngineDownloadClient.listen(
        onOpen: _openPendingDownload,
        onInstalled: _recordInstalledExample,
      );
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      unawaited(_libraryStore.load());
      unawaited(_comicProgress.loaded);
      if (Platform.isAndroid) _openPendingDownload();
    });
  }

  @override
  void didUpdateWidget(covariant AppShell oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.playback != widget.playback) {
      oldWidget.playback?.removeListener(_saveProgress);
      widget.playback?.addListener(_saveProgress);
    }
    if (oldWidget.playbackNotificationLaunch != widget.playbackNotificationLaunch) {
      oldWidget.playbackNotificationLaunch?.listen(null);
      widget.playbackNotificationLaunch?.listen(_openPlayerFromNotification);
    }
  }

  @override
  void dispose() {
    widget.playback?.removeListener(_saveProgress);
    widget.playbackNotificationLaunch?.listen(null);
    if (Platform.isAndroid) AndroidEngineDownloadClient.listen();
    if (AppShell.onlineTabEnabled) _onlinePlayer.dispose();
    _comicProgress.dispose();
    super.dispose();
  }

  void _saveProgress() {
    final playback = widget.playback!;
    // Playback notifies several times a second; the place changes by sentence.
    final place = (
      playback.text,
      playback.documentPart,
      playback.activeIndex,
      playback.isPlaying,
    );
    if (place == _savedPlace) return;
    final progress = playback.documentProgress;
    if (progress == null) return;
    _savedPlace = place;
    final book = _playingBook(playback, null);
    if (book == null || book.progress == progress && book.readAt != null) return;
    unawaited(
      _libraryStore.setProgress(book.id, progress).catchError((Object error) {
        debugPrint('Saving reading progress failed: $error');
      }),
    );
  }

  Future<void> _openPendingDownload([String? modelId]) async {
    if (_needsSetup || _welcomeOpen || _downloadRouteOpen) return;
    final pack = await AndroidEngineDownloadClient.pendingPack(modelId);
    if (!mounted || pack == null || _welcomeOpen || _downloadRouteOpen) return;
    await _downloadReaderEngine(pack);
  }

  Future<void> _completeSetup() async {
    // A failed marker must not trap the user in onboarding.
    try {
      await widget.setupStore?.setComplete();
    } catch (_) {}
    if (!mounted) return;
    setState(() {
      _needsSetup = false;
      _index = 0;
    });
  }

  Future<void> _openEditor({
    LibraryBook? book,
    bool startInViewMode = false,
    bool returnToPlayer = false,
    ({String title, String text})? draft,
  }) async {
    final exampleEngine = book == null ? null : welcomeExampleEngine(book.id);
    if (exampleEngine != null && !returnToPlayer) {
      await _prepareExample(book!);
      if (!mounted) return;
    }
    final creating = book == null && !returnToPlayer;
    if (creating) {
      await _libraryStore.load();
      if (!mounted) return;
    }
    final locale = widget.localeController.value;
    final strings = AppStrings(locale);
    final suggestedTitle = creating
        ? strings.numberedDocumentTitle(_libraryStore.nextDocumentNumber)
        : null;
    final navigator = Navigator.of(context);
    String? documentId = book?.id;
    late final Route<void> route;
    route = MaterialPageRoute<void>(
      builder: (_) => Scaffold(
        body: ReaderScreen(
          locale: locale,
          document: book == null ? null : () => _libraryStore.books
              .where((current) => current.id == book.id).firstOrNull,
          documentChanges: book == null ? null : _libraryStore,
          onToggleFavorite: _toggleDocumentFavorite,
          onOpenPlayer: _openPlayer,
          onOpenVoices: _openVoices,
          onChooseExample: _prepareExample,
          onPreparePlayback: exampleEngine == null
              ? null
              : () async =>
                    widget.playback?.readerEngine == exampleEngine ||
                    await _prepareExample(book!),
          updatedAt: book?.updatedAt,
          startInViewMode: startInViewMode,
          returnToPlayer: returnToPlayer,
          playback: widget.playback,
          initialDraft:
              draft ??
              (
                title: book?.title ?? '',
                text: book?.text ?? '',
              ),
          suggestedTitle: suggestedTitle,
          initialCategory: book?.category ?? '',
          examples: [
            if (creating)
              for (final document in _libraryStore.books)
                if (document.category == readerExampleCategory) document,
          ],
          categories: {
            for (final document in _libraryStore.books) document.category,
          },
          onSave: (title, text, category) async {
            final now = DateTime.now();
            final id = documentId;
            if (id == null) {
              final stored = await _addDocument(
                title,
                text,
                category: category,
                automaticTitle: title.isEmpty
                    ? strings.numberedDocumentTitle
                    : null,
              );
              documentId = stored.id;
              return (title: stored.title, updatedAt: stored.updatedAt);
            }

            var updatedAt = now;
            await _libraryStore.edit(id, (current) {
              if (current.title == title &&
                  current.text == text &&
                  current.category == category) {
                updatedAt = current.updatedAt;
                return current;
              }
              return current.copyWith(
                title: title,
                text: text,
                category: category,
                updatedAt: now,
              );
            });
            return (title: title, updatedAt: updatedAt);
          },
          onClose: () {
            if (route.isCurrent) {
              navigator.pop();
            } else if (route.isActive) {
              navigator.removeRoute(route);
            }
          },
        ),
      ),
    );
    final replace = _editorRoute?.isCurrent ?? false;
    _editorRoute = route;
    if (returnToPlayer) _playerEditorRoute = route;
    await (replace ? navigator.pushReplacement(route) : navigator.push(route));
    if (identical(_editorRoute, route)) _editorRoute = null;
    if (identical(_playerEditorRoute, route)) _playerEditorRoute = null;
  }

  Future<LibraryBook> _addDocument(
    String title,
    String text, {
    String category = '',
    String Function(int)? automaticTitle,
  }) => _libraryStore.add(
    LibraryBook(
      id: '',
      title: title,
      author: '',
      format: 'txt',
      sourcePath: '',
      text: text,
      category: category,
      addedAt: DateTime.now(),
    ),
    automaticTitle: automaticTitle,
  );

  Future<void> _showDocumentActions() async {
    FocusManager.instance.primaryFocus?.unfocus();
    final s = AppStrings(widget.localeController.value);
    final action = await showModalBottomSheet<_DocumentAction>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (context) => SafeArea(
        top: false,
        child: ListView(
          shrinkWrap: true,
          padding: EdgeInsets.zero,
          children: [
            for (final (action, key, icon, label, hint) in [
              (
                _DocumentAction.importFile,
                'import-file',
                Icons.file_open_outlined,
                s.importFile,
                s.importFileHint,
              ),
              (
                _DocumentAction.paste,
                'paste-text',
                Icons.content_paste,
                s.pasteText,
                s.pasteTextHint,
              ),
              (
                _DocumentAction.create,
                'new-document',
                Icons.edit_note,
                s.writeText,
                s.writeTextHint,
              ),
            ])
              ListTile(
                key: Key('add-$key'),
                leading: Icon(icon),
                title: Text(label),
                subtitle: Text(hint),
                onTap: () => Navigator.of(context).pop(action),
              ),
          ],
        ),
      ),
    );
    if (!mounted || action == null) return;
    await switch (action) {
      _DocumentAction.importFile => _importDocument(),
      _DocumentAction.paste => _pasteDocument(),
      _DocumentAction.create => _openEditor(),
    };
  }

  Future<void> _importDocument() async {
    try {
      final book = await pickLibraryDocument();
      if (book == null || !mounted) return;
      final saved = await _libraryStore.add(book);
      if (mounted) await _openDocument(saved);
    } catch (error) {
      if (!mounted) return;
      final s = AppStrings(widget.localeController.value);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            error is ArgumentError ? s.libraryNoText : s.libraryImportError,
          ),
        ),
      );
    }
  }

  Future<void> _pasteDocument() async {
    final clipboard = await Clipboard.getData(Clipboard.kTextPlain);
    if (!mounted) return;
    final text = clipboard?.text ?? '';
    if (text.trim().isEmpty) {
      final s = AppStrings(widget.localeController.value);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(s.nothingToPaste)),
      );
      return;
    }
    await _openEditor(draft: (title: '', text: text));
  }

  Future<bool> _prepareExample(LibraryBook book) async {
    final engine = welcomeExampleEngine(book.id);
    final playback = widget.playback;
    if (engine == null || playback == null) return true;
    if (playback.isSwitchingEngine) return false;
    if (playback.readerEngine != engine && !await _selectReaderEngine(engine)) {
      return false;
    }
    if (!mounted) return false;
    if (playback.selectedVoiceId != engine.defaultVoiceId) {
      playback.setVoice(
        id: engine.defaultVoiceId,
        name: engine.isVieNeu ? 'Ngọc Huyền' : engine.defaultVoiceId,
      );
    }
    return true;
  }

  void _listenToComic(String title, String text) => _playDocument(
    LibraryBook(
      id: '',
      title: title,
      author: '',
      format: 'txt',
      sourcePath: '',
      text: text,
      addedAt: DateTime.now(),
    ),
  );

  void _playDocument(LibraryBook book) => _openDocument(book, play: true);

  Future<void> _openDocument(LibraryBook book, {bool play = false}) async {
    final playback = widget.playback;
    if (playback == null) {
      if (!play) unawaited(_openEditor(book: book, startInViewMode: true));
      return;
    }
    if (playback.isSwitchingEngine) return;
    if (!await _prepareExample(book) || !mounted) return;
    if (playback.title != book.title ||
        playback.text != book.text ||
        !playback.hasDocumentForPlayer ||
        playback.playbackTitle == null && book.progress > 0) {
      playback.setDocument(
        book.title,
        book.text,
        part: book.parts.length > 1 ? book.parts.first : null,
        documentParts: book.parts,
      );
    }
    unawaited(_openPlayer(book: book));
    playback.restoreProgress(book.progress);
    if (play) await playback.resume();
  }

  LibraryBook? _playingBook(
    PlaybackController playback,
    LibraryBook? selected,
  ) {
    final current = _libraryStore.books
        .where((book) => book.id == selected?.id)
        .firstOrNull;
    if (current?.title == playback.title && current?.text == playback.text) {
      return current;
    }
    return _libraryStore.findDocument(playback.title, playback.text);
  }

  DateTime? _playingDocumentUpdatedAt() {
    final playback = widget.playback;
    if (playback == null || !playback.hasDocumentForPlayer) return null;
    return _playingBook(playback, null)?.updatedAt ??
        playback.history
            .where(
              (entry) =>
                  entry.audioUrl.isEmpty &&
                  entry.title == playback.title &&
                  entry.text == playback.text,
            )
            .firstOrNull
            ?.date;
  }

  Future<void> _toggleDocumentFavorite(LibraryBook book) async {
    try {
      await _libraryStore.toggleFavorite(book.id);
    } catch (_) {
      if (!mounted) return;
      final s = AppStrings(widget.localeController.value);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(s.documentSaveFailed)),
      );
    }
  }

  Future<void> _deletePlayingBook(LibraryBook book) async {
    final s = AppStrings(widget.localeController.value);
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(s.deleteDocumentTitle(book.title)),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: Text(s.cancelEdit),
          ),
          FilledButton(
            key: const Key('player-delete-confirm'),
            onPressed: () => Navigator.of(context).pop(true),
            child: Text(s.libraryDelete),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    unawaited(widget.playback?.pause());
    final player = _playerRoute;
    if (player is TransitionRoute<void> && player.isCurrent) {
      Navigator.of(context).pop();
      // Removing the mini-player while its screen reappears breaks semantics.
      await player.completed;
    }
    await widget.playback?.stop();
    await _libraryStore.remove(book.id);
  }

  void _openPlayerFromNotification() {
    if (!mounted || _notificationOpenScheduled) return;
    _notificationOpenScheduled = true;
    final binding = WidgetsBinding.instance;
    binding.addPostFrameCallback((_) {
      _notificationOpenScheduled = false;
      if (!mounted || widget.playback?.playbackTitle == null) return;
      unawaited(_openPlayer(fromNotification: true));
    });
    binding.ensureVisualUpdate();
  }

  Future<void> _openPlayer({
    LibraryBook? book,
    bool fromNotification = false,
  }) async {
    final navigator = Navigator.of(context);
    final existing = _playerRoute;
    final editor = _playerEditorRoute;
    final resumeEditor = fromNotification && editor?.isCurrent == true
        ? editor
        : null;
    if (existing != null && existing.isActive) {
      if (resumeEditor == null || existing.isCurrent) return;
      // Replace the covered player below the editor, not the editor itself.
      // Its draft stays on the stack and is available from the new player.
      navigator.removeRoute(existing);
    }
    final route = MaterialPageRoute<void>(
      builder: (_) => PlayerScreen(
        locale: widget.localeController.value,
        onMinimize: () => navigator.pop(),
        documentChanges: _libraryStore,
        onToggleFavorite: _toggleDocumentFavorite,
        onEdit: () async {
          if (resumeEditor?.isActive == true) {
            navigator.pop();
            return;
          }
          final player = widget.playback;
          if (player == null || !mounted) return;
          final draft = (title: player.title, text: player.text);
          await _openEditor(
            book: _playingBook(player, book),
            draft: draft,
            returnToPlayer: true,
          );
        },
        onOpenVoices: _openVoicePanel,
        onDelete: _deletePlayingBook,
        document: () {
          final player = widget.playback;
          return player == null ? null : _playingBook(player, book);
        },
        playback: widget.playback,
      ),
    );
    _playerRoute = route;
    await navigator.push<void>(route);
    if (identical(_playerRoute, route)) _playerRoute = null;
    if (!mounted) return;
    unawaited(widget.playback?.refreshHistory());
  }

  Future<bool> _selectReaderEngine(
    ReaderEngine engine, {
    bool force = false,
  }) async {
    final playback = widget.playback;
    if (playback?.loadReaderEngine == null) return false;
    final messenger = ScaffoldMessenger.of(context)..hideCurrentSnackBar();
    try {
      await playback!.switchReaderEngine(engine, force: force);
      return true;
    } on PlaybackException catch (error) {
      if (!mounted) return false;
      final s = AppStrings(widget.localeController.value);
      final missing = error.statusCode == 400;
      messenger.showSnackBar(
        SnackBar(
          behavior: SnackBarBehavior.floating,
          margin: const EdgeInsets.fromLTRB(12, 0, 12, 72),
          showCloseIcon: missing,
          content: Text(
            missing
                ? '${s.engineMissing} ${engine.label}.'
                : '${s.engineSwitchFailed} ${error.message}',
          ),
          action:
              missing &&
                  EnginePack.downloadableEngines.contains(engine) &&
                  (widget.createDownloadClient != null ||
                      engine != ReaderEngine.vieneu)
              ? SnackBarAction(
                  label: s.downloadModel,
                  onPressed: () =>
                      _downloadReaderEngine(EnginePack.forEngine(engine)),
                )
              : null,
        ),
      );
      return false;
    }
  }

  Future<void> _downloadReaderEngine(EnginePack pack) async {
    if (_downloadRouteOpen) return;
    final navigator = Navigator.of(context);
    final client =
        widget.createDownloadClient?.call(pack) ??
        EnginePackDownloadClient(
                  root: widget.storage?.modelsRoot.path ?? Directory.systemTemp.path,
                  pack: pack,
                );
    _downloadRouteOpen = true;
    try {
      final downloaded = await navigator.push<bool>(
        MaterialPageRoute(
          builder: (_) => DownloadInitScreen(
            locale: widget.localeController.value,
            client: client,
            pack: pack,
            onDone: () => navigator.pop(true),
            onCancel: () => navigator.pop(false),
            onBackground: widget.createDownloadClient != null
                ? () => navigator.pop(false)
                : null,
          ),
        ),
      );
      if (!mounted || downloaded != true) return;
      await _recordInstalledExample(pack.engine);
      if (mounted && widget.playback?.loadReaderEngine != null) {
        await _selectReaderEngine(pack.engine, force: true);
      }
    } finally {
      _downloadRouteOpen = false;
    }
  }

  void _openEngines() {
    final load = widget.loadEngines;
    if (load == null) return;
    final createDownloadClient = widget.createDownloadClient;
    final canToggle = createDownloadClient != null;
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => EngineSettingsScreen(
          locale: widget.localeController.value,
          load: load,
          activate: (engine) async {
            await _recordInstalledExample(engine);
            if (!mounted) return;
            await _selectReaderEngine(engine, force: true);
          },
          download: _downloadReaderEngine,
          readDownloads: !canToggle
              ? null
              : Platform.isAndroid
              ? AndroidEngineDownloadClient.downloadStatuses
              : () async => {
                  for (final engine in EnginePack.downloadableEngines)
                    if (await createDownloadClient(EnginePack.forEngine(engine)).status()
                        case final status when status.state != 'idle')
                      engine: status,
                },
          onInstalled: Platform.isAndroid ? null : _recordInstalledExample,
          toggleDownload: canToggle
              ? (pack, pause) {
                  final client = createDownloadClient(pack);
                  return pause ? client.cancel() : client.start();
                }
              : null,
        ),
      ),
    );
  }

  /// Reading that the voice panel interrupted and picks up when it closes.
  bool _resumeReading = false;

  void _changeReading(VoidCallback change) {
    final playback = widget.playback!;
    final wasPlaying = playback.isPlaying;
    change();
    if (wasPlaying && !playback.isPlaying) _resumeReading = true;
  }

  /// Changes the voice or speed without leaving the page being read.
  Future<void> _openVoicePanel() async {
    final playback = widget.playback;
    if (playback == null || playback.isSwitchingEngine) return;
    _resumeReading = false;
    final sleepTimer = playback.sleepMinutes != null;
    final more = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      clipBehavior: Clip.antiAlias,
      builder: (context) => FractionallySizedBox(
        heightFactor: 0.75,
        child: NightReadingSurface(
          usePage: true,
          child: _voicePicker(
            onSelected: () => Navigator.of(context).pop(),
            onMore: () => Navigator.of(context).pop(true),
          ),
        ),
      ),
    );
    if (more == true && mounted) await _openVoices();
    final sleptMeanwhile = sleepTimer && playback.sleepMinutes == null;
    if (_resumeReading && !sleptMeanwhile && mounted) await playback.resume();
  }

  Future<void> _openVoices() async {
    final playback = widget.playback;
    if (playback?.isSwitchingEngine == true) return;
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (context) =>
            _voicePicker(onSelected: () => Navigator.of(context).pop()),
      ),
    );
  }

  /// With [onMore] this is the reader's quick panel.
  Widget _voicePicker({VoidCallback? onSelected, VoidCallback? onMore}) {
    final playback = widget.playback;
    return ListenableBuilder(
      listenable: Listenable.merge([playback]),
      builder: (_, _) {
        final engine = playback?.readerEngine;
        return VoiceListScreen(
          key: ValueKey(engine),
          locale: widget.localeController.value,
          panelHeader: onMore == null
              ? null
              : VoicePanelHeader(
                  strings: AppStrings(widget.localeController.value),
                  playback: playback!,
                  onSpeed: (speed) =>
                      _changeReading(() => playback.setSpeed(speed)),
                  onMore: onMore,
                ),
          showBack: onSelected != null,
          selectedVoiceId: playback?.selectedVoiceId,
          engine: engine,
          isSwitchingEngine: playback?.isSwitchingEngine ?? false,
          onSelectEngine: playback?.loadReaderEngine == null
              ? null
              : (engine) {
                  if (playback!.isPlaying) _resumeReading = true;
                  unawaited(_selectReaderEngine(engine));
                },
          loadVoices: widget.loadVoices,
          loadPreview: playback == null || playback.isSwitchingEngine
              ? null
              : (voice) async {
                  final language = engine?.languageFor(voice.id) ?? 'vi';
                  final audio = await playback.synthesis.generate(
                    voicePreviewText(voice.name, language: language),
                    voiceId: voice.id,
                    voiceName: voice.name,
                    language: language,
                  );
                  return audio.localPath;
                },
          beforePreview: () async {
            if (playback?.isPlaying == true) _resumeReading = true;
            await playback?.pause();
            if (AppShell.onlineTabEnabled) await _onlinePlayer.pause();
          },
          onSelectVoice: playback == null || playback.isSwitchingEngine
              ? null
              : (voice) {
                  _changeReading(
                    () => playback.setVoice(
                      id: voice.id,
                      name: voice.name,
                      avatarAsset: voice.avatarAsset,
                      avatarFile: voice.avatarFile,
                    ),
                  );
                  onSelected?.call();
                },
        );
      },
    );
  }

  void _openVoiceClone() {
    final client = widget.voiceClones;
    final playback = widget.playback;
    if (client == null || playback?.isSwitchingEngine == true) return;
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (context) => VoiceCloneScreen(
          locale: widget.localeController.value,
          client: client,
          onSelect: playback == null
              ? null
              : (voice) {
                  playback.setVoice(id: voice.id, name: voice.name);
                  Navigator.of(context).pop();
                  setState(() => _index = 0);
                },
          onDelete: (voice) {
            if (playback case final player?
                when player.selectedVoiceId == voice.id) {
              player.setVoice(
                id: '',
                name: player.readerEngine?.isVieNeu == true ? 'Ngọc Huyền' : '',
              );
            }
          },
        ),
      ),
    );
  }

  Future<void> _recordInstalledExample(ReaderEngine engine) async {
    try {
      await _libraryStore.addInstalledExample(engine);
    } catch (error) {
      debugPrint('Saving the installed engine example failed: $error');
    }
  }

  Future<bool> _enterHome(ReaderEngine engine) async {
    await _recordInstalledExample(engine);
    if (!mounted) return false;
    final playback = widget.playback;
    if (playback?.loadReaderEngine != null &&
        !await _selectReaderEngine(engine, force: true)) {
      return false;
    }
    if (!mounted) return false;
    await _completeSetup();
    return mounted;
  }

  Future<bool> _finishFirstRun(ReaderEngine engine) async {
    final firstRun = widget.setupStore?.isComplete != true;
    if (!await _enterHome(engine)) return false;
    if (!firstRun || widget.playback == null) return true;
    final id = welcomeExampleId(engine);
    final example = _libraryStore.books
        .where((book) => book.id == id)
        .firstOrNull;
    if (example != null) _playDocument(example);
    return true;
  }

  Future<(ReaderEngine, DownloadStatus)?> _pendingIosDownload() async {
    final create = widget.createDownloadClient;
    if (create == null) return null;
    (ReaderEngine, DownloadStatus)? interrupted;
    for (final engine in EnginePack.downloadableEngines) {
      final status = await create(EnginePack.forEngine(engine)).status();
      if (status.isActive) return (engine, status);
      if (status.state == 'cancelled' || status.state == 'error') {
        interrupted ??= (engine, status);
      }
    }
    return interrupted;
  }

  WelcomeScreen _welcome(Future<bool> Function(ReaderEngine) onContinue) =>
      WelcomeScreen(
        locale: widget.localeController.value,
        showVoiceCloning: !Platform.isAndroid && widget.voiceClones != null,
        createDownloadClient:
            widget.createDownloadClient ??
            (pack) =>
                widget.downloadClient ??
                EnginePackDownloadClient(
                  root: widget.storage?.modelsRoot.path ?? Directory.systemTemp.path,
                  pack: pack,
                ),
        loadEngines: widget.loadEngines,
        readPending: Platform.isAndroid
            ? AndroidEngineDownloadClient.pendingStatus
            : Platform.isIOS
            ? _pendingIosDownload
            : null,
        onInstalled: _recordInstalledExample,
        onContinue: onContinue,
      );

  Future<void> _openWelcome() async {
    final navigator = Navigator.of(context);
    _welcomeOpen = true;
    try {
      await navigator.push(
        MaterialPageRoute<void>(
          builder: (context) => _welcome((engine) async {
            if (!await _enterHome(engine)) return false;
            if (context.mounted && ModalRoute.of(context)?.isCurrent == true) {
              navigator.pop();
            }
            return true;
          }),
        ),
      );
    } finally {
      _welcomeOpen = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_needsSetup) return _welcome(_finishFirstRun);
    final p = AppPalette.of(context);
    final s = AppStrings(widget.localeController.value);
    final locale = widget.localeController.value;
    final tabs = [
      (Icons.local_library, s.tabLibrary),
      (Icons.auto_stories, s.tabComics),
      if (AppShell.onlineTabEnabled) (Icons.public, s.tabSearch),
      (Icons.record_voice_over_outlined, s.tabVoices),
      (Icons.settings, s.tabSettings),
    ];
    final playback = widget.playback;
    final miniPlayer = MiniPlayer(
      onOpenPlayer: _openPlayer,
      documentUpdatedAt: _playingDocumentUpdatedAt,
      playback: playback,
      locale: locale,
    );
    final tabHeight = (50 + MediaQuery.textScalerOf(context).scale(14))
        .clamp(64, 106)
        .toDouble();
    return Scaffold(
      backgroundColor: p.canvas,
      body: SafeArea(
        child: Stack(
          alignment: Alignment.bottomCenter,
          children: [
            Column(
              children: [
                Expanded(
                  child: Stack(
                    children: [
                  IndexedStack(
                    key: const Key('app-destinations'),
                    index: _index,
                    children: [
                      LibraryScreen(
                        locale: locale,
                        store: _libraryStore,
                        onOpenDocument: _openDocument,
                        onPlayDocument: playback == null ? null : _playDocument,
                        playback: playback,
                      ),
                      // Loads our list only when the tab is opened.
                      if (_index == 1)
                        ComicsScreen(
                          locale: locale,
                          client: _comics,
                          progress: _comicProgress,
                          onListen: playback == null ? null : _listenToComic,
                        )
                      else
                        const SizedBox.shrink(),
                      if (AppShell.onlineTabEnabled)
                        OnlineScreen(
                          locale: locale,
                          client:
                              widget.onlineCatalogClient ?? OnlineCatalogClient(),
                          store: _libraryStore,
                          player: _onlinePlayer,
                          downloadDir: widget.storage?.support,
                          onMessage: (message) {
                            if (!mounted) return;
                            ScaffoldMessenger.of(context)
                              ..hideCurrentSnackBar()
                              ..showSnackBar(SnackBar(content: Text(message)));
                          },
                        ),
                      if (_index == tabs.length - 2)
                        _voicePicker()
                      else
                        const SizedBox.shrink(),
                      SettingsScreen(
                        storage: widget.storage,
                        bufferSettings: widget.playback?.bufferSettings,
                        playback: widget.playback,
                        localeController: widget.localeController,
                        themeModeController: widget.themeModeController,
                        onOpenEngines: widget.loadEngines == null
                            ? null
                            : _openEngines,
                        onOpenVoiceClone: widget.voiceClones == null
                            ? null
                            : _openVoiceClone,
                        onOpenWelcome: _openWelcome,
                      ),
                    ],
                  ),
                      if (_index == 0)
                        PositionedDirectional(
                          end: 16,
                          bottom: 12,
                          child: FloatingActionButton.extended(
                            key: const Key('nav-add-document'),
                            heroTag: null,
                            tooltip: s.addDocument,
                            backgroundColor: p.primary,
                            foregroundColor: p.onPrimary,
                            onPressed: _showDocumentActions,
                            icon: const Icon(Icons.add),
                            label: Text(s.add),
                          ),
                        ),
                    ],
                  ),
                ),
                if (playback != null)
                  ListenableBuilder(
                    listenable: playback,
                    child: miniPlayer,
                    builder: (_, child) => playback.playbackTitle == null
                        ? const SizedBox.shrink()
                        : child!,
                  ),
                SizedBox(height: tabHeight),
              ],
            ),
            Positioned(
              bottom: 0,
              left: 0,
              right: 0,
              child: Container(
                height: tabHeight,
                decoration: BoxDecoration(
                  color: p.canvas.withValues(alpha: 0.92),
                  border: Border(top: BorderSide(color: p.outlineVariant)),
                ),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    for (var i = 0; i < tabs.length; i++)
                      _Tab(
                        icon: tabs[i].$1,
                        label: tabs[i].$2,
                        selected: i == _index,
                        onTap: () {
                          if (i == _index) return;
                          FocusManager.instance.primaryFocus?.unfocus();
                          setState(() => _index = i);
                        },
                      ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Tab extends StatelessWidget {
  const _Tab({
    required this.icon,
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final foreground = selected ? colors.primary : colors.onSurfaceVariant;
    return Expanded(
      child: Semantics(
        label: label,
        selected: selected,
        button: true,
        child: Material(
          type: MaterialType.transparency,
          child: InkWell(
            key: ValueKey(label),
            onTap: onTap,
            child: ExcludeSemantics(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Container(
                    width: 32,
                    height: 24,
                    decoration: BoxDecoration(
                      color: selected ? colors.secondaryContainer : null,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Icon(icon, size: 20, color: foreground),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    label,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    textAlign: TextAlign.center,
                    style: AppType.labelSm.copyWith(
                      color: foreground,
                      fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
