import 'package:material_ui/material_ui.dart';
import 'package:vie_app/l10n/strings.dart';
import 'package:vie_app/services/playback.dart';
import 'package:vie_app/theme/app_palette.dart';
import 'package:vie_app/theme/design_tokens.dart';
import 'package:vie_app/widgets/document_audio_status.dart';

/// The same document timeline drives both player sizes.
class PlaybackProgress extends StatefulWidget {
  const PlaybackProgress({
    super.key,
    required this.playback,
    required this.strings,
    this.compact = false,
  });

  final PlaybackController? playback;
  final AppStrings strings;
  final bool compact;

  @override
  State<PlaybackProgress> createState() => _PlaybackProgressState();
}

class _PlaybackProgressState extends State<PlaybackProgress> {
  double? _dragValue;
  Duration? _dragDuration;

  String _clock(Duration d) =>
      '${d.inMinutes.toString().padLeft(2, '0')}:'
      '${(d.inSeconds % 60).toString().padLeft(2, '0')}';

  @override
  Widget build(BuildContext context) {
    final playback = widget.playback;
    final compact = widget.compact;
    final position = playback?.position ?? Duration.zero;
    final duration = playback?.duration ?? Duration.zero;
    final value = duration.inMilliseconds == 0
        ? 0.0
        : position.inMilliseconds / duration.inMilliseconds;
    final enabled = duration > Duration.zero;
    final colors = Theme.of(context).colorScheme;
    final p = AppPalette.of(context);
    Duration at(double fraction) => Duration(
      milliseconds: (fraction * (_dragDuration ?? duration).inMilliseconds)
          .round(),
    );

    final elapsed = _dragValue == null ? position : at(_dragValue!);
    final clockStyle = AppType.labelSm.copyWith(
      color: compact ? colors.onSurfaceVariant : p.outline,
      fontFeatures: const [FontFeature.tabularFigures()],
    );
    // Its own node: Flutter's semantics break when the slider turns on or off
    // behind an open sheet.
    final slider = Semantics(
      container: true,
      child: Slider(
        key: compact ? const Key('mini-seek') : null,
        value: (_dragValue ?? value).clamp(0.0, 1.0),
        onChangeStart: enabled ? (_) => _dragDuration = duration : null,
        onChanged: enabled ? (value) => setState(() => _dragValue = value) : null,
        onChangeEnd: enabled
            ? (value) {
                playback?.seek(at(value));
                setState(() {
                  _dragValue = null;
                  _dragDuration = null;
                });
              }
            : null,
        activeColor: compact ? colors.onSurface : p.primary,
        inactiveColor: p.outlineVariant,
        semanticFormatterCallback: compact ? (value) => _clock(at(value)) : null,
      ),
    );

    if (compact) {
      return Row(
        children: [
          Text(_clock(elapsed), style: clockStyle),
          Expanded(
            child: SizedBox(
              height: 36,
              child: SliderTheme(
                data: SliderTheme.of(context).copyWith(
                  trackHeight: 2,
                  thumbShape: const RoundSliderThumbShape(
                    enabledThumbRadius: 5,
                  ),
                  overlayShape: const RoundSliderOverlayShape(
                    overlayRadius: 14,
                  ),
                ),
                child: slider,
              ),
            ),
          ),
          Text(_clock(duration), style: clockStyle),
        ],
      );
    }

    return Column(
      children: [
        slider,
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(_clock(elapsed), style: clockStyle),
            Text(_clock(duration), style: clockStyle),
          ],
        ),
        if (playback?.playbackBufferProgress case final progress?)
          Semantics(
            liveRegion: true,
            child: Text(
              widget.strings.bufferingProgress(progress.ready, progress.target),
              textAlign: TextAlign.center,
              style: AppType.labelSm,
            ),
          )
        else if (playback?.isPreparing ?? false)
          DocumentAudioStatusIcon(
            state: DocumentAudioState.generating,
            strings: widget.strings,
          )
        else if (playback != null && playback.message.isNotEmpty)
          Text(playback.message, maxLines: 2, overflow: TextOverflow.ellipsis),
      ],
    );
  }
}
