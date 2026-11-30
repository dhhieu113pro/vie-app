import 'package:material_ui/material_ui.dart';
import 'package:vieneu_app/l10n/strings.dart';
import 'package:vieneu_app/services/playback.dart';

class PlaybackSettingsControls extends StatelessWidget {
  const PlaybackSettingsControls({
    super.key,
    required this.strings,
    required this.playback,
    required this.keyPrefix,
  });

  final AppStrings strings;
  final PlaybackController? playback;
  final String keyPrefix;

  @override
  Widget build(BuildContext context) => Wrap(
    alignment: WrapAlignment.spaceBetween,
    spacing: 12,
    children: [
      Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Flexible(child: Text(strings.speed)),
          const SizedBox(width: 6),
          DropdownButton<double>(
            key: Key('$keyPrefix-speed'),
            value: playback?.speed ?? 1.0,
            items: [
              for (final speed in PlaybackController.speeds)
                DropdownMenuItem(
                  value: speed,
                  child: Text('${speed.toStringAsFixed(2)}x'),
                ),
            ],
            onChanged: playback == null
                ? null
                : (speed) {
                    if (speed != null) playback!.setSpeed(speed);
                  },
          ),
        ],
      ),
      Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Flexible(child: Text(strings.paragraphPause)),
          const SizedBox(width: 6),
          DropdownButton<int>(
            key: Key('$keyPrefix-paragraph-pause'),
            value:
                playback?.paragraphPauseSeconds ??
                PlaybackController.defaultParagraphPauseSeconds,
            items: [
              for (final seconds in PlaybackController.paragraphPauseOptions)
                DropdownMenuItem(value: seconds, child: Text('$seconds s')),
            ],
            onChanged: playback == null
                ? null
                : (seconds) {
                    if (seconds != null) playback!.setParagraphPause(seconds);
                  },
          ),
        ],
      ),
    ],
  );
}
