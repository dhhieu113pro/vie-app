import 'package:material_ui/material_ui.dart';
import 'package:vieneu_app/data/sample.dart';
import 'package:vieneu_app/l10n/strings.dart';
import 'package:vieneu_app/services/library_store.dart';
import 'package:vieneu_app/services/playback.dart';
import 'package:vieneu_app/theme/app_palette.dart';
import 'package:vieneu_app/theme/design_tokens.dart';
import 'package:vieneu_app/widgets/document_updated_at.dart';

/// Stitch reading-history sheet, backed by the engine's real history when a
/// [playback] controller is injected.
class HistoryScreen extends StatefulWidget {
  const HistoryScreen({
    super.key,
    required this.locale,
    this.playback,
    this.onSelect,
    this.library,
  });

  final Locale locale;
  final PlaybackController? playback;
  final ValueChanged<HistoryItem>? onSelect;
  final LibraryStore? library;

  @override
  State<HistoryScreen> createState() => _HistoryScreenState();
}

class _HistoryScreenState extends State<HistoryScreen> {
  AppPalette get p => AppPalette.of(context);

  @override
  void initState() {
    super.initState();
    widget.playback?.refreshHistory();
  }

  String _time(int ms) {
    if (ms <= 0) return '';
    final d = DateTime.fromMillisecondsSinceEpoch(ms);
    return '${d.day}/${d.month}/${d.year} '
        '${d.hour.toString().padLeft(2, '0')}:'
        '${d.minute.toString().padLeft(2, '0')}';
  }

  Widget _entryTimestamp(HistoryItem entry, AppStrings s) {
    final document = widget.library?.findDocument(entry.title, entry.text);
    if (document != null || entry.audioUrl.isEmpty) {
      return DocumentUpdatedAt(
        date: document?.updatedAt ?? entry.date,
        strings: s,
      );
    }
    return _timestamp(_time(entry.timestamp));
  }

  Widget _timestamp(String text) =>
      Text(text, style: AppType.bodySm.copyWith(color: p.inkSoft));

  @override
  Widget build(BuildContext context) {
    final s = AppStrings(widget.locale);
    final controller = widget.playback;
    Widget list(BuildContext context) => ListView(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Container(
              width: 44,
              height: 44,
              decoration: BoxDecoration(
                color: p.surface,
                shape: BoxShape.circle,
                boxShadow: [BoxShadow(color: Color(0x08000000), blurRadius: 8)],
              ),
              child: IconButton(
                key: Key('history-clear'),
                icon: Icon(Icons.delete, size: 20),
                color: p.ink,
                onPressed: () => controller?.clearHistory(),
              ),
            ),
            Container(
              decoration: BoxDecoration(
                color: p.surface,
                borderRadius: BorderRadius.all(Radius.circular(24)),
                boxShadow: [BoxShadow(color: Color(0x08000000), blurRadius: 8)],
              ),
              child: TextButton(
                key: const Key('history-done'),
                onPressed: () => Navigator.of(context).pop(),
                child: Padding(
                  padding: EdgeInsets.symmetric(horizontal: 12),
                  child: Text(
                    s.done,
                    style: AppType.labelLg.copyWith(color: p.ink),
                  ),
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 20),
        Text(
          s.readingHistoryTitle,
          style: AppType.headlineLg.copyWith(fontSize: 32, height: 1.05),
        ),
        const SizedBox(height: 20),
        if (controller == null)
          for (final entry in SampleData.history)
            _card(entry.excerpt, _timestamp(entry.timestamp), null, '')
        else
          for (final entry in controller.history)
            _card(
              entry.text,
              _entryTimestamp(entry, s),
              () {
                final onSelect = widget.onSelect;
                if (onSelect == null) {
                  controller.restoreHistory(entry);
                } else {
                  onSelect(entry);
                }
              },
              entry.id,
              title: entry.title,
              replay: entry.audioUrl.isEmpty
                  ? null
                  : IconButton(
                      key: Key('history-replay-${entry.id}'),
                      tooltip: s.replayAudio,
                      onPressed: () => controller.playHistory(entry),
                      icon: const Icon(Icons.play_circle_outline),
                    ),
            ),
        if (controller != null && controller.history.isEmpty)
          Padding(
            padding: EdgeInsets.only(top: 24),
            child: Text(
              s.historySubtitle,
              style: AppType.bodyMd.copyWith(color: p.inkSoft),
            ),
          ),
      ],
    );

    if (controller == null) return SafeArea(child: list(context));
    return SafeArea(
      child: ListenableBuilder(
        listenable: Listenable.merge([controller, widget.library]),
        builder: (context, _) => list(context),
      ),
    );
  }

  Widget _card(
    String excerpt,
    Widget timestamp,
    VoidCallback? onTap,
    String id, {
    String title = '',
    Widget? replay,
  }) => GestureDetector(
    key: id.isEmpty ? null : Key('history-entry-$id'),
    onTap: onTap,
    child: Container(
      padding: EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: p.surface,
        borderRadius: BorderRadius.circular(22),
        boxShadow: const [BoxShadow(color: Color(0x08000000), blurRadius: 12)],
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (title.isNotEmpty) ...[
                  Text(
                    title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                  const SizedBox(height: 4),
                ],
                Text(
                  excerpt,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: AppType.bodyMd.copyWith(height: 1.45),
                ),
                const SizedBox(height: 10),
                timestamp,
              ],
            ),
          ),
          if (replay != null) replay,
        ],
      ),
    ),
  );
}
