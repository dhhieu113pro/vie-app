import 'dart:async';
import 'dart:io';

import 'package:just_audio/just_audio.dart';
import 'package:material_ui/material_ui.dart';

import '../services/cit_playback.dart';
import '../services/voice_clone.dart';
import 'create_voice_screen.dart';
import 'package:vie_app/widgets/vie_logo.dart';
import 'package:vie_app/widgets/night_reading.dart';

class VoiceCloneScreen extends StatefulWidget {
  const VoiceCloneScreen({
    super.key,
    required this.locale,
    required this.client,
    this.onSelect,
    this.onDelete,
  });

  final Locale locale;
  final VoiceCloneClient client;
  final ValueChanged<SavedVoice>? onSelect;
  final ValueChanged<SavedVoice>? onDelete;

  @override
  State<VoiceCloneScreen> createState() => _VoiceCloneScreenState();
}

class _VoiceCloneScreenState extends State<VoiceCloneScreen> {
  late var _voices = _load();
  AudioPlayer? _player;
  SavedVoice? _playing;
  bool _previewReady = false;

  Future<(String?, List<SavedVoice>)> _load() async =>
      (await widget.client.activeModel(), await widget.client.list());

  void _refresh() {
    setState(() {
      _voices = _load();
    });
  }

  Future<void> _create(String model) async {
    final saved = await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (_) => CreateVoiceScreen(
          locale: widget.locale,
          client: widget.client,
          model: model,
        ),
      ),
    );
    if (mounted && saved == true) _refresh();
  }

  void _error(Object error, String message) {
    if (!mounted) return;
    final detail = error is PlaybackException ? ' ${error.message}' : '';
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text('$message$detail')));
  }

  Future<void> _preview(SavedVoice voice) async {
    if (_playing != null) {
      try {
        await _player?.stop();
      } catch (error) {
        _error(error, 'Không dừng được giọng mẫu.');
      }
      return;
    }
    setState(() => _playing = voice);
    Directory? temp;
    try {
      temp = await Directory.systemTemp.createTemp('huhi-preview-');
      final wav = File('${temp.path}/preview.wav');
      await widget.client.preview(voice, wav);
      if (!mounted) return;
      final player = _player ??= AudioPlayer();
      await player.setFilePath(wav.path);
      if (!mounted) return;
      setState(() => _previewReady = true);
      await player.play();
    } catch (error) {
      _error(error, 'Không phát được giọng mẫu.');
    } finally {
      if (temp != null) {
        try {
          await temp.delete(recursive: true);
        } on FileSystemException {
          // The OS may already have cleared the temporary directory.
        }
      }
      if (mounted) {
        setState(() {
          _playing = null;
          _previewReady = false;
        });
      }
    }
  }

  Future<void> _delete(SavedVoice voice) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialog) => AlertDialog(
        title: Text('Xóa giọng ${voice.name}?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialog, false),
            child: const Text('Hủy'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(dialog, true),
            child: const Text('Xóa'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    try {
      await widget.client.delete(voice);
      if (!mounted) return;
      widget.onDelete?.call(voice);
      _refresh();
    } catch (error) {
      _error(error, 'Không xóa được giọng.');
    }
  }

  @override
  void dispose() {
    unawaited(_player?.dispose());
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: const BrandedTitle('Giọng của tôi'),
      actions: [
            const NightReadingButton(),
        IconButton(
          key: const Key('voice-clone-tips'),
          tooltip: 'Mẹo thu âm',
          onPressed: () => showModalBottomSheet<void>(
            context: context,
            builder: (sheet) => SafeArea(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Mẹo thu âm chuẩn',
                      style: Theme.of(sheet).textTheme.titleLarge,
                    ),
                    const SizedBox(height: 8),
                    const Text(
                      'Chọn phòng yên tĩnh. Giữ micrô cách miệng khoảng 15 cm và đọc rõ trong 5–8 giây.',
                    ),
                    TextButton(
                      key: const Key('voice-clone-tips-done'),
                      onPressed: () => Navigator.pop(sheet),
                      child: const Text('Đã hiểu'),
                    ),
                  ],
                ),
              ),
            ),
          ),
          icon: const Icon(Icons.info_outline),
        ),
      ],
    ),
    body: SafeArea(
      child: FutureBuilder<(String?, List<SavedVoice>)>(
        future: _voices,
        builder: (context, snapshot) {
          if (snapshot.connectionState != ConnectionState.done) {
            return const Center(child: CircularProgressIndicator());
          }
          if (snapshot.hasError) {
            return Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Text('Không tải được danh sách giọng.'),
                  TextButton(onPressed: _refresh, child: const Text('Thử lại')),
                ],
              ),
            );
          }
          final (model, voices) = snapshot.requireData;
          return ListView(
            padding: const EdgeInsets.all(16),
            children: [
              FilledButton.icon(
                onPressed: VoiceCloneClient.supports(model) && _playing == null
                    ? () => _create(model!)
                    : null,
                icon: const Icon(Icons.add),
                label: const Text('Tạo giọng mới'),
              ),
              if (!VoiceCloneClient.supports(model))
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 12),
                  child: Text(
                    'Chọn bộ đọc VieNeu để tạo và nghe thử giọng nhân bản.',
                  ),
                ),
              if (voices.isEmpty)
                const ListTile(title: Text('Chưa có giọng đã tạo.')),
              for (final voice in voices)
                ListTile(
                  title: Text(voice.name),
                  subtitle: Text(
                    voice.model == VoiceCloneClient.nano
                        ? 'VieNeu Nano'
                        : 'VieNeu Turbo',
                  ),
                  onTap:
                      voice.model != model ||
                          widget.onSelect == null ||
                          _playing != null
                      ? null
                      : () => widget.onSelect!(voice),
                  trailing: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (_playing == voice && !_previewReady)
                        const Padding(
                          padding: EdgeInsets.all(14),
                          child: SizedBox.square(
                            dimension: 18,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          ),
                        )
                      else
                        IconButton(
                          tooltip: _playing == voice ? 'Dừng phát' : 'Nghe thử',
                          icon: Icon(
                            _playing == voice ? Icons.stop : Icons.play_arrow,
                          ),
                          onPressed:
                              voice.model != model ||
                                  (_playing != null && _playing != voice)
                              ? null
                              : () => _preview(voice),
                        ),
                      IconButton(
                        tooltip: 'Xóa giọng',
                        icon: const Icon(Icons.delete_outline),
                        onPressed: _playing != null
                            ? null
                            : () => _delete(voice),
                      ),
                    ],
                  ),
                ),
            ],
          );
        },
      ),
    ),
  );
}
