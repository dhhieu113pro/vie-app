import 'package:material_ui/material_ui.dart';
import 'package:vieneu_app/l10n/strings.dart';
import 'package:vieneu_app/services/app_storage.dart';
import 'package:vieneu_app/services/playback.dart';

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
  late Future<StorageUsage> _usage = widget.storage.measure();
  bool _clearing = false;

  void _refresh() => setState(() => _usage = widget.storage.measure());

  Future<void> _confirmClear() async {
    final s = widget.strings;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(s.clearGeneratedAudio),
        content: Text(s.clearGeneratedAudioConfirm),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: Text(s.cancelEdit),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: Text(s.clearGeneratedAudio),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    setState(() => _clearing = true);
    final clear = widget.storage.clearGeneratedAudio;
    try {
      final playback = widget.playback;
      if (playback == null) {
        await clear();
      } else {
        await playback.clearGeneratedAudio(clear);
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(s.clearGeneratedAudioFailed)));
      }
    } finally {
      if (mounted) {
        setState(() {
          _clearing = false;
          _usage = widget.storage.measure();
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.strings;
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(
        title: Text(s.storageTitle),
        actions: [
          IconButton(
            tooltip: s.refreshStorage,
            onPressed: _clearing ? null : _refresh,
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      body: SafeArea(
        top: false,
        child: FutureBuilder<StorageUsage>(
          future: _usage,
          builder: (context, snapshot) {
            final usage = snapshot.data;
            return ListView(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
              children: [
                if (_clearing ||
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
                ListTile(
                  leading: const Icon(Icons.audio_file_outlined),
                  title: Text(s.generatedAudioStorage),
                  subtitle: Text(usage == null ? '—' : _size(usage.audioBytes)),
                ),
                const SizedBox(height: 12),
                Align(
                  alignment: AlignmentDirectional.centerStart,
                  child: OutlinedButton.icon(
                    key: const Key('storage-clear-audio'),
                    onPressed:
                        _clearing ||
                            snapshot.connectionState != ConnectionState.done ||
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
    );
  }

  String _size(int bytes) {
    if (bytes < 1000) return '$bytes B';
    if (bytes < 1000000) return '${(bytes / 1000).toStringAsFixed(1)} KB';
    if (bytes < 1000000000) return '${(bytes / 1000000).toStringAsFixed(1)} MB';
    return '${(bytes / 1000000000).toStringAsFixed(2)} GB';
  }
}
