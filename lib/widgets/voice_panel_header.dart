import 'package:material_ui/material_ui.dart';
import 'package:vie_app/l10n/strings.dart';
import 'package:vie_app/services/playback.dart';
import 'package:vie_app/theme/design_tokens.dart';

/// Reading speeds and the way to other engines, above the panel's voices.
class VoicePanelHeader extends StatelessWidget {
  const VoicePanelHeader({
    super.key,
    required this.strings,
    required this.playback,
    required this.onSpeed,
    required this.onMore,
  });

  final AppStrings strings;
  final PlaybackController playback;
  final ValueChanged<double> onSpeed;
  final VoidCallback onMore;

  static String speedLabel(double speed) =>
      '${speed.toString().replaceFirst(RegExp(r'\.0$'), '')}x';

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(16, 20, 8, 0),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(strings.speed, style: AppType.labelLg),
        const SizedBox(height: 4),
        Wrap(
          spacing: 8,
          children: [
            for (final speed in PlaybackController.speeds)
              ChoiceChip(
                key: ValueKey(speed),
                label: Text(speedLabel(speed)),
                showCheckmark: false,
                selected: speed == playback.speed,
                onSelected: (_) => onSpeed(speed),
              ),
          ],
        ),
        const SizedBox(height: 8),
        SizedBox(
          width: double.infinity,
          child: Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Text(strings.tabVoices, style: AppType.labelLg),
              TextButton(
                key: const Key('voice-panel-more'),
                onPressed: onMore,
                child: Text(strings.moreVoices),
              ),
            ],
          ),
        ),
      ],
    ),
  );
}
