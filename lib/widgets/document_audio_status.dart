import 'package:material_ui/material_ui.dart';
import 'package:vie_app/data/library.dart';
import 'package:vie_app/l10n/strings.dart';
import 'package:vie_app/services/playback.dart';

class DocumentAudioStatus extends StatefulWidget {
  const DocumentAudioStatus({
    super.key,
    required this.document,
    required this.playback,
    required this.strings,
  });

  final LibraryBook document;
  final PlaybackController? playback;
  final AppStrings strings;

  @override
  State<DocumentAudioStatus> createState() => _DocumentAudioStatusState();
}

class _DocumentAudioStatusState extends State<DocumentAudioStatus> {
  Future<DocumentAudioProgress>? _cached;
  Object? _profile;
  DocumentAudioState? _active;

  @override
  void initState() {
    super.initState();
    _update();
  }

  @override
  void didUpdateWidget(covariant DocumentAudioStatus oldWidget) {
    super.didUpdateWidget(oldWidget);
    _update(
      reset:
          oldWidget.document.text != widget.document.text ||
          oldWidget.playback != widget.playback,
    );
  }

  void _update({bool reset = false}) {
    final playback = widget.playback;
    final book = widget.document;
    final active = playback?.activeDocumentAudio(book.title, book.text);
    final profile = playback?.documentAudioProfile;
    if (reset || active != _active || profile != _profile) _cached = null;
    _active = active;
    _profile = profile;
    if (active == null)
      _cached ??= playback?.cachedDocumentAudioProgress(book.text);
  }

  @override
  Widget build(BuildContext context) => FutureBuilder<DocumentAudioProgress>(
    future: _cached,
    builder: (context, snapshot) {
      final progress = _active != null
          ? widget.playback?.documentAudioProgress
          : snapshot.connectionState == ConnectionState.done
          ? snapshot.data
          : null;
      final state = _active ?? progress?.state ?? DocumentAudioState.idle;
      return Row(
        children: [
          DocumentAudioStatusIcon(state: state, strings: widget.strings),
          if (progress != null && progress.total > 0) ...[
            const SizedBox(width: 4),
            Flexible(
              child: DocumentAudioProgressLabel(
                progress: progress,
                strings: widget.strings,
              ),
            ),
          ],
        ],
      );
    },
  );
}

class DocumentAudioProgressLabel extends StatelessWidget {
  const DocumentAudioProgressLabel({
    super.key,
    required this.progress,
    required this.strings,
  });

  final DocumentAudioProgress progress;
  final AppStrings strings;

  @override
  Widget build(BuildContext context) => Text(
    strings.documentAudioProgress(progress.finished, progress.total),
    style: Theme.of(context).textTheme.bodySmall,
    maxLines: 1,
    overflow: TextOverflow.ellipsis,
  );
}

class DocumentAudioStatusIcon extends StatelessWidget {
  const DocumentAudioStatusIcon({
    super.key,
    required this.state,
    required this.strings,
  });

  final DocumentAudioState state;
  final AppStrings strings;

  @override
  Widget build(BuildContext context) {
    final (icon, label) = switch (state) {
      DocumentAudioState.idle => (
        Icons.radio_button_unchecked,
        strings.audioNotGenerated,
      ),
      DocumentAudioState.queued => (Icons.schedule, strings.audioQueued),
      DocumentAudioState.generating => (
        Icons.hourglass_top,
        strings.audioGenerating,
      ),
      DocumentAudioState.partial => (
        Icons.timelapse,
        strings.audioPartiallyGenerated,
      ),
      DocumentAudioState.ready => (Icons.task_alt, strings.audioReady),
    };
    final colors = Theme.of(context).colorScheme;
    return Tooltip(
      message: label,
      child: Icon(
        icon,
        size: 16,
        color: state == DocumentAudioState.idle
            ? colors.onSurfaceVariant
            : colors.primary,
      ),
    );
  }
}
