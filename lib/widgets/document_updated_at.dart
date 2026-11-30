import 'package:material_ui/material_ui.dart';
import 'package:vieneu_app/l10n/strings.dart';

class DocumentUpdatedAt extends StatelessWidget {
  const DocumentUpdatedAt({
    super.key,
    required this.date,
    required this.strings,
  });

  final DateTime date;
  final AppStrings strings;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Text(
      strings.documentUpdatedAt(date),
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: theme.textTheme.bodySmall?.copyWith(
        color: theme.colorScheme.onSurfaceVariant,
      ),
    );
  }
}
