import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:vie_app/app_brand.dart';
import 'package:vie_app/l10n/strings.dart';
import 'package:vie_app/services/android_engine_download.dart';
import 'package:vie_app/services/cit_playback.dart';
import 'package:vie_app/services/engine_packs.dart';
import 'package:vie_app/services/model_download.dart';
import 'package:vie_app/services/playback.dart';

class WelcomeScreen extends StatefulWidget {
  const WelcomeScreen({
    super.key,
    required this.locale,
    this.showVoiceCloning = false,
    this.createDownloadClient,
    this.loadEngines,
    this.readPending,
    this.onContinue,
    this.onInstalled,
  });

  final Locale locale;
  final bool showVoiceCloning;
  final ModelDownloadClient Function(EnginePack)? createDownloadClient;
  final Future<EngineCatalog> Function()? loadEngines;
  final Future<(ReaderEngine, DownloadStatus)?> Function()? readPending;
  final Future<bool> Function(ReaderEngine)? onContinue;
  final Future<void> Function(ReaderEngine)? onInstalled;

  @override
  State<WelcomeScreen> createState() => _WelcomeScreenState();
}

class _WelcomeScreenState extends State<WelcomeScreen> {
  ReaderEngine _selected = ReaderEngine.vieneu;
  final _installed = <ReaderEngine>{};
  ReaderEngine? _transfer;
  ModelDownloadClient? _client;
  DownloadStatus _progress = const DownloadStatus();
  Timer? _poll;
  bool _busy = false;
  int _statusRevision = 0;
  int _step = 0;
  bool _pickedEngine = false;

  @override
  void initState() {
    super.initState();
    unawaited(_loadInstalled());
    unawaited(_restoreTransfer());
  }

  @override
  void dispose() {
    _poll?.cancel();
    super.dispose();
  }

  Future<void> _loadInstalled() async {
    try {
      final catalog = await widget.loadEngines?.call();
      if (!mounted || catalog == null) return;
      setState(() {
        _installed.addAll(
          catalog.options
              .where((option) => option.installed)
              .map((option) => option.engine)
              .where(EnginePack.downloadableEngines.contains),
        );
        if (!_pickedEngine &&
            _transfer == null &&
            !_installed.contains(_selected)) {
          _selected =
              EnginePack.downloadableEngines
                  .where(_installed.contains)
                  .firstOrNull ??
              _selected;
        }
      });
    } on PlaybackException {
      // Downloads are still available while the local engine is starting.
    }
  }

  Future<void> _restoreTransfer() async {
    try {
      final pending = await widget.readPending?.call();
      if (!mounted || pending == null || _client != null) return;
      final (engine, status) = pending;
      _client = widget.createDownloadClient?.call(EnginePack.forEngine(engine));
      if (_client == null) return;
      _selected = engine;
      _transfer = engine;
      _showStatus(status);
    } on PlatformException {
      // The downloader can still be started from Welcome.
    }
  }

  void _showStatus(DownloadStatus status) {
    final installed = status.state == 'ready' && _installed.add(_transfer!);
    setState(() => _progress = status);
    if (installed) unawaited(widget.onInstalled?.call(_transfer!));
    _poll?.cancel();
    if (status.isActive) {
      _poll = Timer(const Duration(seconds: 1), () => unawaited(_readStatus()));
    }
  }

  Future<void> _readStatus() async {
    final client = _client;
    if (client == null) return;
    final revision = ++_statusRevision;
    try {
      final status = await (client is AndroidEngineDownloadClient
          ? client.peekStatus()
          : client.status());
      if (mounted && revision == _statusRevision) _showStatus(status);
    } on ModelDownloadException catch (error) {
      if (mounted && revision == _statusRevision) {
        _showStatus(DownloadStatus(state: 'error', message: error.message));
      }
    }
  }

  Future<void> _toggle(ReaderEngine engine) async {
    if (_busy) return;
    final pause = _transfer == engine && _progress.state == 'downloading';
    if (_progress.isActive && !pause) return;
    final client = _transfer == engine
        ? _client
        : widget.createDownloadClient?.call(EnginePack.forEngine(engine));
    if (client == null) return;

    _poll?.cancel();
    _statusRevision++;
    setState(() {
      _busy = true;
      _selected = engine;
      _transfer = engine;
      _client = client;
    });
    try {
      await (pause ? client.cancel() : client.start());
      if (mounted) await _readStatus();
    } on ModelDownloadException catch (error) {
      if (mounted) {
        _showStatus(DownloadStatus(state: 'error', message: error.message));
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _continue(ReaderEngine engine) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      if (await widget.onContinue?.call(engine) == true) {
        final client = _client;
        if (_transfer == engine && client is AndroidEngineDownloadClient) {
          await client.status();
        }
      }
    } on ModelDownloadException {
      // The installed engine remains usable if the notification cannot clear.
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _startTour() {
    if (!_installed.contains(_selected) && !_progress.isActive) {
      unawaited(_toggle(_selected));
    }
    setState(() => _step = 1);
  }

  Widget _banner(String image, {bool compact = false}) => ClipRRect(
    borderRadius: BorderRadius.circular(24),
    child: SizedBox(
      height: compact ? 148 : 218,
      width: double.infinity,
      child: Image.asset(
        'assets/onboarding/$image.webp',
        fit: BoxFit.cover,
        excludeFromSemantics: true,
      ),
    ),
  );

  Widget _engineTile(AppStrings s, ReaderEngine engine) {
    final ready = _installed.contains(engine);
    final pack = EnginePack.forEngine(engine);
    final language = engine.isVieNeu ? s.languageVi : s.languageEn;
    return RadioListTile<ReaderEngine>(
      key: Key('welcome-engine-${engine.name}'),
      value: engine,
      title: Text(pack.label),
      subtitle: Text(ready ? '$language · ${s.downloadReady}' : language),
      enabled: !_busy && !_progress.isActive,
      secondary: ready
          ? const Icon(Icons.check_circle_outline)
          : Text('${downloadMegabytes(pack.downloadBytes)} MB'),
    );
  }

  Widget _downloadState(AppStrings s) {
    final ready = _installed.contains(_selected);
    final status = _transfer == _selected ? _progress : const DownloadStatus();
    final percent = status.percent.clamp(0, 100);
    final phase = ready
        ? s.downloadReady
        : switch ((status.state, status.phase)) {
            ('downloading', 'resuming') => s.downloadResuming,
            ('downloading', 'voices') => s.downloadVoices,
            ('applying', 'verifying') => s.downloadVerifying,
            ('applying', _) => s.downloadExtracting,
            ('cancelled' || 'error', _) => s.downloadInterrupted,
            _ => s.downloadInProgress,
          };
    final pause = status.state == 'downloading';
    final resume = status.state == 'cancelled' || status.state == 'error';
    return Card(
      key: const Key('welcome-download-status'),
      margin: EdgeInsets.zero,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          ListTile(
            dense: true,
            leading: Icon(ready ? Icons.check_circle_outline : Icons.download),
            title: Text(EnginePack.forEngine(_selected).label),
            subtitle: Text(ready ? phase : '$phase · $percent%'),
            trailing: pause || resume
                ? IconButton(
                    key: Key(
                      'welcome-${pause ? 'pause' : 'resume'}-${_selected.name}',
                    ),
                    tooltip: pause ? s.downloadPause : s.downloadResume,
                    onPressed: _busy ? null : () => _toggle(_selected),
                    icon: Icon(pause ? Icons.pause : Icons.play_arrow),
                  )
                : null,
          ),
          if (!ready)
            LinearProgressIndicator(
              value: status.state == 'applying' ? null : percent / 100,
              semanticsLabel: phase,
            ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final s = AppStrings(widget.locale);
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final ready = _installed.contains(_selected);
    final starting = _step == 0;
    final slides = [
      (
        image: 'offline',
        title: s.welcomeOfflineTitle,
        body: s.welcomeOfflineBody,
      ),
      (
        image: 'voice',
        title: widget.showVoiceCloning
            ? s.welcomeVoiceTitle
            : s.welcomePresetVoicesTitle,
        body: widget.showVoiceCloning
            ? s.welcomeVoiceBody
            : s.welcomePresetVoicesBody,
      ),
      (
        image: 'library',
        title: s.welcomeLibraryTitle,
        body: s.welcomeLibraryBody,
      ),
      (image: 'player', title: s.welcomePlayerTitle, body: s.welcomePlayerBody),
    ];
    final slide = starting ? null : slides[_step - 1];
    final last = _step == slides.length;
    final showStatus =
        !starting ||
        (!ready && _transfer == _selected && _progress.state != 'idle');

    return FilledButtonTheme(
      data: FilledButtonThemeData(
        style: FilledButton.styleFrom(minimumSize: const Size(0, 48)),
      ),
      child: PopScope(
        canPop: starting,
        onPopInvokedWithResult: (didPop, _) {
          if (!didPop && _step > 0) setState(() => _step--);
        },
        child: Scaffold(
          appBar: AppBar(
            title: Row(
              children: [
                Image.asset(
                  appLogo,
                  width: 30,
                  height: 30,
                  excludeFromSemantics: true,
                ),
                const SizedBox(width: 10),
                const Text(appName),
              ],
            ),
            centerTitle: false,
          ),
          body: SafeArea(
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 520),
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(20, 6, 20, 16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Expanded(
                        child: ListView(
                          key: ValueKey(_step),
                          padding: const EdgeInsets.only(bottom: 12),
                          children: [
                            _banner(
                              slide?.image ?? 'welcome',
                              compact: starting,
                            ),
                            const SizedBox(height: 18),
                            if (!starting) ...[
                              Semantics(
                                label: MaterialLocalizations.of(context)
                                    .tabLabel(
                                      tabIndex: _step,
                                      tabCount: slides.length,
                                    ),
                                child: Row(
                                  children: [
                                    for (
                                      var index = 1;
                                      index <= slides.length;
                                      index++
                                    )
                                      Expanded(
                                        child: Container(
                                          height: 3,
                                          margin: EdgeInsets.only(
                                            right: index == slides.length
                                                ? 0
                                                : 4,
                                          ),
                                          decoration: BoxDecoration(
                                            color: index == _step
                                                ? colors.onSurface
                                                : colors.outlineVariant,
                                            borderRadius: BorderRadius.circular(
                                              2,
                                            ),
                                          ),
                                        ),
                                      ),
                                  ],
                                ),
                              ),
                              const SizedBox(height: 14),
                            ],
                            Semantics(
                              header: true,
                              child: Text(
                                slide?.title ?? s.welcomeTitle,
                                style: theme.textTheme.headlineLarge?.copyWith(
                                  fontWeight: FontWeight.w700,
                                  letterSpacing: -1.1,
                                  height: 1.12,
                                ),
                              ),
                            ),
                            const SizedBox(height: 8),
                            Text(
                              slide?.body ?? s.chooseDownloadEngine,
                              style: theme.textTheme.bodyLarge?.copyWith(
                                color: colors.onSurfaceVariant,
                              ),
                            ),
                            if (starting) ...[
                              const SizedBox(height: 12),
                              RadioGroup<ReaderEngine>(
                                groupValue: _selected,
                                onChanged: (engine) {
                                  if (engine != null &&
                                      !_busy &&
                                      !_progress.isActive) {
                                    setState(() {
                                      _pickedEngine = true;
                                      _selected = engine;
                                    });
                                  }
                                },
                                child: Column(
                                  children: [
                                    for (final engine
                                        in EnginePack.downloadableEngines)
                                      _engineTile(s, engine),
                                  ],
                                ),
                              ),
                              const SizedBox(height: 6),
                              Text(
                                s.downloadStorageSize,
                                style: theme.textTheme.bodySmall,
                              ),
                            ],
                            if (_transfer == _selected &&
                                _progress.state == 'error' &&
                                _progress.message.isNotEmpty)
                              ExpansionTile(
                                title: Text(s.downloadDetails),
                                children: [Text(_progress.message)],
                              ),
                          ],
                        ),
                      ),
                      if (showStatus) ...[
                        _downloadState(s),
                        const SizedBox(height: 8),
                      ],
                      if (starting)
                        FilledButton.icon(
                          key: const Key('welcome-start'),
                          onPressed:
                              _busy ||
                                  (!ready &&
                                      !_progress.isActive &&
                                      widget.createDownloadClient == null)
                              ? null
                              : _startTour,
                          icon: Icon(
                            ready || _progress.isActive
                                ? Icons.arrow_forward
                                : Icons.download,
                          ),
                          label: Text(
                            ready || _progress.isActive
                                ? s.welcomeNext
                                : s.welcomeStartDownload,
                          ),
                        )
                      else
                        Row(
                          children: [
                            TextButton(
                              key: const Key('welcome-back'),
                              onPressed: () => setState(() => _step--),
                              child: Text(s.welcomeBack),
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: FilledButton(
                                key: Key(
                                  last ? 'welcome-continue' : 'welcome-next',
                                ),
                                onPressed: last
                                    ? ready &&
                                              !_busy &&
                                              widget.onContinue != null
                                          ? () => _continue(_selected)
                                          : null
                                    : () => setState(() => _step++),
                                child: Text(
                                  last ? s.welcomeContinue : s.welcomeNext,
                                ),
                              ),
                            ),
                          ],
                        ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
