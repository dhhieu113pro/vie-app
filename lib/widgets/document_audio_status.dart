import 'package:material_ui/material_ui.dart';
import 'package:vieneu_app/data/library.dart';
import 'package:vieneu_app/l10n/strings.dart';
import 'package:vieneu_app/services/playback.dart';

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
  Future<bool>? _cached;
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
    if (active == null) _cached ??= playback?.hasCachedDocumentAudio(book.text);
  }

  @override
  Widget build(BuildContext context) => FutureBuilder<bool>(
    future: _cached,
    builder: (context, snapshot) {
      final state =
          _active ??
          (snapshot.data == true
              ? DocumentAudioState.ready
              : DocumentAudioState.idle);
      return DocumentAudioStatusIcon(state: state, strings: widget.strings);
    },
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
      DocumentAudioState.idle => (Icons.radio_button_unchecked, strings.audioNotGenerated),
      DocumentAudioState.queued => (Icons.schedule, strings.audioQueued),
      DocumentAudioState.generating => (
        Icons.hourglass_top,
        strings.audioGenerating,
      ),
      DocumentAudioState.ready => (
        Icons.task_alt,
        strings.audioReady,
      ),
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
