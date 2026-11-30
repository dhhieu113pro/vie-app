import 'package:material_ui/material_ui.dart';
import 'package:vie_app/l10n/strings.dart';
import 'package:vie_app/services/playback.dart';
import 'package:vie_app/theme/app_palette.dart';
import 'package:vie_app/theme/design_tokens.dart';
import 'package:vie_app/widgets/document_audio_status.dart';
import 'package:vie_app/widgets/document_updated_at.dart';
import 'package:vie_app/widgets/playback_progress.dart';
import 'package:vie_app/widgets/voice_avatar.dart';

/// Persistent active-session bar floating above the bottom tab bar (Stitch).
class MiniPlayer extends StatelessWidget {
  const MiniPlayer({
    super.key,
    required this.onOpenPlayer,
    this.playback,
    this.documentUpdatedAt,
    this.locale = const Locale('vi'),
  });

  final VoidCallback onOpenPlayer;
  final PlaybackController? playback;
  final DateTime? Function()? documentUpdatedAt;
  final Locale locale;

  @override
  Widget build(BuildContext context) {
    final controller = playback;
    final strings = AppStrings(locale);
    if (controller == null) {
      return _bar(
        context,
        'Truyện Kiều - Chương 1',
        'Giọng Nam Bắc 1.0x',
        strings,
      );
    }
    return ListenableBuilder(
      listenable: controller,
      builder: (context, _) {
        final section = controller.active?.text ?? controller.title;
        final voice = controller.voiceDisplayName;
        final preparing =
            controller.isPreparing &&
            controller.duration == Duration.zero &&
            !controller.isBuffering;
        final status = _status(controller, strings);
        return _bar(
          context,
          section.isEmpty ? strings.noReadingTitle : section,
          preparing
              ? voice
              : voice.isEmpty
              ? status
              : '$voice · $status',
          strings,
          portrait: voice.isEmpty
              ? null
              : VoiceAvatar(
                  file: controller.voiceAvatarFile,
                  asset: controller.voiceAvatarAsset,
                  radius: 18,
                ),
          preparing: preparing,
        );
      },
    );
  }

  String _status(PlaybackController controller, AppStrings strings) {
    if (controller.playbackBufferProgress case final progress?) {
      return '${strings.playbackBufferingShort} ${progress.ready}/${progress.target}';
    }
    if (controller.duration == Duration.zero) {
      return strings.noPlaybackAudio;
    }
    if (!controller.isPreparing && controller.position >= controller.duration) {
      return strings.playbackFinished;
    }
    return controller.isPlaying ? strings.nowPlaying : strings.playbackPaused;
  }

  Widget _bar(
    BuildContext context,
    String title,
    String subtitle,
    AppStrings strings, {
    Widget? portrait,
    bool preparing = false,
  }) {
    final colors = Theme.of(context).colorScheme;
    final p = AppPalette.of(context);
    return Container(
      margin: const EdgeInsets.fromLTRB(16, 0, 16, 4),
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 2),
      decoration: BoxDecoration(
        color: colors.surface,
        borderRadius: BorderRadius.circular(20),
        boxShadow: const [
          BoxShadow(
            color: Color(0x14111111),
            blurRadius: 24,
            offset: Offset(0, 8),
          ),
        ],
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          GestureDetector(
            key: const Key('mini-player-bar'),
            onTap: onOpenPlayer,
            behavior: HitTestBehavior.opaque,
            child: Row(
              children: [
                portrait ??
                    Container(
                      width: 36,
                      height: 36,
                      decoration: BoxDecoration(
                        color: p.primaryContainer,
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Icon(
                        Icons.menu_book,
                        size: 18,
                        color: p.onPrimaryContainer,
                      ),
                    ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontFamily: AppType.fontFamily,
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                          color: colors.onSurface,
                        ),
                      ),
                      Row(
                        children: [
                          if (preparing)
                            DocumentAudioStatusIcon(
                              state: DocumentAudioState.generating,
                              strings: strings,
                            )
                          else
                            Icon(
                              Icons.circle,
                              size: 6,
                              color: p.onTertiaryContainer,
                            ),
                          if (subtitle.isNotEmpty) ...[
                            const SizedBox(width: 4),
                            Expanded(
                              child: Text(
                                subtitle,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontFamily: AppType.fontFamily,
                                  fontSize: 11,
                                  color: colors.onSurfaceVariant,
                                ),
                              ),
                            ),
                          ],
                        ],
                      ),
                      if (documentUpdatedAt?.call() case final date?)
                        DocumentUpdatedAt(date: date, strings: strings),
                    ],
                  ),
                ),
                SizedBox(
                  width: 28,
                  height: 32,
                  child: IconButton(
                    key: const Key('mini-replay'),
                    icon: const Icon(Icons.replay_10, size: 18),
                    color: colors.onSurfaceVariant,
                    padding: EdgeInsets.zero,
                    onPressed: () {
                      final p = playback;
                      if (p != null) {
                        p.seek(p.position - const Duration(seconds: 10));
                      }
                    },
                  ),
                ),
                Container(
                  width: 34,
                  height: 34,
                  decoration: BoxDecoration(
                    color: p.primary,
                    shape: BoxShape.circle,
                  ),
                  child: IconButton(
                    key: const Key('mini-play'),
                    icon: Icon(
                      playback?.isPlaying ?? false
                          ? Icons.pause
                          : Icons.play_arrow,
                      size: 20,
                      color: p.onPrimary,
                    ),
                    tooltip: playback?.isPlaying ?? false
                        ? strings.pauseDocument
                        : strings.playDocument,
                    padding: EdgeInsets.zero,
                    onPressed: playback == null
                        ? onOpenPlayer
                        : () => playback!.toggle(),
                  ),
                ),
                SizedBox(
                  width: 28,
                  height: 32,
                  child: IconButton(
                    key: const Key('mini-next'),
                    icon: const Icon(Icons.skip_next, size: 18),
                    color: colors.onSurfaceVariant,
                    padding: EdgeInsets.zero,
                    onPressed: () => playback?.next(),
                  ),
                ),
                if (playback != null)
                  SizedBox.square(
                    dimension: 48,
                    child: IconButton(
                      key: const Key('mini-close'),
                      icon: const Icon(Icons.close, size: 22),
                      tooltip: strings.stopPlayback,
                      color: colors.onSurface,
                      padding: EdgeInsets.zero,
                      onPressed: playback?.stop,
                    ),
                  ),
              ],
            ),
          ),
          PlaybackProgress(playback: playback, strings: strings, compact: true),
        ],
      ),
    );
  }
}
