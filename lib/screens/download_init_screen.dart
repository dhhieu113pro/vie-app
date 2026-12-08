import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:vie_app/l10n/strings.dart';
import 'package:vie_app/services/engine_packs.dart';
import 'package:vie_app/services/model_download.dart';
import 'package:vie_app/widgets/vie_logo.dart';
import 'package:vie_app/widgets/night_reading.dart';

class DownloadInitScreen extends StatefulWidget {
  const DownloadInitScreen({
    super.key,
    required this.locale,
    this.pack,
    this.onCancel,
    this.onBackground,
    this.onDone,
    this.client,
  });

  final Locale locale;
  final EnginePack? pack;
  final VoidCallback? onCancel;
  final VoidCallback? onBackground;
  final VoidCallback? onDone;
  final ModelDownloadClient? client;

  @override
  State<DownloadInitScreen> createState() => _DownloadInitScreenState();
}

class _DownloadInitScreenState extends State<DownloadInitScreen> {
  DownloadStatus _status = const DownloadStatus();
  Timer? _timer;
  bool _polling = false;
  bool _cancelling = false;

  @override
  void initState() {
    super.initState();
    unawaited(_start());
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  Future<void> _start() async {
    final client = widget.client;
    if (client == null) return;
    setState(() => _status = const DownloadStatus());
    try {
      await client.start();
      if (!mounted || _cancelling) return;
      await _poll();
    } on ModelDownloadException catch (error) {
      if (mounted) {
        setState(
          () =>
              _status = DownloadStatus(state: 'error', message: error.message),
        );
      }
    }
  }

  Future<void> _poll() async {
    if (!mounted || _polling || _cancelling) return;
    _polling = true;
    try {
      final status = await widget.client!.status();
      if (!mounted || _cancelling) return;
      setState(() => _status = status);
      if (status.isActive) {
        _timer ??= Timer.periodic(const Duration(seconds: 1), (_) => _poll());
      } else {
        _timer?.cancel();
        _timer = null;
        if (status.state == 'ready') widget.onDone?.call();
      }
    } on ModelDownloadException catch (error) {
      _timer?.cancel();
      _timer = null;
      if (mounted) {
        setState(
          () =>
              _status = DownloadStatus(state: 'error', message: error.message),
        );
      }
    } finally {
      _polling = false;
    }
  }

  Future<void> _cancel() async {
    if (_cancelling) return;
    setState(() => _cancelling = true);
    _timer?.cancel();
    _timer = null;
    try {
      await widget.client?.cancel();
      if (mounted) widget.onCancel?.call();
    } on ModelDownloadException catch (error) {
      if (mounted) {
        setState(
          () =>
              _status = DownloadStatus(state: 'error', message: error.message),
        );
      }
    } finally {
      if (mounted) setState(() => _cancelling = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final strings = AppStrings(widget.locale);
    final theme = Theme.of(context);
    final textTheme = theme.textTheme;
    final pack = widget.pack;
    final total = _status.totalBytes > 0
        ? _status.totalBytes
        : pack?.downloadBytes ?? 0;
    final percent = _status.percent.clamp(0, 100);
    final applying = _status.state == 'applying';
    final interrupted =
        _status.state == 'error' || _status.state == 'cancelled';
    final phase = switch ((_status.state, _status.phase)) {
      ('ready', _) => strings.downloadReady,
      ('error' || 'cancelled', _) => strings.downloadInterrupted,
      ('applying', 'downloaded') => strings.downloadAwaitingInstall,
      ('applying', 'verifying') => strings.downloadVerifying,
      ('applying', _) => strings.downloadExtracting,
      ('downloading', 'resuming') => strings.downloadResuming,
      ('downloading', 'voices') => strings.downloadVoices,
      ('downloading', _) => strings.downloadInProgress,
      _ => strings.downloadConnecting,
    };
    return PopScope(
      canPop: widget.onCancel == null,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) return;
        final background = widget.onBackground;
        if (background != null && _status.isActive && !_cancelling) {
          background();
        } else {
          unawaited(_cancel());
        }
      },
      child: Scaffold(
        appBar: AppBar(
        title: BrandedTitle(strings.downloadModel),
        actions: const [NightReadingButton()],
      ),
        body: SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(
                  child: ListView(
                    children: [
                      Text(
                        pack?.label ?? strings.downloadModel,
                        style: textTheme.headlineMedium,
                      ),
                      if (pack != null)
                        Text(strings.engineUsage(pack.engine), style: textTheme.bodyMedium),
                      const SizedBox(height: 16),
                      Card(
                        margin: EdgeInsets.zero,
                        child: Padding(
                          padding: const EdgeInsets.all(16),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(phase, style: textTheme.titleMedium),
                              const SizedBox(height: 12),
                              LinearProgressIndicator(
                                value: applying ? null : percent / 100,
                                semanticsLabel: phase,
                              ),
                              const SizedBox(height: 10),
                              Text(
                                '$percent% · ${downloadMegabytes(_status.doneBytes)}'
                                '${total > 0 ? ' / ${downloadMegabytes(total)}' : ''} MB',
                                style: textTheme.bodyMedium,
                              ),
                            ],
                          ),
                        ),
                      ),
                      if (_status.currentFile.isNotEmpty && pack == null)
                        Text(_status.currentFile, style: textTheme.bodySmall),
                      for (final file
                          in _status.files ?? const <DownloadFileStatus>[])
                        Text(file.path, style: textTheme.bodySmall),
                      if (_status.message.isNotEmpty)
                        if (interrupted && pack != null)
                          ExpansionTile(
                            title: Text(strings.downloadDetails),
                            children: [Text(_status.message)],
                          )
                        else
                          Padding(
                            padding: const EdgeInsets.only(top: 12),
                            child: Text(_status.message),
                          ),
                    ],
                  ),
                ),
                if (interrupted)
                  FilledButton(
                    key: const Key('download-retry'),
                    onPressed: _cancelling ? null : _start,
                    child: Text(
                      pack == null
                          ? strings.voiceRetry
                          : strings.downloadResume,
                    ),
                  )
                else if (widget.onBackground != null && _status.isActive)
                  FilledButton(
                    onPressed: _cancelling ? null : widget.onBackground,
                    child: Text(strings.downloadBackground),
                  ),
                TextButton(
                  key: const Key('download-cancel'),
                  onPressed: _cancelling ? null : _cancel,
                  child: Text(
                    pack != null && _status.isActive
                        ? strings.downloadPause
                        : strings.cancelDownload,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
