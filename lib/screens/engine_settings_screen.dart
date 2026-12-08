import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../l10n/strings.dart';
import '../services/cit_playback.dart';
import '../services/engine_packs.dart';
import '../services/model_download.dart';
import '../services/playback.dart';
import 'package:vie_app/widgets/vie_logo.dart';
import 'package:vie_app/widgets/night_reading.dart';

class EngineSettingsScreen extends StatefulWidget {
  const EngineSettingsScreen({
    super.key,
    required this.locale,
    required this.load,
    required this.activate,
    required this.download,
    this.onInstalled,
    this.readDownloads,
    this.toggleDownload,
  });

  final Locale locale;
  final Future<EngineCatalog> Function() load;
  final Future<void> Function(ReaderEngine) activate;
  final Future<void> Function(EnginePack) download;
  final Future<Map<ReaderEngine, DownloadStatus>> Function()? readDownloads;
  final Future<void> Function(ReaderEngine)? onInstalled;
  final Future<void> Function(EnginePack, bool pause)? toggleDownload;

  @override
  State<EngineSettingsScreen> createState() => _EngineSettingsScreenState();
}

class _EngineSettingsScreenState extends State<EngineSettingsScreen> {
  late Future<EngineCatalog> _catalog = widget.load();
  bool _busy = false;
  bool _polling = false;
  Timer? _pollTimer;
  Map<ReaderEngine, DownloadStatus> _downloads = const {};
  final _changingDownloads = <ReaderEngine>{};

  @override
  void initState() {
    super.initState();
    if (widget.readDownloads != null) {
      unawaited(_readDownloads());
      _pollTimer = Timer.periodic(
        const Duration(seconds: 1),
        (_) => unawaited(_readDownloads()),
      );
    }
  }

  @override
  void dispose() {
    _pollTimer?.cancel();
    super.dispose();
  }

  Future<void> _readDownloads() async {
    if (_polling) return;
    _polling = true;
    try {
      final downloads = await widget.readDownloads!();
      if (!mounted || (downloads.isEmpty && _downloads.isEmpty)) return;
      final installed = downloads.keys
          .where(
            (engine) =>
                downloads[engine]!.state == 'ready' &&
                _downloads[engine]?.state != 'ready',
          )
          .toList();
      final finishedElsewhere = _downloads.entries.any(
        (entry) => entry.value.isActive && !downloads.containsKey(entry.key),
      );
      setState(() {
        _downloads = downloads;
        if (installed.isNotEmpty || finishedElsewhere) _catalog = widget.load();
      });
      for (final engine in installed) {
        unawaited(widget.onInstalled?.call(engine));
      }
    } on PlatformException {
      // Keep the last known progress when the Android service is unavailable.
    } finally {
      _polling = false;
    }
  }

  Future<void> _toggleDownload(ReaderEngine engine, bool pause) async {
    if (_changingDownloads.contains(engine)) return;
    setState(() => _changingDownloads.add(engine));
    try {
      await widget.toggleDownload!(EnginePack.forEngine(engine), pause);
      if (mounted) await _readDownloads();
    } on ModelDownloadException catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(error.message)));
      }
    } finally {
      if (mounted) setState(() => _changingDownloads.remove(engine));
    }
  }

  void _reload() {
    setState(() {
      _catalog = widget.load();
    });
  }

  Future<void> _change(
    EngineOption option, {
    required bool showDownload,
  }) async {
    setState(() => _busy = true);
    try {
      if (option.installed && !showDownload) {
        await widget.activate(option.engine);
      } else {
        await widget.download(EnginePack.forEngine(option.engine));
      }
    } finally {
      if (mounted) {
        _busy = false;
        _reload();
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = AppStrings(widget.locale);
    return PopScope(
      canPop: !_busy,
      child: Scaffold(
        appBar: AppBar(
        title: BrandedTitle(s.engineList),
        actions: const [NightReadingButton()],
      ),
        body: SafeArea(
          child: FutureBuilder<EngineCatalog>(
            future: _catalog,
            builder: (context, snapshot) {
              if (snapshot.connectionState != ConnectionState.done) {
                return const Center(child: CircularProgressIndicator());
              }
              final catalog = snapshot.data;
              final options =
                  (catalog?.options ?? const <EngineOption>[])
                      .where(
                        (option) => EnginePack.downloadableEngines.contains(
                          option.engine,
                        ),
                      )
                      .toList()
                    ..sort((a, b) => a.engine.label.compareTo(b.engine.label));
              if (catalog == null || options.isEmpty) {
                return Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(s.engineListFailed),
                      TextButton(onPressed: _reload, child: Text(s.voiceRetry)),
                    ],
                  ),
                );
              }
              return ListView(
                padding: const EdgeInsets.symmetric(horizontal: 12),
                children: [
                  if (_busy) const LinearProgressIndicator(),
                  for (final option in options) _row(s, catalog, option),
                ],
              );
            },
          ),
        ),
      ),
    );
  }

  Widget _row(AppStrings s, EngineCatalog catalog, EngineOption option) {
    final engine = option.engine;
    final active = option.installed && catalog.activeModelId == engine.modelId;
    final canDownload = EnginePack.downloadableEngines.contains(engine);
    final download = _downloads[engine];
    final changing = _changingDownloads.contains(engine);
    final downloading = download?.state == 'downloading';
    final applying = download?.state == 'applying';
    final interrupted =
        download?.state == 'cancelled' || download?.state == 'error';
    final percent = download?.percent.clamp(0, 100);
    final progress = switch ((download?.state, download?.phase)) {
      ('downloading', 'resuming') => s.downloadResuming,
      ('downloading', 'voices') => s.downloadVoices,
      ('downloading', _) => s.downloadInProgress,
      ('applying', 'downloaded') => s.downloadAwaitingInstall,
      ('applying', 'verifying') => s.downloadVerifying,
      ('applying', _) => s.downloadExtracting,
      ('cancelled' || 'error', _) => s.downloadInterrupted,
      _ => null,
    };
    final total = download?.totalBytes ?? 0;
    final size = downloadMegabytes(
      total > 0 ? total : EnginePack.forEngine(engine).downloadBytes,
    );
    final status = progress != null
        ? '$progress · $percent% · $size MB'
        : active
        ? s.activeEngine
        : option.installed
        ? s.engineInstalled
        : canDownload
        ? '${s.engineNotInstalled} · $size MB'
        : s.engineUnavailable;
    final ring = SizedBox.square(
      dimension: 32,
      child: CircularProgressIndicator(
        value: downloading ? percent! / 100 : null,
        strokeWidth: 3,
      ),
    );
    return ListTile(
      key: Key('settings-engine-${engine.modelId}'),
      selected: active,
      leading: const Icon(Icons.memory),
      title: Text(engine.label),
      subtitle: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [Text(s.engineUsage(engine)), Text(status)],
      ),
      onTap:
          _busy ||
              changing ||
              (active && progress == null) ||
              (!option.installed && !canDownload)
          ? null
          : widget.toggleDownload != null &&
                !option.installed &&
                progress == null
          ? () => _toggleDownload(engine, false)
          : () => _change(option, showDownload: progress != null),
      trailing: applying
          ? ring
          : downloading
          ? Semantics(
              container: true,
              button: true,
              label: s.downloadPause,
              child: IconButton(
                tooltip: s.downloadPause,
                onPressed: !_busy && !changing && widget.toggleDownload != null
                    ? () => _toggleDownload(engine, true)
                    : null,
                icon: ExcludeSemantics(
                  child: Stack(
                    alignment: Alignment.center,
                    children: [ring, const Icon(Icons.pause, size: 18)],
                  ),
                ),
              ),
            )
          : widget.toggleDownload != null &&
                (interrupted || (canDownload && !option.installed))
          ? IconButton(
              tooltip: interrupted ? s.downloadResume : s.downloadModel,
              onPressed: _busy || changing
                  ? null
                  : () => _toggleDownload(engine, false),
              icon: Icon(interrupted ? Icons.play_arrow : Icons.download),
            )
          : active
          ? const Icon(Icons.check)
          : option.installed
          ? const Icon(Icons.chevron_right)
          : canDownload
          ? Icon(Icons.download, semanticLabel: s.downloadModel)
          : null,
    );
  }
}
