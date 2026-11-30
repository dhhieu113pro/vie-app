import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../l10n/strings.dart';
import '../services/cit_playback.dart';
import '../services/engine_packs.dart';
import '../services/model_download.dart';
import '../services/playback.dart';

class EngineSettingsScreen extends StatefulWidget {
  const EngineSettingsScreen({
    super.key,
    required this.locale,
    required this.load,
    required this.activate,
    required this.download,
    this.readDownload,
    this.toggleDownload,
  });

  final Locale locale;
  final Future<EngineCatalog> Function() load;
  final Future<void> Function(ReaderEngine) activate;
  final Future<void> Function(EnginePack) download;
  final Future<(ReaderEngine, DownloadStatus)?> Function()? readDownload;
  final Future<void> Function(EnginePack, bool pause)? toggleDownload;

  @override
  State<EngineSettingsScreen> createState() => _EngineSettingsScreenState();
}

class _EngineSettingsScreenState extends State<EngineSettingsScreen> {
  late Future<EngineCatalog> _catalog = widget.load();
  bool _busy = false;
  bool _polling = false;
  Timer? _pollTimer;
  (ReaderEngine, DownloadStatus)? _download;

  @override
  void initState() {
    super.initState();
    if (widget.readDownload != null) {
      unawaited(_readDownload());
      _pollTimer = Timer.periodic(
        const Duration(seconds: 1),
        (_) => unawaited(_readDownload()),
      );
    }
  }

  @override
  void dispose() {
    _pollTimer?.cancel();
    super.dispose();
  }

  Future<void> _readDownload() async {
    if (_polling) return;
    _polling = true;
    try {
      final download = await widget.readDownload!();
      if (!mounted || (download == null && _download == null)) return;
      final justInstalled =
          download?.$2.state == 'ready' &&
          (_download?.$1 != download?.$1 || _download?.$2.state != 'ready');
      final finishedElsewhere =
          _download?.$2.isActive == true && _download?.$1 != download?.$1;
      setState(() {
        _download = download;
        if (justInstalled || finishedElsewhere) _catalog = widget.load();
      });
    } on PlatformException {
      // Keep the last known progress when the Android service is unavailable.
    } finally {
      _polling = false;
    }
  }

  Future<void> _toggleDownload(ReaderEngine engine, bool pause) async {
    setState(() => _busy = true);
    try {
      await widget.toggleDownload!(EnginePack.forEngine(engine), pause);
      if (mounted) await _readDownload();
    } on ModelDownloadException catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(error.message)));
      }
    } finally {
      if (mounted) setState(() => _busy = false);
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
        appBar: AppBar(title: Text(s.engineList)),
        body: SafeArea(
          child: FutureBuilder<EngineCatalog>(
            future: _catalog,
            builder: (context, snapshot) {
              if (snapshot.connectionState != ConnectionState.done) {
                return const Center(child: CircularProgressIndicator());
              }
              final catalog = snapshot.data;
              final options = {
                for (final option in catalog?.options ?? const <EngineOption>[])
                  if (EnginePack.downloadableEngines.contains(option.engine))
                    option.engine: option,
              };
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
                  for (final engine in EnginePack.downloadableEngines)
                    if (options[engine] case final option?)
                      _row(s, catalog, option),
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
    final download = _download?.$1 == engine ? _download?.$2 : null;
    final downloading = download?.state == 'downloading';
    final applying = download?.state == 'applying';
    final paused = download?.state == 'cancelled';
    final percent = download?.percent.clamp(0, 100);
    final progress = switch ((download?.state, download?.phase)) {
      ('downloading', 'resuming') => s.downloadResuming,
      ('downloading', 'voices') => s.downloadVoices,
      ('downloading', _) => s.downloadInProgress,
      ('applying', 'verifying') => s.downloadVerifying,
      ('applying', _) => s.downloadExtracting,
      ('cancelled', _) => s.downloadInterrupted,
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
      subtitle: Text(status),
      onTap:
          _busy ||
              (active && progress == null) ||
              (!option.installed && !canDownload)
          ? null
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
                onPressed: !_busy && widget.toggleDownload != null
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
                (paused || (canDownload && !option.installed))
          ? IconButton(
              tooltip: paused ? s.downloadResume : s.downloadModel,
              onPressed: _busy ? null : () => _toggleDownload(engine, false),
              icon: Icon(paused ? Icons.play_arrow : Icons.download),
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
