import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:material_ui/material_ui.dart';

import '../l10n/strings.dart';
import '../services/cit_playback.dart';
import '../services/voice_clone.dart';
import 'record_voice_screen.dart';
import 'package:vie_app/widgets/vie_logo.dart';
import 'package:vie_app/widgets/night_reading.dart';

class CreateVoiceScreen extends StatefulWidget {
  const CreateVoiceScreen({
    super.key,
    required this.locale,
    required this.client,
    required this.model,
  });

  final Locale locale;
  final VoiceCloneClient client;
  final String model;

  @override
  State<CreateVoiceScreen> createState() => _CreateVoiceScreenState();
}

class _CreateVoiceScreenState extends State<CreateVoiceScreen> {
  final _name = TextEditingController();
  late final String _id = widget.client.newId();
  bool _consent = false;
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  Future<void> _submit({required bool record}) async {
    final s = AppStrings(widget.locale);
    final name = _name.text.trim();
    if (name.isEmpty || !_consent) {
      setState(
        () => _error = name.isEmpty
            ? s.cloneVoiceNameRequired
            : s.cloneVoiceConsentRequired,
      );
      return;
    }
    FocusScope.of(context).unfocus();
    setState(() {
      _busy = true;
      _error = null;
    });
    File? recording;
    try {
      final File? source;
      if (record) {
        recording = await Navigator.of(context).push<File>(
          MaterialPageRoute(
            builder: (_) => RecordVoiceScreen(locale: widget.locale),
          ),
        );
        source = recording;
      } else {
        final picked = await FilePicker.pickFile(
          type: FileType.custom,
          allowedExtensions: ['wav'],
        );
        final path = picked?.path;
        source = path == null ? null : File(path);
      }
      if (!mounted || source == null) return;
      await widget.client.enroll(
        id: _id,
        name: name,
        model: widget.model,
        wav: source,
      );
      if (mounted) {
        setState(() => _busy = false);
        Navigator.of(context).pop(true);
      }
    } catch (error) {
      if (mounted) {
        final detail = error is PlaybackException ? ' ${error.message}' : '';
        setState(() => _error = '${s.cloneCreateFailed}$detail');
      }
    } finally {
      if (recording != null) {
        try {
          await recording.delete();
        } on FileSystemException {
          // The OS may clear its cache when the app is backgrounded.
        }
      }
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = AppStrings(widget.locale);
    final theme = Theme.of(context);
    final hint = theme.textTheme.bodySmall?.copyWith(
      color: theme.colorScheme.onSurfaceVariant,
    );
    return PopScope(
      canPop: !_busy,
      child: Scaffold(
        appBar: AppBar(
        title: BrandedTitle(s.createVoiceTitle),
        actions: const [NightReadingButton()],
      ),
        body: SafeArea(
          child: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              TextField(
                controller: _name,
                enabled: !_busy,
                maxLength: 40,
                decoration: InputDecoration(
                  labelText: s.cloneVoiceName,
                  border: const OutlineInputBorder(),
                ),
              ),
              CheckboxListTile(
                key: const Key('voice-create-consent'),
                title: Text(s.cloneVoiceConsent),
                contentPadding: EdgeInsets.zero,
                value: _consent,
                onChanged: _busy
                    ? null
                    : (value) => setState(() {
                        _consent = value ?? false;
                        _error = null;
                      }),
              ),
              if (_error case final error?)
                Semantics(
                  liveRegion: true,
                  child: Text(
                    error,
                    style: TextStyle(color: theme.colorScheme.error),
                  ),
                ),
              const SizedBox(height: 20),
              Text(s.cloneVoiceSample, style: theme.textTheme.titleMedium),
              const SizedBox(height: 8),
              FilledButton.icon(
                key: const Key('voice-create-record'),
                style: FilledButton.styleFrom(minimumSize: const Size(0, 48)),
                onPressed: _busy ? null : () => _submit(record: true),
                icon: const Icon(Icons.mic),
                label: Text(s.cloneRecordSample),
              ),
              Text(s.cloneRecordHint, style: hint),
              const SizedBox(height: 12),
              OutlinedButton.icon(
                key: const Key('voice-create-upload'),
                style: OutlinedButton.styleFrom(minimumSize: const Size(0, 48)),
                onPressed: _busy ? null : () => _submit(record: false),
                icon: const Icon(Icons.upload_file),
                label: Text(s.cloneChooseWav),
              ),
              Text(s.cloneWavLimit, style: hint),
              if (_busy)
                Padding(
                  padding: const EdgeInsets.only(top: 12),
                  child: Semantics(
                    liveRegion: true,
                    child: Text(s.cloneProcessing),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
