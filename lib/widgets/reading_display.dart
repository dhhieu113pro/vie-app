import 'package:material_ui/material_ui.dart';
import 'package:vie_app/l10n/strings.dart';
import 'package:vie_app/services/night_reading.dart';
import 'package:vie_app/theme/design_tokens.dart';
import 'package:vie_app/widgets/night_reading.dart';

/// Opens the page colour and text size choices.
class ReadingDisplayButton extends StatelessWidget {
  const ReadingDisplayButton({super.key, required this.strings});

  final AppStrings strings;

  @override
  Widget build(BuildContext context) {
    if (NightReadingScope.of(context) == null) return const SizedBox.shrink();
    return IconButton(
      key: const Key('reading-display'),
      tooltip: strings.readingDisplay,
      icon: const Icon(Icons.format_size),
      onPressed: () => showModalBottomSheet<void>(
        context: context,
        isScrollControlled: true,
        useSafeArea: true,
        clipBehavior: Clip.antiAlias,
        builder: (_) => NightReadingSurface(
          usePage: true,
          child: _ReadingDisplay(strings: strings),
        ),
      ),
    );
  }
}

class _ReadingDisplay extends StatelessWidget {
  const _ReadingDisplay({required this.strings});

  final AppStrings strings;

  @override
  Widget build(BuildContext context) {
    final controller = NightReadingScope.of(context)!.notifier!;
    final theme = Theme.of(context);
    final selected = NightReadingSurface.pageOf(context);
    final size = controller.settings.textSize;
    return ColoredBox(
      color: theme.scaffoldBackgroundColor,
      child: SafeArea(
        top: false,
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 20, 20, 12),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(strings.pageColor, style: AppType.labelLg),
              const SizedBox(height: 10),
              Row(
                spacing: 10,
                children: [
                  for (final (page, label, color, ink) in [
                    (
                      ReadingPage.white,
                      strings.pageWhite,
                      Colors.white,
                      AppColors.ink,
                    ),
                    (
                      ReadingPage.paper,
                      strings.pagePaper,
                      AppColors.canvas,
                      AppColors.ink,
                    ),
                    (
                      null,
                      strings.pageDark,
                      NightReadingSurface.canvas,
                      NightReadingSurface.ink,
                    ),
                  ])
                    Expanded(
                      child: Semantics(
                        selected: page == selected,
                        child: OutlinedButton(
                          key: Key('reading-page-${page?.name ?? 'dark'}'),
                          style: OutlinedButton.styleFrom(
                            minimumSize: const Size(0, 56),
                            padding: const EdgeInsets.symmetric(horizontal: 8),
                            backgroundColor: color,
                            foregroundColor: ink,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(12),
                            ),
                            side: page == selected
                                ? BorderSide(
                                    color: theme.colorScheme.primary,
                                    width: 3,
                                  )
                                : BorderSide(
                                    color: theme.colorScheme.outlineVariant,
                                  ),
                          ),
                          onPressed: () => controller.setPage(page),
                          child: Text(label),
                        ),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 20),
              Text(strings.textSize, style: AppType.labelLg),
              Row(
                children: [
                  const Text('A', style: TextStyle(fontSize: 15)),
                  Expanded(
                    child: Slider(
                      key: const Key('reading-text-size'),
                      value: size,
                      min: NightReadingSettings.minTextSize,
                      max: NightReadingSettings.maxTextSize,
                      divisions: 8,
                      label: '${size.round()}',
                      onChanged: controller.setTextSize,
                    ),
                  ),
                  const Text('A', style: TextStyle(fontSize: 26)),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
