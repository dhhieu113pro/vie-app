import 'package:material_ui/material_ui.dart';
import 'package:vieneu_app/l10n/strings.dart';
import 'package:vieneu_app/services/cit_playback.dart';
import 'package:vieneu_app/services/voice_profiles.dart';

class VoiceListScreen extends StatefulWidget {
  const VoiceListScreen({
    super.key,
    required this.locale,
    this.loadVoices,
    this.engineLabel,
    this.onBack,
    this.selectedVoiceId,
    this.onSelectVoice,
  });

  final Locale locale;
  final VoiceLoader? loadVoices;
  final String? engineLabel;
  final VoidCallback? onBack;
  final String? selectedVoiceId;
  final void Function(String id, String name)? onSelectVoice;

  @override
  State<VoiceListScreen> createState() => _VoiceListScreenState();
}

class _VoiceListScreenState extends State<VoiceListScreen> {
  late Future<List<VoiceOption>> _catalog =
      widget.loadVoices?.call() ?? Future.value(const []);
  final _search = TextEditingController();
  VoiceGender? _gender;

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final strings = AppStrings(widget.locale);
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(
        title: Text(strings.voicePicker),
        bottom: widget.engineLabel == null
            ? null
            : PreferredSize(
                preferredSize: const Size.fromHeight(36),
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: Text(
                      '${strings.activeEngine} · ${widget.engineLabel}',
                      style: theme.textTheme.titleSmall,
                    ),
                  ),
                ),
              ),
        leading: IconButton(
          key: const Key('voice-list-back'),
          tooltip: MaterialLocalizations.of(context).backButtonTooltip,
          icon: const Icon(Icons.arrow_back),
          onPressed: widget.onBack ?? () => Navigator.maybePop(context),
        ),
      ),
      body: SafeArea(
        top: false,
        child: FutureBuilder<List<VoiceOption>>(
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
            final query = _searchKey(_search.text.trim());
            final hasGenders = catalog.any((voice) => voice.gender != null);
            final visible = catalog.where((voice) {
              if (_gender != null && voice.gender != _gender) return false;
              if (query.isEmpty) return true;
              final text = '${voice.name} ${voice.id} ${voice.description}';
              return _searchKey(text).contains(query);
            }).toList();
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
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
                ),
                if (hasGenders)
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
                          ChoiceChip(
                            key: Key('voice-gender-${gender?.name ?? 'all'}'),
                            label: Text(label),
                            selected: _gender == gender,
                            onSelected: (_) => setState(() => _gender = gender),
                          ),
                      ],
                    ),
                  ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
                  child: Text(
                    strings.installedVoices(catalog.length),
                    style: theme.textTheme.bodySmall,
                  ),
                ),
                Expanded(
                  child: visible.isEmpty
                      ? Center(child: Text(strings.noMatchingVoices))
                      : ListView.separated(
                          padding: const EdgeInsets.fromLTRB(12, 0, 12, 16),
                          itemCount: visible.length,
                          separatorBuilder: (context, _) =>
                              const Divider(height: 1),
                          itemBuilder: (context, index) {
                            final voice = visible[index];
                            final active = widget.selectedVoiceId == voice.id;
                            final description = voice.description;
                            return ListTile(
                              key: Key('voice-row-${voice.id}'),
                              leading: _VoiceAvatar(voice),
                              title: Text(voice.name),
                              subtitle: Text(
                                description.isEmpty || description == voice.name
                                    ? switch (voice.gender) {
                                        VoiceGender.female =>
                                          strings.voiceFilterFemale,
                                        VoiceGender.male =>
                                          strings.voiceFilterMale,
                                        null => voice.id,
                                      }
                                    : description,
                              ),
                              selected: active,
                              trailing: active
                                  ? Icon(
                                      Icons.check,
                                      semanticLabel: strings.selectedVoice,
                                    )
                                  : null,
                              onTap: widget.onSelectVoice == null
                                  ? null
                                  : () => widget.onSelectVoice!(
                                      voice.id,
                                      voice.name,
                                    ),
                            );
                          },
                        ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}

class _VoiceAvatar extends StatelessWidget {
  const _VoiceAvatar(this.voice);

  final VoiceOption voice;

  @override
  Widget build(BuildContext context) {
    final file = voice.avatarFile;
    final asset = voice.avatarAsset;
    const fallback = Icon(Icons.person_outline);
    return CircleAvatar(
      child: file == null && asset == null
          ? fallback
          : ClipOval(
              child: SizedBox.square(
                dimension: 40,
                child: file != null
                    ? Image.file(
                        file,
                        fit: BoxFit.cover,
                        excludeFromSemantics: true,
                        errorBuilder: (_, _, _) => _bundled(asset, fallback),
                      )
                    : _bundled(asset, fallback),
              ),
            ),
    );
  }

  Widget _bundled(String? asset, Widget fallback) => asset == null
      ? fallback
      : Image.asset(
          asset,
          fit: BoxFit.cover,
          excludeFromSemantics: true,
          errorBuilder: (_, _, _) => fallback,
        );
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
