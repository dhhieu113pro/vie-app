import 'package:flutter/rendering.dart' show RenderAbstractViewport;
import 'package:material_ui/material_ui.dart';
import 'package:vie_app/app_brand.dart';
import 'package:vie_app/data/library.dart';
import 'package:vie_app/l10n/strings.dart';
import 'package:vie_app/services/playback.dart';
import 'package:vie_app/theme/app_palette.dart';
import 'package:vie_app/theme/design_tokens.dart';
import 'package:vie_app/widgets/audio_export_dialog.dart';
import 'package:vie_app/widgets/document_audio_status.dart';
import 'package:vie_app/widgets/document_updated_at.dart';
import 'package:vie_app/widgets/playback_progress.dart';
import 'package:vie_app/widgets/section_status.dart';
import 'package:vie_app/widgets/voice_avatar.dart';
import 'package:vie_app/widgets/vie_logo.dart';

/// Stitch "Text Reader - Active Playback" as a full-screen, minimizable player.
class PlayerScreen extends StatelessWidget {
  const PlayerScreen({
    super.key,
    required this.locale,
    this.onMinimize,
    this.onEdit,
    this.onOpenVoices,
    this.playback,
    this.documentUpdatedAt,
    this.document,
  });

  final Locale locale;
  final VoidCallback? onMinimize;
  final VoidCallback? onEdit;
  final VoidCallback? onOpenVoices;
  final PlaybackController? playback;
  final DateTime? Function()? documentUpdatedAt;
  final LibraryBook? Function()? document;

  @override
  Widget build(BuildContext context) {
    final s = AppStrings(locale);
    final theme = Theme.of(context);
    final p = AppPalette.of(context);
    final playback = this.playback;
    if (playback == null) return _scaffold(context, s, theme, p);
    return ListenableBuilder(
      listenable: playback,
      builder: (context, _) => _scaffold(context, s, theme, p),
    );
  }

  Widget _scaffold(
    BuildContext context,
    AppStrings s,
    ThemeData theme,
    AppPalette p,
  ) {
    final book = document?.call();
    final hasParts = playback != null && book != null && book.parts.length > 1;
    return Scaffold(
      backgroundColor: theme.scaffoldBackgroundColor,
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _header(context, s, p),
              if (hasParts) _partPicker(context, s, book),
              const SizedBox(height: 10),
              Expanded(
                child: _SectionList(
                  key: ValueKey(playback?.documentPart),
                  playback: playback,
                  activeIndex: playback?.activeIndex ?? -1,
                  strings: s,
                ),
              ),
              const Divider(height: 1),
              _playbackOptions(s),
              const SizedBox(height: 8),
              PlaybackProgress(playback: playback, strings: s),
              const SizedBox(height: 6),
              _controls(s, p),
              if (hasParts && playback?.documentPart != null)
                _nextPartButton(context, s, book),
            ],
          ),
        ),
      ),
    );
  }

  Widget _header(BuildContext context, AppStrings s, AppPalette p) => Row(
    children: [
      SizedBox(
        width: 32,
        height: 32,
        child: IconButton(
          key: const Key('player-minimize'),
          icon: const Icon(Icons.keyboard_arrow_down, size: 24),
          color: p.primary,
          padding: EdgeInsets.zero,
          onPressed: onMinimize,
        ),
      ),
      const SizedBox(width: 6),
      const VieLogo(),
      const SizedBox(width: 8),
      Expanded(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              playback?.playerTitle ?? appName,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: AppType.headlineSm,
            ),
            if (playback?.isBuffering != true &&
                (playback?.playbackTitle != null ||
                    playback?.hasDocumentForPlayer != true))
              Text(
                playback?.isPlaying == true ? s.nowPlaying : s.playbackPaused,
                style: AppType.labelSm.copyWith(color: p.inkSoft),
              ),
            if (playback case final current? when current.hasDocumentForPlayer)
              DocumentAudioProgressLabel(
                progress: current.documentAudioProgress,
                strings: s,
              ),
            if (documentUpdatedAt?.call() case final date?)
              DocumentUpdatedAt(date: date, strings: s),
          ],
        ),
      ),
      if (onEdit != null && playback?.hasDocumentForPlayer == true)
        IconButton(
          key: const Key('player-edit'),
          tooltip: s.editDocument,
          icon: const Icon(Icons.edit_outlined),
          onPressed: onEdit,
        ),
      IconButton(
        key: const Key('player-export'),
        tooltip: playback?.isPreparing == true
            ? s.preparingAudio
            : s.exportAudio,
        icon: playback?.isExporting == true
            ? const SizedBox.square(
                dimension: 20,
                child: CircularProgressIndicator(strokeWidth: 2),
              )
            : const Icon(Icons.outbox_outlined),
        onPressed: playback?.canExport == true
            ? () => showAudioExportDialog(
                context,
                s,
                canExportParagraphs: playback!.canExportParagraphs,
                export: (separate, destination) => playback!.exportAudio(
                  separate: separate,
                  destination: destination,
                ),
              )
            : null,
      ),
    ],
  );

  Widget _partPicker(BuildContext context, AppStrings s, LibraryBook book) {
    final player = playback!;
    final selected = player.documentPart;
    final isPdf = book.format == 'pdf';
    String label(DocumentPart part) => part.title.isEmpty
        ? s.documentPartNumber(part.number, isPdf: isPdf)
        : part.title;

    return Align(
      alignment: Alignment.centerLeft,
      child: PopupMenuButton<int>(
        key: const Key('player-document-parts'),
        tooltip: isPdf ? s.documentPages : s.documentChapters,
        initialValue: selected == null ? 0 : book.parts.indexOf(selected) + 1,
        enabled: !player.isSwitchingEngine && !player.isExporting,
        onSelected: (choice) => _selectPart(
          context,
          book,
          choice == 0 ? null : book.parts[choice - 1],
        ),
        itemBuilder: (_) => [
          PopupMenuItem(value: 0, child: Text(s.fullDocument)),
          for (final (index, part) in book.parts.indexed)
            PopupMenuItem(value: index + 1, child: Text(label(part))),
        ],
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 48),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Flexible(
                child: Text(
                  selected == null ? s.fullDocument : label(selected),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              const Icon(Icons.arrow_drop_down),
            ],
          ),
        ),
      ),
    );
  }

  Widget _nextPartButton(BuildContext context, AppStrings s, LibraryBook book) {
    final player = playback!;
    final next = player.nextDocumentPart;
    return Align(
      alignment: AlignmentDirectional.centerEnd,
      child: TextButton.icon(
        key: const Key('player-next-part'),
        onPressed:
            next == null || player.isSwitchingEngine || player.isExporting
            ? null
            : () => _selectPart(context, book, next),
        label: Text(
          book.format == 'pdf' ? s.nextDocumentPage : s.nextDocumentChapter,
        ),
        icon: const Icon(Icons.arrow_forward),
        iconAlignment: IconAlignment.end,
      ),
    );
  }

  Future<void> _selectPart(
    BuildContext context,
    LibraryBook book,
    DocumentPart? part,
  ) async {
    final player = playback!;
    final selected = player.documentPart;
    if (part == selected) return;
    final play = player.isPlaying;
    if (player.playbackTitle != null) {
      await player.stop();
      if (!context.mounted ||
          player.title != book.title ||
          player.text != book.text ||
          player.documentPart != selected) {
        return;
      }
    }
    player.setDocument(
      book.title,
      book.text,
      part: part,
      documentParts: book.parts,
    );
    if (play) await player.playDocument();
  }

  Widget _playbackOptions(AppStrings s) => Row(
    children: [
      Expanded(
        child: OutlinedButton.icon(
          key: const Key('player-voice'),
          onPressed: playback?.isSwitchingEngine == true ? null : onOpenVoices,
          icon: VoiceAvatar(
            file: playback?.voiceAvatarFile,
            asset: playback?.voiceAvatarAsset,
            radius: 14,
          ),
          label: Text(
            playback?.voiceDisplayName.isNotEmpty == true
                ? playback!.voiceDisplayName
                : s.voicePicker,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ),
      ),
      const SizedBox(width: 8),
      PopupMenuButton<double>(
        key: const Key('player-speed'),
        tooltip: s.speed,
        initialValue: playback?.speed ?? 1.0,
        enabled: playback != null,
        onSelected: playback?.setSpeed,
        itemBuilder: (_) => [
          for (final speed in PlaybackController.speeds)
            CheckedPopupMenuItem(
              key: ValueKey(speed),
              value: speed,
              checked: speed == playback?.speed,
              child: Text('${speed.toStringAsFixed(2)}x'),
            ),
        ],
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 14),
          child: Text('${(playback?.speed ?? 1.0).toStringAsFixed(2)}x'),
        ),
      ),
    ],
  );

  Widget _controls(AppStrings strings, AppPalette p) => Row(
    mainAxisAlignment: MainAxisAlignment.spaceBetween,
    children: [
      IconButton.outlined(
        key: const Key('player-stop'),
        tooltip: strings.stopPlayback,
        icon: const Icon(Icons.stop, size: 20),
        onPressed: playback?.playbackTitle == null ? null : playback!.stop,
      ),
      _seekButton(forward: false),
      IconButton.filled(
        key: const Key('player-toggle'),
        tooltip: playback?.isPlaying == true
            ? strings.pauseDocument
            : strings.playDocument,
        onPressed: playback?.toggle,
        style: IconButton.styleFrom(minimumSize: const Size.square(56)),
        icon: Icon(
          playback?.isPlaying == true ? Icons.pause : Icons.play_arrow,
          size: 26,
          color: p.onPrimary,
        ),
      ),
      _seekButton(forward: true),
      IconButton.outlined(
        key: const Key('player-previous'),
        icon: const Icon(Icons.skip_previous, size: 20),
        onPressed: playback?.previous,
      ),
    ],
  );

  Widget _seekButton({required bool forward}) {
    final step = Duration(seconds: forward ? 15 : 5);
    final player = playback;
    final available = player == null
        ? Duration.zero
        : forward
        ? player.duration - player.position
        : player.position;
    final seconds = (available.inMilliseconds / 1000).ceil().clamp(
      0,
      step.inSeconds,
    );
    final label =
        '${forward ? '+' : '−'}${seconds == 0 ? step.inSeconds : seconds}s';
    return IconButton.outlined(
      key: Key(forward ? 'player-forward' : 'player-replay'),
      tooltip: label,
      icon: Text(label, style: AppType.labelSm),
      onPressed: player == null || seconds == 0
          ? null
          : () => player.seek(player.position + (forward ? step : -step)),
    );
  }
}

/// Renders the document's sections and keeps the spoken one in view.
class _SectionList extends StatefulWidget {
  const _SectionList({
    super.key,
    required this.playback,
    required this.activeIndex,
    required this.strings,
  });

  final PlaybackController? playback;
  final int activeIndex;
  final AppStrings strings;

  @override
  State<_SectionList> createState() => _SectionListState();
}

class _SectionListState extends State<_SectionList> {
  final Map<int, GlobalKey> _keys = {};
  final _scroll = ScrollController();

  GlobalKey _key(int index) => _keys.putIfAbsent(index, GlobalKey.new);

  void _ensureVisible(int index, {int attempts = 0}) {
    final context = _key(index).currentContext;
    if (context != null) {
      Scrollable.ensureVisible(
        context,
        alignment: 0.25,
        duration: const Duration(milliseconds: 200),
      );
      return;
    }
    if (!_scroll.hasClients || attempts == 8) return;
    final position = _scroll.position;
    final anchors = [
      for (final entry in _keys.entries)
        if (entry.value.currentContext?.findRenderObject() case final row?)
          (
            index: entry.key,
            offset: RenderAbstractViewport.of(row)
                .getOffsetToReveal(row, 0)
                .offset,
          ),
    ]..sort((a, b) => a.index.compareTo(b.index));
    if (anchors.isEmpty) return;

    // Lazy rows have variable heights. Estimate from the rows laid out so far
    // and correct the offset after the next layout.
    final first = anchors.first;
    final last = anchors.last;
    final average = first.index == last.index
        ? position.viewportDimension
        : (last.offset - first.offset) / (last.index - first.index);
    final anchor = index < first.index ? first : last;
    final target = (anchor.offset + (index - anchor.index) * average).clamp(
      position.minScrollExtent,
      position.maxScrollExtent,
    );
    if (target == position.pixels) return;
    _scroll.jumpTo(target);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && widget.activeIndex == index) {
        _ensureVisible(index, attempts: attempts + 1);
      }
    });
  }

  void _scrollToActive() {
    final index = widget.activeIndex;
    if (index < 0) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || widget.activeIndex != index) return;
      _ensureVisible(index);
    });
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  @override
  void initState() {
    super.initState();
    _scrollToActive();
  }

  @override
  void didUpdateWidget(covariant _SectionList old) {
    super.didUpdateWidget(old);
    if (widget.activeIndex != old.activeIndex) {
      _scrollToActive();
    }
  }

  @override
  Widget build(BuildContext context) {
    final playback = widget.playback;
    final sections = playback?.sections ?? const <SectionState>[];
    final colors = Theme.of(context).colorScheme;
    final p = AppPalette.of(context);
    if (sections.isEmpty || playback == null) {
      return Text(widget.strings.noPlaybackAudio, style: AppType.bodyMd);
    }
    return ListView.builder(
      controller: _scroll,
      itemCount: sections.length,
      itemBuilder: (context, i) {
        final section = sections[i];
        final ready = section.state == 'ready';
        final highlighted = ready && i == widget.activeIndex;
        final startsParagraph =
            i == 0 || sections[i - 1].paragraph != section.paragraph;
        return Padding(
          padding: EdgeInsets.only(top: startsParagraph && i != 0 ? 12 : 0),
          child: InkWell(
            onTap: () => playback.selectSection(i),
            borderRadius: BorderRadius.circular(8),
            child: Container(
              key: Key('player-section-$i'),
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
              decoration: BoxDecoration(
                color: highlighted ? p.highlight : Colors.transparent,
                borderRadius: BorderRadius.circular(8),
              ),
              child: Row(
                key: _key(i),
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: Text(
                      section.text,
                      style: AppType.bodyLg.copyWith(
                        color: ready || highlighted
                            ? p.ink
                            : colors.outline,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Padding(
                    padding: const EdgeInsets.only(top: 6),
                    child: SectionStatus(
                      state: section.state,
                      strings: widget.strings,
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}
