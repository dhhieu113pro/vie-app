import 'dart:async';

import 'package:flutter/services.dart';

import 'package:material_ui/material_ui.dart';
import 'package:vie_app/data/library.dart';
import 'package:vie_app/l10n/strings.dart';
import 'package:vie_app/services/playback.dart';
import 'package:vie_app/theme/design_tokens.dart';
import 'package:vie_app/widgets/audio_export_dialog.dart';
import 'package:vie_app/widgets/document_audio_status.dart';
import 'package:vie_app/widgets/document_updated_at.dart';
import 'package:vie_app/widgets/document_favorite_button.dart';
import 'package:vie_app/widgets/document_text_editor.dart';
import 'package:vie_app/widgets/playback_settings_controls.dart';
import 'package:vie_app/widgets/section_status.dart';
import 'package:vie_app/widgets/voice_avatar.dart';
import 'package:vie_app/widgets/vie_logo.dart';
import 'package:vie_app/widgets/night_reading.dart';

/// Document reading and full-text editing.
class ReaderScreen extends StatefulWidget {
  const ReaderScreen({
    super.key,
    required this.locale,
    this.onOpenPlayer,
    this.onOpenVoices,
    this.updatedAt,
    this.startInViewMode = false,
    this.returnToPlayer = false,
    this.playback,
    this.initialDraft,
    this.suggestedTitle,
    this.initialCategory = '',
    this.categories = const {},
    this.examples = const [],
    this.onChooseExample,
    this.onPreparePlayback,
    this.onSave,
    this.onClose,
    this.document,
    this.documentChanges,
    this.onToggleFavorite,
  });

  final Locale locale;
  final VoidCallback? onOpenPlayer;
  final VoidCallback? onOpenVoices;
  final DateTime? updatedAt;
  final bool startInViewMode;
  final bool returnToPlayer;
  final PlaybackController? playback;
  final ({String title, String text})? initialDraft;
  final String? suggestedTitle;
  final String initialCategory;
  final Set<String> categories;
  final List<LibraryBook> examples;
  final Future<bool> Function(LibraryBook)? onChooseExample;
  final Future<bool> Function()? onPreparePlayback;
  final Future<({String title, DateTime updatedAt})> Function(
    String title,
    String text,
    String category,
  )? onSave;
  final VoidCallback? onClose;
  final LibraryBook? Function()? document;
  final Listenable? documentChanges;
  final ValueChanged<LibraryBook>? onToggleFavorite;

  @override
  State<ReaderScreen> createState() => _ReaderScreenState();
}

class _ReaderScreenState extends State<ReaderScreen> {
  bool _editing = false;
  bool _saving = false;
  bool _confirmingDiscard = false;
  bool _hasPreview = false;
  ({String title, String text})? _document;
  List<SectionState> _previewSections = const [];
  (PlaybackController, List<SectionState>, Object)? _cachedPreviewKey;
  Future<List<SectionState>>? _cachedPreview;
  final _collapsedParagraphs = <int>{};
  late String _category;
  late String _savedCategory;
  DateTime? _updatedAt;
  final _titleEditor = TextEditingController();
  final _editor = TextEditingController();
  final _documentScroll = ScrollController();

  @override
  void initState() {
    super.initState();
    _category = _savedCategory = widget.initialCategory;
    _updatedAt = widget.updatedAt;
    final draft = widget.initialDraft;
    _editing = draft != null && !widget.startInViewMode;
    _hasPreview = !_editing;
    if (draft != null && _editing) {
      if (widget.returnToPlayer) _setPreview(draft.title, draft.text);
      _titleEditor.text = draft.title.isEmpty
          ? widget.suggestedTitle ?? ''
          : draft.title;
      _editor.text = draft.text;
    } else if (draft != null) {
      _setPreview(draft.title, draft.text);
    }
  }

  @override
  void dispose() {
    _titleEditor.dispose();
    _editor.dispose();
    _documentScroll.dispose();
    super.dispose();
  }

  bool _isLoaded(PlaybackController playback) {
    final doc = _document;
    return doc == null ||
        (playback.title == doc.title && playback.text == doc.text);
  }

  void _setPreview(String title, String text) {
    _document = (title: title, text: text);
    _previewSections = PlaybackController.splitDocument(text);
    _collapsedParagraphs.clear();
  }

  void _beginEdit(PlaybackController? playback) {
    _titleEditor.text = _document?.title ?? playback?.title ?? '';
    _editor.text = _document?.text ?? playback?.text ?? '';
    _category = _savedCategory;
    if (_documentScroll.hasClients) _documentScroll.jumpTo(0);
    setState(() => _editing = true);
  }

  bool get _hasUnsavedChanges {
    if (!_editing) return false;
    final saved =
        _document ?? (widget.updatedAt != null ? widget.initialDraft : null);
    return _titleEditor.text != (saved?.title ?? widget.suggestedTitle ?? '') ||
        _editor.text != (saved?.text ?? '') ||
        _category != _savedCategory;
  }

  Future<void> _leaveEdit({bool closeRoute = false}) async {
    if (_saving || _confirmingDiscard) return;
    if (_hasUnsavedChanges) {
      final s = AppStrings(widget.locale);
      _confirmingDiscard = true;
      final discard = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: Text(s.discardChanges),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: Text(s.keepEditing),
            ),
            TextButton(
              onPressed: () => Navigator.pop(context, true),
              child: Text(s.discard),
            ),
          ],
        ),
      );
      _confirmingDiscard = false;
      if (!mounted || discard != true) return;
    }
    if ((closeRoute || !_hasPreview) && widget.onClose != null) {
      widget.onClose!();
    } else {
      FocusScope.of(context).unfocus();
      setState(() => _editing = false);
    }
  }

  bool _canSave(PlaybackController? playback) =>
      (playback != null || widget.onSave != null) &&
      !_saving &&
      _editor.text.trim().isNotEmpty;

  void _loadForPlayback(PlaybackController playback) {
    if (!_isLoaded(playback) || playback.documentPart != null) {
      final doc = _document!;
      playback.setDocument(doc.title, doc.text);
    }
  }

  Future<bool> _commitEdit(
    PlaybackController? playback,
    AppStrings strings,
  ) async {
    final text = _editor.text;
    if (text.trim().isEmpty || _saving) return false;
    final inputTitle = _titleEditor.text.trim();
    var title = inputTitle.isEmpty ? strings.untitledDocument : inputTitle;
    setState(() => _saving = true);
    final DateTime updatedAt;
    try {
      final save = widget.onSave;
      if (save == null) {
        await playback!.saveDocument(title, text, previous: _document);
        updatedAt = DateTime.now();
      } else {
        final automatic =
            _document == null &&
            widget.suggestedTitle != null &&
            (inputTitle.isEmpty || inputTitle == widget.suggestedTitle);
        final saved = await save(automatic ? '' : title, text, _category);
        title = saved.title;
        updatedAt = saved.updatedAt;
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(strings.documentSaveFailed)));
      }
      return false;
    } finally {
      if (mounted) setState(() => _saving = false);
    }
    if (!mounted) return false;
    if (playback != null &&
        (widget.onSave == null ||
            playback.text.isEmpty ||
            (_document != null && _isLoaded(playback))) &&
        (playback.title != title || playback.text != text)) {
      playback.setDocument(
        title,
        text,
        part: playback.text == text ? playback.documentPart : null,
      );
    }
    FocusScope.of(context).unfocus();
    setState(() {
      _setPreview(title, text);
      _savedCategory = _category;
      _updatedAt = updatedAt;
      _hasPreview = true;
      _editing = false;
    });
    return true;
  }

  Future<void> _chooseExample(AppStrings strings) async {
    FocusScope.of(context).unfocus();
    final example = await showModalBottomSheet<LibraryBook>(
      context: context,
      isScrollControlled: true,
      builder: (context) => SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(16, 20, 16, 12),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 0, 12, 8),
                child: Text(
                  strings.readerExamples,
                  style: Theme.of(context).textTheme.titleLarge,
                ),
              ),
              for (final sample in widget.examples)
                ListTile(
                  title: Text(sample.title),
                  subtitle: Text(
                    '${sample.text.trim().split('. ').first}.',
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                  onTap: () => Navigator.of(context).pop(sample),
                ),
            ],
          ),
        ),
      ),
    );
    if (!mounted || !_editing || example == null) return;
    final choose = widget.onChooseExample;
    if (choose != null && !await choose(example)) return;
    if (!mounted || !_editing) return;
    setState(() {
      _titleEditor.text = example.title;
      _editor.text = example.text;
    });
  }

  @override
  Widget build(BuildContext context) {
    final s = AppStrings(widget.locale);
    final playback = widget.playback;
    return PopScope<void>(
      canPop: !_hasUnsavedChanges && !_saving,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _leaveEdit(closeRoute: true);
      },
      child: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
          child: playback == null && widget.documentChanges == null
              ? _static(s)
              : ListenableBuilder(
                  listenable: Listenable.merge([playback, widget.documentChanges]),
                  builder: (context, _) => _static(s),
                ),
        ),
      ),
    );
  }

  Widget _sectionRow(
    BuildContext context,
    int index,
    SectionState section,
    PlaybackController? playback,
    bool active,
  ) {
    final ready = section.state == 'ready';
    final colors = Theme.of(context).colorScheme;
    final row = Container(
      key: Key('section-$index'),
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color:
            ready &&
                active &&
                playback!.activeIndex == index &&
                (playback.isPlaying || playback.isPreparing)
            ? Theme.of(context).colorScheme.secondaryContainer
            : Colors.transparent,
        border: Border.all(color: Theme.of(context).colorScheme.outlineVariant),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            section.number,
            style: AppType.labelSm.copyWith(
              color: Theme.of(context).colorScheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  section.text,
                  style: AppType.bodyMd.copyWith(
                    color: ready ? colors.onSurface : colors.outline,
                    height: NightReadingSurface.enabled(context) ? 1.6 : null,
                  ),
                ),
                const SizedBox(height: 4),
                SectionStatus(
                  state: section.state,
                  strings: AppStrings(widget.locale),
                ),
              ],
            ),
          ),
        ],
      ),
    );
    final prepare = widget.onPreparePlayback;
    if (prepare == null || playback == null || playback.isSwitchingEngine) {
      return row;
    }
    return GestureDetector(
      onTap: () async {
        if (!await prepare() || !mounted) return;
        _loadForPlayback(playback);
        playback.selectSection(index);
      },
      child: row,
    );
  }

  String _viewTitle(AppStrings s) {
    final title = _document?.title ?? widget.playback?.title ?? '';
    if (title.isNotEmpty) return title;
    final text = _document?.text ?? widget.playback?.text ?? '';
    return text.trim().isEmpty ? s.readerTitle : s.untitledDocument;
  }

  Widget _static(AppStrings s) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Row(
        children: [
          if (widget.onClose != null)
            BackButton(
              onPressed: () {
                if (_editing) {
                  _leaveEdit(closeRoute: true);
                } else {
                  widget.onClose!();
                }
              },
            ),
          const VieLogo(),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              _editing
                  ? (_hasPreview || widget.returnToPlayer || _updatedAt != null
                        ? s.editDocument
                        : s.newDocument)
                  : _viewTitle(s),
              style: Theme.of(context).textTheme.titleLarge,
              maxLines: _editing ? 1 : 2,
              overflow: TextOverflow.ellipsis,
            ),
          ),
          if (widget.document?.call() case final book?
              when !_editing && widget.onToggleFavorite != null)
            DocumentFavoriteButton(
              key: const Key('reader-heart'),
              favorite: book.favorite,
              strings: s,
              onPressed: () => widget.onToggleFavorite!(book),
            ),
          if (_editing)
            TextButton(
              key: const Key('reader-done'),
              onPressed: !_canSave(widget.playback)
                  ? null
                  : () async {
                      if (await _commitEdit(widget.playback, s) &&
                          widget.returnToPlayer) {
                        widget.onClose?.call();
                      }
                    },
              child: Text(s.saveDocument),
            ),
          const NightReadingButton(),
        ],
      ),
      if (_editing && !_hasPreview && widget.examples.isNotEmpty)
        Align(
          alignment: Alignment.centerLeft,
          child: TextButton(
            key: const Key('reader-examples'),
            onPressed: _saving ? null : () => _chooseExample(s),
            child: Text(s.readerExamples),
          ),
        ),
      if (!_editing && _updatedAt != null)
        DocumentUpdatedAt(date: _updatedAt!, strings: s),
      if (_editing && widget.onOpenVoices != null)
        Align(
          alignment: Alignment.centerLeft,
          child: _voiceControl(
            s,
            widget.playback,
            key: const Key('reader-edit-voice'),
          ),
        ),
      const SizedBox(height: 8),
      Expanded(
        child: _editing
            ? _textEditor(s)
            : NightReadingSurface(
                child: Builder(
                  builder: (context) => _cardBody(context, s, widget.playback),
                ),
              ),
      ),
      const SizedBox(height: 8),
      if (!_editing) _speechControls(s, widget.playback),
      _actions(s, widget.playback),
    ],
  );

  Widget _voiceControl(
    AppStrings s,
    PlaybackController? playback, {
    required Key key,
  }) {
    final voice = playback?.voiceDisplayName ?? '';
    return OutlinedButton.icon(
      key: key,
      onPressed: playback?.isSwitchingEngine == true
          ? null
          : () {
              FocusScope.of(context).unfocus();
              widget.onOpenVoices?.call();
            },
      style: OutlinedButton.styleFrom(minimumSize: const Size(0, 48)),
      icon: VoiceAvatar(
        file: playback?.voiceAvatarFile,
        asset: playback?.voiceAvatarAsset,
        radius: 14,
      ),
      label: Text(
        voice.isEmpty ? s.voicePicker : voice,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
      ),
    );
  }

  Widget _speechControls(AppStrings s, PlaybackController? playback) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      if (widget.onOpenVoices != null)
        _voiceControl(s, playback, key: const Key('reader-view-voice')),
      PlaybackSettingsControls(
        strings: s,
        playback: playback,
        keyPrefix: 'reader',
      ),
    ],
  );

  Future<void> _chooseCategory(AppStrings strings) async {
    final categories =
        widget.categories.where((name) => name.isNotEmpty).toList()..sort();
    final result = await showDialog<String>(
      context: context,
      builder: (context) => SimpleDialog(
        title: Text(strings.documentCategory),
        children: [
          for (final category in {'', ...categories, _category})
            SimpleDialogOption(
              onPressed: () => Navigator.pop(context, category),
              child: Text(
                category.isEmpty ? strings.generalCategory : category,
              ),
            ),
          SimpleDialogOption(
            onPressed: () => Navigator.pop(context, '\n'),
            child: Text(strings.newCategory),
          ),
        ],
      ),
    );
    if (!mounted || result == null) return;
    if (result != '\n') {
      setState(() => _category = result);
      return;
    }
    var name = '';
    final category = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(strings.newCategory),
        content: TextField(
          autofocus: true,
          textCapitalization: TextCapitalization.words,
          onChanged: (value) => name = value.trim(),
          onSubmitted: (_) => Navigator.pop(context, name),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: Text(strings.cancelEdit),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, name),
            child: Text(strings.done),
          ),
        ],
      ),
    );
    if (!mounted || category == null || category.isEmpty) return;
    final normalized = category.toLowerCase();
    setState(() {
      _category = const {'general', 'chung'}.contains(normalized)
          ? ''
          : categories
                    .where((value) => value.toLowerCase() == normalized)
                    .firstOrNull ??
                category;
    });
  }

  Widget _textEditor(AppStrings s) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Semantics(
        label: s.documentTitle,
        child: TextField(
          key: const Key('reader-title-editor'),
          controller: _titleEditor,
          textInputAction: TextInputAction.next,
          readOnly: _saving,
          onChanged: (_) => setState(() {}),
          style: Theme.of(context).textTheme.titleMedium,
          decoration: InputDecoration(labelText: s.documentTitle),
        ),
      ),
      if (widget.onSave != null)
        Align(
          alignment: Alignment.centerLeft,
          child: TextButton.icon(
            key: const Key('reader-category'),
            onPressed: _saving ? null : () => _chooseCategory(s),
            icon: const Icon(Icons.folder_outlined),
            label: Text(
              _category.isEmpty ? s.generalCategory : _category,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
        ),
      const SizedBox(height: 8),
      Expanded(
        child: DocumentTextEditor(
          strings: s,
          controller: _editor,
          fieldKey: const Key('reader-editor'),
          copyKey: const Key('reader-editor-copy'),
          pasteKey: const Key('reader-editor-paste'),
          clearKey: const Key('reader-editor-clear'),
          label: s.documentText,
          hint: s.readerHint,
          expands: true,
          toolbarBelow: true,
          readOnly: _saving,
          onChanged: (_) => setState(() {}),
          onPaste: _pasteDraft,
          onClear: () => setState(_editor.clear),
        ),
      ),
    ],
  );

  Widget _cardBody(
    BuildContext context,
    AppStrings s,
    PlaybackController? playback,
  ) {
    if (playback == null) {
      return _documentBody(context, s, null, _previewSections, active: false);
    }
    if (_isLoaded(playback) && playback.documentPart == null) {
      _cachedPreviewKey = null;
      _cachedPreview = null;
      return _documentBody(
        context,
        s,
        playback,
        playback.sections.take(playback.documentSectionCount).toList(),
        active: true,
      );
    }

    final key = (playback, _previewSections, playback.documentAudioProfile);
    if (key != _cachedPreviewKey) {
      _cachedPreviewKey = key;
      _cachedPreview = playback.cachedPreviewSections(_previewSections);
    }
    return FutureBuilder<List<SectionState>>(
      future: _cachedPreview,
      builder: (context, snapshot) => _documentBody(
        context,
        s,
        playback,
        snapshot.connectionState == ConnectionState.done
            ? snapshot.data ?? _previewSections
            : _previewSections,
        active: false,
      ),
    );
  }

  Widget _documentBody(
    BuildContext context,
    AppStrings s,
    PlaybackController? playback,
    List<SectionState> sections, {
    required bool active,
  }) {
    if (sections.isEmpty) {
      return GestureDetector(
        key: const Key('reader-empty'),
        onTap: () => _beginEdit(playback),
        child: Text(s.readerHint),
      );
    }
    final paragraphs = <int, List<(int, SectionState)>>{};
    for (final (index, section) in sections.indexed) {
      (paragraphs[section.paragraph] ??= []).add((index, section));
    }
    final title = _document?.title ?? playback?.title ?? '';
    final progress = PlaybackController.sectionAudioProgress(sections);
    final ready = progress.state == DocumentAudioState.ready;
    final failed = sections.any((section) => section.state == 'error');
    final activeStatus = active
        ? playback?.activeDocumentAudio(title, playback.text)
        : null;
    final status = activeStatus ?? progress.state;
    final colors = Theme.of(context).colorScheme;
    Color paragraphColor(int number) =>
        number.isOdd ? colors.surfaceContainerLow : colors.surfaceContainerHigh;

    final rows = <(int, int)>[(0, -1)];
    for (final entry in paragraphs.entries) {
      rows.add((entry.key, -1));
      if (!_collapsedParagraphs.contains(entry.key)) {
        for (final (index, _) in entry.value) {
          rows.add((entry.key, index));
        }
      }
    }

    Widget documentHeader() => Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: Align(
                key: const Key('reader-audio-status'),
                alignment: AlignmentDirectional.centerStart,
                child: Row(
                  children: [
                    if (failed &&
                        (status == DocumentAudioState.idle ||
                            status == DocumentAudioState.partial))
                      SectionStatus(state: 'error', strings: s)
                    else
                      DocumentAudioStatusIcon(state: status, strings: s),
                    const SizedBox(width: 6),
                    Flexible(
                      child: DocumentAudioProgressLabel(progress: progress, strings: s),
                    ),
                  ],
                ),
              ),
            ),
            if (ready && playback != null)
              IconButton(
                key: const Key('reader-export'),
                tooltip: s.exportAudio,
                icon: playback.isExporting
                    ? const SizedBox.square(
                        dimension: 20,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.outbox_outlined),
                onPressed: playback.isExporting || playback.isSwitchingEngine
                    ? null
                    : () => showAudioExportDialog(
                        context,
                        s,
                        canExportParagraphs:
                            sections.first.paragraph != sections.last.paragraph,
                        export: (separate, destination) =>
                            playback.exportDocument(
                              title: title.isEmpty ? s.untitledDocument : title,
                              sections: sections,
                              separate: separate,
                              destination: destination,
                            ),
                      ),
              ),
          ],
        ),
        const SizedBox(height: 12),
      ],
    );

    Widget paragraphHeader(int number, SectionState first) => Container(
      key: Key('reader-paragraph-$number'),
      decoration: BoxDecoration(
        color: paragraphColor(number),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Material(
        type: MaterialType.transparency,
        child: Semantics(
          expanded: !_collapsedParagraphs.contains(number),
          child: ListTile(
            key: Key('reader-paragraph-toggle-$number'),
            title: Text(
              '$number. ${first.text}',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
            trailing: Icon(
              _collapsedParagraphs.contains(number)
                  ? Icons.expand_more
                  : Icons.expand_less,
            ),
            onTap: () => setState(() {
              if (!_collapsedParagraphs.remove(number)) {
                _collapsedParagraphs.add(number);
              }
            }),
          ),
        ),
      ),
    );

    return ListView.builder(
      key: const Key('reader-document-list'),
      controller: _documentScroll,
      itemCount: rows.length,
      itemBuilder: (context, index) {
        final (number, sectionIndex) = rows[index];
        if (sectionIndex == -1) {
          return number == 0
              ? documentHeader()
              : paragraphHeader(number, paragraphs[number]!.first.$2);
        }
        final section = sections[sectionIndex];
        return Container(
          color: paragraphColor(number),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8),
            child: _sectionRow(context, sectionIndex, section, playback, active),
          ),
        );
      },
    );
  }

  Future<void> _pasteDraft() async {
    final clipboard = await Clipboard.getData(Clipboard.kTextPlain);
    final pasted = clipboard?.text;
    if (!mounted || !_editing || _saving || pasted == null || pasted.isEmpty) {
      return;
    }

    final value = _editor.value;
    final selection = value.selection;
    final start = selection.isValid ? selection.start : value.text.length;
    final end = selection.isValid ? selection.end : start;
    setState(() {
      _editor.value = TextEditingValue(
        text: value.text.replaceRange(start, end, pasted),
        selection: TextSelection.collapsed(offset: start + pasted.length),
      );
    });
  }

  Widget _actions(AppStrings s, PlaybackController? playback) {
    final text = _editing
        ? _editor.text
        : _document?.text ?? playback?.text ?? '';
    final canSave = _canSave(playback);
    final canPlay =
        !_saving &&
        playback?.isSwitchingEngine != true &&
        (_editing ? canSave && playback != null : text.trim().isNotEmpty);
    final hasDocumentPlayback =
        !_editing &&
        playback != null &&
        _isLoaded(playback) &&
        playback.documentPart == null &&
        playback.playbackTitle != null;
    final isPlaying = hasDocumentPlayback && playback.isPlaying;
    final labels = MaterialLocalizations.of(context);
    final characterCount = Text(
      '${text.length} ${s.characters}',
      textAlign: TextAlign.end,
      style: Theme.of(context).textTheme.labelSmall,
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (!_editing) characterCount,
        Theme(
          data: Theme.of(context).copyWith(
            visualDensity: VisualDensity.standard,
            materialTapTargetSize: MaterialTapTargetSize.padded,
          ),
          child: Row(
            children: [
              if (_editing && (_hasPreview || widget.returnToPlayer))
                TextButton(
                  key: const Key('reader-cancel'),
                  onPressed: _saving
                      ? null
                      : () => _leaveEdit(closeRoute: widget.returnToPlayer),
                  child: Text(s.cancelEdit),
                ),
              if (!_editing) ...[
                IconButton(
                  key: const Key('reader-copy'),
                  tooltip: s.copyDocument,
                  onPressed: text.isEmpty
                      ? null
                      : () => Clipboard.setData(ClipboardData(text: text)),
                  icon: const Icon(Icons.copy),
                ),
                IconButton(
                  key: const Key('reader-edit'),
                  tooltip: s.editDocument,
                  onPressed: playback == null && widget.onSave == null
                      ? null
                      : () => _beginEdit(playback),
                  icon: const Icon(Icons.edit_outlined),
                ),
                if (!widget.startInViewMode)
                  IconButton(
                    key: const Key('reader-delete'),
                    tooltip: labels.deleteButtonTooltip,
                    onPressed: playback == null || text.isEmpty
                        ? null
                        : () {
                            if (_isLoaded(playback))
                              playback.setDocument('', '');
                            setState(() {
                              _setPreview('', '');
                              _updatedAt = null;
                            });
                          },
                    icon: const Icon(Icons.delete_outline),
                  ),
              ],
              const SizedBox(width: 8),
              Expanded(
                child: _editing
                    ? OutlinedButton.icon(
                        key: const Key('play-toggle'),
                        onPressed: canPlay
                            ? () => _play(
                                playback,
                                s,
                                hasDocumentPlayback: hasDocumentPlayback,
                                isPlaying: isPlaying,
                              )
                            : null,
                        icon: const Icon(Icons.play_arrow),
                        label: Text(s.saveAndPlay, textAlign: TextAlign.center),
                      )
                    : FilledButton.icon(
                        key: const Key('play-toggle'),
                        style: FilledButton.styleFrom(
                          minimumSize: const Size(0, 48),
                        ),
                        onPressed: canPlay
                            ? () => _play(
                                playback,
                                s,
                                hasDocumentPlayback: hasDocumentPlayback,
                                isPlaying: isPlaying,
                              )
                            : null,
                        icon: Icon(isPlaying ? Icons.pause : Icons.play_arrow),
                        label: Text(
                          isPlaying ? s.pauseDocument : s.playDocument,
                        ),
                      ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Future<void> _play(
    PlaybackController? playback,
    AppStrings s, {
    required bool hasDocumentPlayback,
    required bool isPlaying,
  }) async {
    if (playback != null) {
      final prepare = widget.onPreparePlayback;
      if (prepare != null && (!await prepare() || !mounted)) return;
      if (isPlaying && playback.isPlaying) {
        await playback.pause();
        return;
      }
      if (_editing && !await _commitEdit(playback, s)) return;
      if ((hasDocumentPlayback || widget.returnToPlayer) &&
          playback.playbackTitle != null) {
        unawaited(playback.resume());
      } else {
        _loadForPlayback(playback);
        unawaited(playback.playDocument());
      }
    }
    if (!mounted) return;
    if (widget.returnToPlayer) {
      widget.onClose?.call();
    } else {
      widget.onOpenPlayer?.call();
    }
  }
}
