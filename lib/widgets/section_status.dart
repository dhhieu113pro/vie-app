import 'package:material_ui/material_ui.dart';
import 'package:vieneu_app/l10n/strings.dart';
import 'package:vieneu_app/theme/app_palette.dart';

class SectionStatus extends StatelessWidget {
  const SectionStatus({super.key, required this.state, required this.strings});

  final String state;
  final AppStrings strings;

  @override
  Widget build(BuildContext context) {
    final (icon, label) = switch (state) {
      'generating' => (Icons.sync, strings.sectionGenerating),
      'ready' => (Icons.check_circle_outline, strings.sectionGenerated),
      'error' => (Icons.error_outline, strings.sectionFailed),
      _ => (Icons.chevron_right, strings.sectionPending),
    };
    final p = AppPalette.of(context);
    final color = switch (state) {
      'error' => Colors.red,
      'idle' => p.outline,
      _ => p.primary,
    };
    return Tooltip(
      message: label,
      child: Icon(icon, size: 16, color: color),
    );
  }
}
