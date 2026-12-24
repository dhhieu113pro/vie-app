import 'dart:async';

import 'package:just_audio/just_audio.dart';
import 'package:material_ui/material_ui.dart';
import 'package:vie_app/l10n/strings.dart';
import 'package:vie_app/services/cit_playback.dart';
import 'package:vie_app/services/engine_packs.dart';
import 'package:vie_app/services/playback.dart';
import 'package:vie_app/services/voice_profiles.dart';
import 'package:vie_app/widgets/voice_avatar.dart';
import 'package:vie_app/widgets/vie_logo.dart';
import 'package:vie_app/widgets/night_reading.dart';

class VoiceListScreen extends StatefulWidget {
  const VoiceListScreen({
    super.key,
    required this.locale,
    this.loadVoices,
    this.engine,
    this.isSwitchingEngine = false,
    this.onSelectEngine,
    this.showBack = true,
    this.selectedVoiceId,
    this.onSelectVoice,
    this.loadPreview,
    this.beforePreview,
    this.panelHeader,
  });

  final Locale locale;
  final VoiceLoader? loadVoices;
  final ReaderEngine? engine;
  final bool isSwitchingEngine;
  final ValueChanged<ReaderEngine>? onSelectEngine;
  final bool showBack;
  final String? selectedVoiceId;
  final ValueChanged<VoiceOption>? onSelectVoice;
  final Future<String> Function(VoiceOption)? loadPreview;
  final Future<void> Function()? beforePreview;

  /// Makes this the reader's quick panel: this header, then the voices, without
  /// the tabs and engine choice.
  final Widget? panelHeader;

  @override
  State<VoiceListScreen> createState() => _VoiceListScreenState();
}

enum _VoiceView { browse, search, filters }

class _VoiceListScreenState extends State<VoiceListScreen> {
  late Future<List<VoiceOption>> _catalog =
      widget.loadVoices?.call() ?? Future.value(const []);
  final _search = TextEditingController();
  late _VoiceView _view = widget.panelHeader == null
      ? _VoiceView.browse
      : _VoiceView.filters;
  VoiceGender? _gender;
  String? _previewVoiceId;
  Object? _previewRequest;
  AudioPlayer? _player;
  bool _sampleReady = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (ModalRoute.isCurrentOf(context) == false) _stopPreview();
  }

  @override
  void dispose() {
    _stopPreview();
    _search.dispose();
    super.dispose();
  }

  void _stopPreview() {
    _previewRequest = null;
    _previewVoiceId = null;
    _sampleReady = false;
    final player = _player;
    _player = null;
    if (player != null) unawaited(player.dispose());
  }

  Future<void> _preview(VoiceOption voice) async {
    final load = widget.loadPreview;
    if (load == null) return;

    final stop = _previewVoiceId == voice.id;
    final request = Object();
    setState(() {
      _stopPreview();
      if (!stop) {
        _previewVoiceId = voice.id;
        _previewRequest = request;
      }
    });
    if (stop) return;
    try {
      final path = await load(voice);
      if (_previewRequest != request) return;
      final player = _player = AudioPlayer();
      await player.setFilePath(path);
      if (_previewRequest != request) return;
      await widget.beforePreview?.call();
      if (_previewRequest != request) return;
      setState(() => _sampleReady = true);
      await player.play();
    } catch (_) {
      if (_previewRequest != request) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(AppStrings(widget.locale).voicePreviewFailed)),
      );
    } finally {
      if (_previewRequest == request) setState(_stopPreview);
    }
  }

  @override
  Widget build(BuildContext context) {
    final strings = AppStrings(widget.locale);
    if (widget.panelHeader case final header?) {
      return Scaffold(
        body: SafeArea(
          top: false,
          // The header scrolls away, so large text still leaves room for voices.
          child: NestedScrollView(
            headerSliverBuilder: (_, _) => [SliverToBoxAdapter(child: header)],
            body: _voices(strings),
          ),
        ),
      );
    }
    return DefaultTabController(
      length: _VoiceView.values.length,
      child: Scaffold(
        appBar: AppBar(
          automaticallyImplyLeading: false,
          leading: widget.showBack
              ? BackButton(key: const Key('voice-list-back'))
              : null,
          title: BrandedTitle(strings.voicePicker),
          actions: const [NightReadingButton()],
          bottom: TabBar(
            tabs: [
              Tab(
                key: const Key('voice-browse-tab'),
                text: strings.voiceBrowseTab,
              ),
              Tab(
                key: const Key('voice-search-tab'),
                text: strings.voiceSearchTab,
              ),
              Tab(
                key: const Key('voice-filters-tab'),
                text: strings.voiceFiltersTab,
              ),
            ],
            onTap: (index) {
              FocusScope.of(context).unfocus();
              setState(() => _view = _VoiceView.values[index]);
            },
          ),
        ),
        body: SafeArea(
          top: false,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (widget.engine != null || widget.onSelectEngine != null)
                _enginePicker(strings),
              Expanded(child: _voices(strings)),
            ],
          ),
        ),
      ),
    );
  }

  Widget _voices(AppStrings strings) => widget.isSwitchingEngine
      ? const Center(child: CircularProgressIndicator())
      : _voiceCatalog(strings);

  Widget _enginePicker(AppStrings strings) {
    final engine = widget.engine;
    final subtitle = widget.isSwitchingEngine
        ? strings.switchingEngine
        : engine == null ? strings.engineList : strings.engineWithLanguage(engine);
    final tile = ListTile(
      dense: true,
      leading: const Icon(Icons.memory),
      title: Text(strings.activeEngine),
      subtitle: Text(subtitle),
      trailing: widget.onSelectEngine == null
          ? null
          : const Icon(Icons.expand_more),
    );
    if (widget.onSelectEngine == null) return tile;
    return PopupMenuButton<ReaderEngine>(
      key: const Key('voice-engine'),
      tooltip: strings.readerEnginePicker,
      enabled: !widget.isSwitchingEngine,
      onSelected: widget.onSelectEngine,
      itemBuilder: (_) => [
        for (final choice in {
          ...EnginePack.downloadableEngines,
          if (engine != null) engine,
        })
          CheckedPopupMenuItem(
            key: Key('voice-engine-${choice.name}'),
            value: choice,
            checked: choice == engine,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(strings.engineWithLanguage(choice)),
                if (choice == ReaderEngine.supertonic)
                  Text(
                    strings.engineUsage(choice),
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
              ],
            ),
          ),
      ],
      child: tile,
    );
  }

  Widget _voiceCatalog(AppStrings strings) => FutureBuilder<List<VoiceOption>>(
    future: _catalog,
    builder: (context, snapshot) {
      if (snapshot.connectionState != ConnectionState.done) {
        return const Center(child: CircularProgressIndicator());
      }
      if (snapshot.hasError) {
        return Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(strings.voiceLoadFailed),
              if (widget.loadVoices != null)
                TextButton(
                  onPressed: () {
                    final catalog = widget.loadVoices!();
                    setState(() {
                      _catalog = catalog;
                    });
                  },
                  child: Text(strings.voiceRetry),
                ),
            ],
          ),
        );
      }

      final catalog = snapshot.data ?? const <VoiceOption>[];
      if (catalog.isEmpty) return Center(child: Text(strings.noVoices));
      final query = _view == _VoiceView.search
          ? _searchKey(_search.text.trim())
          : '';
      final gender = _view == _VoiceView.browse ? null : _gender;
      final visible = catalog.where((voice) {
        if (gender != null && voice.gender != gender) return false;
        if (query.isEmpty) return true;
        final text = '${voice.name} ${voice.id} ${voice.description}';
        return _searchKey(text).contains(query);
      }).toList();
      final panel = widget.panelHeader != null;
      if (panel) {
        // The current voice comes first, so it is in view when the panel opens.
        final current = visible.indexWhere(
          (voice) => voice.id == widget.selectedVoiceId,
        );
        if (current > 0) visible.insert(0, visible.removeAt(current));
      }
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (_view == _VoiceView.search) _searchField(strings),
          if (_view == _VoiceView.filters) _genderFilters(strings, catalog),
          if (!panel)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
              child: Text(
                strings.installedVoices(catalog.length),
                style: Theme.of(context).textTheme.bodySmall,
              ),
            ),
          Expanded(
            child: visible.isEmpty
                ? Center(child: Text(strings.noMatchingVoices))
                : ListView.separated(
                    key: ValueKey(_view),
                    padding: const EdgeInsets.fromLTRB(12, 0, 12, 8),
                    itemCount: visible.length,
                    separatorBuilder: (_, _) => const Divider(height: 1),
                    itemBuilder: (_, index) =>
                        _voiceRow(visible[index], strings),
                  ),
          ),
        ],
      );
    },
  );

  Widget _searchField(AppStrings strings) => Padding(
    padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
    child: TextField(
      key: const Key('voice-search'),
      controller: _search,
      textInputAction: TextInputAction.search,
      decoration: InputDecoration(
        prefixIcon: const Icon(Icons.search),
        labelText: strings.searchVoices,
        border: const OutlineInputBorder(),
        suffixIcon: _search.text.isEmpty
            ? null
            : IconButton(
                tooltip: strings.clearVoiceSearch,
                icon: const Icon(Icons.clear),
                onPressed: () => setState(_search.clear),
              ),
      ),
      onChanged: (_) => setState(() {}),
    ),
  );

  Widget _genderFilters(AppStrings strings, List<VoiceOption> catalog) =>
      Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16),
        child: Wrap(
          spacing: 8,
          children: [
            for (final (gender, label) in [
              (null, strings.voiceFilterAll),
              (VoiceGender.female, strings.voiceFilterFemale),
              (VoiceGender.male, strings.voiceFilterMale),
            ])
              if (gender == null ||
                  catalog.any((voice) => voice.gender == gender))
                ChoiceChip(
                  key: Key('voice-gender-${gender?.name ?? 'all'}'),
                  label: Text(label),
                  selected: _gender == gender,
                  onSelected: (_) => setState(() => _gender = gender),
                ),
          ],
        ),
      );

  Widget _voiceRow(VoiceOption voice, AppStrings strings) {
    final active = widget.selectedVoiceId == voice.id;
    final previewing = _previewVoiceId == voice.id;
    final description = voice.description;
    return ListTile(
      key: Key('voice-row-${voice.id}'),
      leading: VoiceAvatar(file: voice.avatarFile, asset: voice.avatarAsset),
      title: Row(
        children: [
          Flexible(child: Text(voice.name)),
          if (active) ...[
            const SizedBox(width: 6),
            Icon(Icons.check, size: 18, semanticLabel: strings.selectedVoice),
          ],
        ],
      ),
      subtitle: Text(
        description.isEmpty || description == voice.name
            ? switch (voice.gender) {
                VoiceGender.female => strings.voiceFilterFemale,
                VoiceGender.male => strings.voiceFilterMale,
                null => voice.id,
              }
            : description,
      ),
      selected: active,
      tileColor: previewing
          ? Theme.of(context).colorScheme.surfaceContainer
          : null,
      selectedTileColor: previewing
          ? Theme.of(context).colorScheme.surfaceContainer
          : null,
      trailing: widget.loadPreview == null
          ? null
          : IconButton(
              key: Key('voice-preview-${voice.id}'),
              tooltip: previewing
                  ? strings.voiceStopPreview
                  : strings.voicePreview,
              onPressed: () => _preview(voice),
              icon: previewing && !_sampleReady
                  ? SizedBox.square(
                      dimension: 20,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        semanticsLabel: strings.voiceLoadingPreview,
                      ),
                    )
                  : Icon(
                      previewing
                          ? Icons.stop_circle_outlined
                          : Icons.play_circle_outline,
                    ),
            ),
      onTap: widget.onSelectVoice == null
          ? null
          : () {
              FocusScope.of(context).unfocus();
              setState(_stopPreview);
              widget.onSelectVoice!(voice);
            },
    );
  }
}

final _vietnameseSearchLetters = {
  RegExp('[àáạảãâầấậẩẫăằắặẳẵ]'): 'a',
  RegExp('đ'): 'd',
  RegExp('[èéẹẻẽêềếệểễ]'): 'e',
  RegExp('[ìíịỉĩ]'): 'i',
  RegExp('[òóọỏõôồốộổỗơờớợởỡ]'): 'o',
  RegExp('[ùúụủũưừứựửữ]'): 'u',
  RegExp('[ỳýỵỷỹ]'): 'y',
  RegExp(r'[\u0300\u0301\u0302\u0303\u0306\u0309\u031b\u0323]'): '',
};

String _searchKey(String text) {
  var key = text.toLowerCase();
  for (final entry in _vietnameseSearchLetters.entries) {
    key = key.replaceAll(entry.key, entry.value);
  }
  return key;
}
