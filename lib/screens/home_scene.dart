import 'package:material_ui/material_ui.dart';
import 'package:vie_app/app_brand.dart';
import 'package:vie_app/l10n/strings.dart';
import 'package:vie_app/services/engine_packs.dart';
import 'package:vie_app/services/playback.dart';
import 'package:vie_app/widgets/document_text_editor.dart';
import 'package:vie_app/widgets/playback_settings_controls.dart';
import 'package:vie_app/widgets/voice_avatar.dart';
import 'package:vie_app/widgets/vie_logo.dart';
import 'package:vie_app/widgets/night_reading.dart';

class HomeScene extends StatefulWidget {
  const HomeScene({
    super.key,
    required this.locale,
    required this.onOpenVoices,
    this.onPlayText,
    this.onContinueListening,
    this.onSelectEngine,
    this.playback,
  });

  final Locale locale;
  final VoidCallback onOpenVoices;
  final VoidCallback? onContinueListening;
  final Future<void> Function(String)? onPlayText;
  final ValueChanged<ReaderEngine>? onSelectEngine;
  final PlaybackController? playback;

  @override
  State<HomeScene> createState() => _HomeSceneState();
}

class _HomeSceneState extends State<HomeScene> {
  final _draft = TextEditingController();
  bool _starting = false;

  @override
  void dispose() {
    _draft.dispose();
    super.dispose();
  }

  Future<void> _play(Future<void> Function(String) play) async {
    if (_starting) return;
    FocusScope.of(context).unfocus();
    setState(() => _starting = true);
    try {
      await play(_draft.text);
    } finally {
      if (mounted) setState(() => _starting = false);
    }
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: Listenable.merge([widget.playback, _draft]),
    builder: (context, _) => _content(context),
  );

  Widget _content(BuildContext context) {
    final s = AppStrings(widget.locale);
    final theme = Theme.of(context);
    final engine = widget.playback?.readerEngine;
    final switching = widget.playback?.isSwitchingEngine ?? false;
    final voice = widget.playback?.voiceDisplayName ?? '';
    final play = widget.onPlayText;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Expanded(
          child: ListView(
            keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
            children: [
              NightReadingTitle(
                child: BrandedTitle(
                  appTitle,
                  style: theme.textTheme.headlineMedium,
                  logoSize: 40,
                  maxLines: 2,
                ),
              ),
              if (widget.playback?.playbackTitle case final title?) ...[
                const SizedBox(height: 16),
                Card(
                  margin: EdgeInsets.zero,
                  color: theme.brightness == Brightness.light
                      ? theme.colorScheme.surfaceContainerHigh
                      : theme.colorScheme.primaryContainer,
                  child: ListTile(
                    key: const Key('home-continue'),
                    leading: const Icon(Icons.headphones),
                    title: Text(s.continueListening),
                    subtitle: Text(
                      title,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                    trailing: const Icon(Icons.arrow_forward),
                    onTap: widget.onContinueListening,
                  ),
                ),
              ],
              const SizedBox(height: 12),
              Card(
                margin: EdgeInsets.zero,
                child: Column(
                  children: [
                    PopupMenuButton<ReaderEngine>(
                      key: const Key('reader-engine'),
                      tooltip: s.readerEnginePicker,
                      enabled: !switching && widget.onSelectEngine != null,
                      onSelected: widget.onSelectEngine,
                      itemBuilder: (_) => [
                        for (final choice in EnginePack.downloadableEngines)
                          CheckedPopupMenuItem(
                            key: Key('reader-engine-${choice.name}'),
                            value: choice,
                            checked: choice == engine,
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(s.engineWithLanguage(choice)),
                                if (choice == ReaderEngine.supertonic)
                                  Text(
                                    s.engineUsage(choice),
                                    style: Theme.of(context).textTheme.bodySmall,
                                  ),
                              ],
                            ),
                          ),
                      ],
                      child: ListTile(
                        dense: true,
                        leading: const Icon(Icons.language),
                        title: Text(s.readerEnginePicker),
                        subtitle: Text(
                          switching
                              ? s.switchingEngine
                              : engine == null
                              ? s.readerLanguageChip
                              : s.engineWithLanguage(engine),
                        ),
                        trailing: const Icon(Icons.expand_more),
                      ),
                    ),
                    const Divider(height: 1, indent: 56, endIndent: 16),
                    ListTile(
                      key: const Key('reader-voice'),
                      dense: true,
                      leading: VoiceAvatar(
                        file: widget.playback?.voiceAvatarFile,
                        asset: widget.playback?.voiceAvatarAsset,
                      ),
                      title: Text(s.voicePicker),
                      subtitle: voice.isEmpty ? null : Text(voice),
                      trailing: const Icon(Icons.chevron_right),
                      onTap: switching ? null : widget.onOpenVoices,
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 8),
              Card(
                margin: EdgeInsets.zero,
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  child: PlaybackSettingsControls(
                    strings: s,
                    playback: widget.playback,
                    keyPrefix: 'home',
                  ),
                ),
              ),
              const SizedBox(height: 12),
              DocumentTextEditor(
                strings: s,
                controller: _draft,
                fieldKey: const Key('home-text'),
                copyKey: const Key('home-editor-copy'),
                pasteKey: const Key('home-editor-paste'),
                clearKey: const Key('home-editor-clear'),
                label: s.documentText,
                hint: s.readerHint,
                minLines: 6,
                maxLines: 10,
              ),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
          child: FilledButton.icon(
            key: const Key('home-play'),
            style: FilledButton.styleFrom(minimumSize: const Size(0, 48)),
            onPressed:
                play == null ||
                    switching ||
                    _starting ||
                    _draft.text.trim().isEmpty
                ? null
                : () => _play(play),
            icon: const Icon(Icons.play_arrow),
            label: Text(s.playDocument),
          ),
        ),
      ],
    );
  }
}
