import 'package:material_ui/material_ui.dart';
import 'package:vieneu_app/l10n/strings.dart';
import 'package:vieneu_app/services/playback.dart';

Future<void> showAudioExportDialog(
  BuildContext context,
  AppStrings s, {
  required bool canExportParagraphs,
  required Future<bool> Function(bool, AudioExportDestination) export,
}) async {
  var separate = false;
  final destination = await showDialog<AudioExportDestination>(
    context: context,
    builder: (context) => StatefulBuilder(
      builder: (context, setState) => SimpleDialog(
        title: Text(s.exportAudio),
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 24),
            child: DropdownButton<bool>(
              key: const Key('export-format'),
              isExpanded: true,
              value: separate,
              items: [
                DropdownMenuItem(value: false, child: Text(s.exportFullAudio)),
                if (canExportParagraphs)
                  DropdownMenuItem(
                    value: true,
                    child: Text(s.exportParagraphs),
                  ),
              ],
              onChanged: (value) => setState(() => separate = value ?? false),
            ),
          ),
          for (final (destination, label, icon) in [
            (
              AudioExportDestination.files,
              s.exportFiles,
              Icons.folder_outlined,
            ),
            (
              AudioExportDestination.library,
              s.exportLibrary,
              Icons.library_music_outlined,
            ),
            (AudioExportDestination.share, s.share, Icons.ios_share),
          ])
            SimpleDialogOption(
              key: Key('export-${destination.name}'),
              onPressed: () => Navigator.pop(context, destination),
              child: Row(
                children: [
                  Icon(icon),
                  const SizedBox(width: 12),
                  Expanded(child: Text(label)),
                ],
              ),
            ),
        ],
      ),
    ),
  );
  if (destination == null || !context.mounted) return;
  try {
    final exported = await export(separate, destination);
    if (exported &&
        context.mounted &&
        destination != AudioExportDestination.share) {
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(s.exportComplete)));
    }
  } catch (_) {
    if (context.mounted) {
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(s.exportFailed)));
    }
  }
}
