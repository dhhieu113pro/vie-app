import 'package:material_ui/material_ui.dart';
import 'package:vie_app/l10n/strings.dart';
import 'package:vie_app/services/app_storage.dart';
import 'package:vie_app/services/playback.dart';
import 'package:vie_app/widgets/vie_logo.dart';
import 'package:vie_app/widgets/night_reading.dart';

class StorageScreen extends StatefulWidget {
  const StorageScreen({
    super.key,
    required this.strings,
    required this.storage,
    this.playback,
  });

  final AppStrings strings;
  final AppStorage storage;
  final PlaybackController? playback;

  @override
  State<StorageScreen> createState() => _StorageScreenState();
}

class _StorageScreenState extends State<StorageScreen> {
  late var _usage = _measure();
  bool _busy = false;

  Future<(StorageUsage, Map<ReaderEngine, int>)> _measure() =>
      (widget.storage.measure(), widget.storage.engineSizes()).wait;

  void _refresh() => setState(() => _usage = _measure());

  Future<void> _confirm({
    required String title,
    required String message,
    required String action,
    required String failure,
    required Future<void> Function() run,
  }) async {
    final s = widget.strings;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(title),
        content: Text(message),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: Text(s.cancelEdit),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: Text(action),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted || _busy) return;
    setState(() => _busy = true);
    try {
      await run();
    } catch (error) {
      if (mounted) {
        final message = error is EngineDownloadInProgress
            ? s.deleteEngineDownloading
            : failure;
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(message)));
      }
    } finally {
      if (mounted) {
        setState(() {
          _busy = false;
          _usage = _measure();
        });
      }
    }
  }

  Future<void> _confirmClear() {
    final s = widget.strings;
    final playback = widget.playback;
    final clear = widget.storage.clearGeneratedAudio;
    return _confirm(
      title: s.clearGeneratedAudio,
      message: s.clearGeneratedAudioConfirm,
      action: s.clearGeneratedAudio,
      failure: s.clearGeneratedAudioFailed,
      run: playback == null ? clear : () => playback.clearGeneratedAudio(clear),
    );
  }

  Future<void> _confirmDelete(ReaderEngine engine) {
    final s = widget.strings;
    return _confirm(
      title: s.deleteEngineTitle(engine.label),
      message: s.deleteEngineConfirm,
      action: s.deleteEngine,
      failure: s.deleteEngineFailed,
      run: () => widget.storage.deleteEngine(engine),
    );
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.strings;
    final theme = Theme.of(context);
    return PopScope(
      canPop: !_busy,
      child: Scaffold(
        appBar: AppBar(
          title: BrandedTitle(s.storageTitle),
          actions: [
            IconButton(
              tooltip: s.refreshStorage,
              onPressed: _busy ? null : _refresh,
              icon: const Icon(Icons.refresh),
            ),
            const NightReadingButton(),
          ],
        ),
        body: SafeArea(
          top: false,
          child: FutureBuilder<(StorageUsage, Map<ReaderEngine, int>)>(
            future: _usage,
            builder: (context, snapshot) {
              final usage = snapshot.data?.$1;
              final engines = snapshot.data?.$2;
              return ListView(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
                children: [
                  if (_busy ||
                      snapshot.connectionState == ConnectionState.waiting)
                    const LinearProgressIndicator(),
                  if (snapshot.hasError)
                    ListTile(title: Text(s.storageReadFailed)),
                  ListTile(
                    leading: const Icon(Icons.memory),
                    title: Text(s.engineStorage),
                    subtitle: Text(
                      usage == null ? '—' : _size(usage.engineBytes),
                    ),
                  ),
                  for (final entry
                      in engines?.entries ??
                          const <MapEntry<ReaderEngine, int>>[])
                    ListTile(
                      title: Text(entry.key.label),
                      subtitle: Text(_size(entry.value)),
                      trailing: IconButton(
                        key: Key('storage-delete-${entry.key.modelId}'),
                        tooltip: s.deleteEngineTitle(entry.key.label),
                        icon: const Icon(Icons.delete_outline),
                        onPressed:
                            _busy ||
                                snapshot.connectionState != ConnectionState.done
                            ? null
                            : () => _confirmDelete(entry.key),
                      ),
                    ),
                  ListTile(
                    leading: const Icon(Icons.audio_file_outlined),
                    title: Text(s.generatedAudioStorage),
                    subtitle: Text(
                      usage == null ? '—' : _size(usage.audioBytes),
                    ),
                  ),
                  const SizedBox(height: 12),
                  Align(
                    alignment: AlignmentDirectional.centerStart,
                    child: OutlinedButton.icon(
                      key: const Key('storage-clear-audio'),
                      onPressed:
                          _busy ||
                              snapshot.connectionState !=
                                  ConnectionState.done ||
                              (usage?.audioBytes ?? 0) == 0
                          ? null
                          : _confirmClear,
                      icon: Icon(
                        Icons.delete_outline,
                        color: theme.colorScheme.error,
                      ),
                      label: Text(s.clearGeneratedAudio),
                    ),
                  ),
                ],
              );
            },
          ),
        ),
      ),
    );
  }

  String _size(int bytes) {
    if (bytes < 1000) return '$bytes B';
    if (bytes < 1000000) return '${(bytes / 1000).toStringAsFixed(1)} KB';
    if (bytes < 1000000000) return '${(bytes / 1000000).toStringAsFixed(1)} MB';
    return '${(bytes / 1000000000).toStringAsFixed(2)} GB';
  }
}
