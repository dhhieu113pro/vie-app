import 'package:material_ui/material_ui.dart';
import 'package:vie_app/services/night_reading.dart';
import 'package:vie_app/theme/app_theme.dart';

class NightReadingScope extends InheritedNotifier<NightReadingController> {
  const NightReadingScope({
    super.key,
    required NightReadingController controller,
    required this.locale,
    required super.child,
  }) : super(notifier: controller);

  final Locale locale;

  static NightReadingScope? of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<NightReadingScope>();

  @override
  bool updateShouldNotify(covariant NightReadingScope oldWidget) =>
      locale != oldWidget.locale || super.updateShouldNotify(oldWidget);
}

/// An app-level control stays reachable on tabs, pushed screens, and setup
/// without covering a route's own top-right actions.
class NightReadingFrame extends StatelessWidget {
  const NightReadingFrame({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final scope = NightReadingScope.of(context)!;
    final active = scope.notifier!.active;
    final vi = scope.locale.languageCode == 'vi';
    final label = vi ? 'Đọc ban đêm' : 'Night Reading';
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Material(
          color: Theme.of(context).scaffoldBackgroundColor,
          child: SafeArea(
            bottom: false,
            child: Align(
              alignment: AlignmentDirectional.centerEnd,
              child: Padding(
                padding: const EdgeInsetsDirectional.only(end: 12),
                child: Semantics(
                  label: label,
                  button: true,
                  toggled: active,
                  onTap: scope.notifier!.toggle,
                  excludeSemantics: true,
                  child: IconButton(
                    key: const Key('night-reading-toggle'),
                    isSelected: active,
                    icon: const Icon(Icons.dark_mode_outlined),
                    selectedIcon: const Icon(Icons.dark_mode),
                    onPressed: scope.notifier!.toggle,
                    style: IconButton.styleFrom(
                      minimumSize: const Size.square(48),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
        Expanded(
          child: MediaQuery.removePadding(
            context: context,
            removeTop: true,
            child: child,
          ),
        ),
      ],
    );
  }
}

/// Only the scrollable reading surface receives this palette.
class NightReadingSurface extends StatelessWidget {
  const NightReadingSurface({super.key, required this.child});

  final Widget child;

  static const canvas = Color(0xFF0D0C0B);
  static const ink = Color(0xFFE5D7C3);
  static const mutedInk = Color(0xFFBBAA94);
  static const highlight = Color(0xFF2B231B);

  static bool enabled(BuildContext context) =>
      NightReadingScope.of(context)?.notifier?.active ?? false;

  @override
  Widget build(BuildContext context) {
    final active = enabled(context);
    final regular = Theme.of(context);
    final night = AppTheme.dark();
    final theme = active
        ? night.copyWith(
            colorScheme: night.colorScheme.copyWith(
              surface: canvas,
              onSurface: ink,
              onSurfaceVariant: mutedInk,
              outline: mutedInk,
              outlineVariant: const Color(0xFF4A3D31),
              surfaceContainerLow: const Color(0xFF16130F),
              surfaceContainerHigh: const Color(0xFF1C1713),
              secondaryContainer: highlight,
              onSecondaryContainer: ink,
            ),
            textTheme: regular.textTheme.apply(bodyColor: ink, displayColor: ink),
          )
        : regular;
    return Theme(
      data: theme,
      child: Material(
        color: active ? canvas : Colors.transparent,
        child: child,
      ),
    );
  }
}

class NightReadingSettingsPage extends StatelessWidget {
  const NightReadingSettingsPage({super.key});

  @override
  Widget build(BuildContext context) {
    final scope = NightReadingScope.of(context)!;
    final controller = scope.notifier!;
    final settings = controller.settings;
    final vi = scope.locale.languageCode == 'vi';
    String label(String en, String vietnamese) => vi ? vietnamese : en;
    final names = {
      NightReadingMode.off: label('Off', 'Tắt'),
      NightReadingMode.on: label('On', 'Bật'),
      NightReadingMode.system: label('Follow system', 'Theo hệ thống'),
      NightReadingMode.scheduled: label('Scheduled', 'Theo lịch'),
    };

    Widget timeTile({required bool start}) {
      final minute = start ? settings.startMinute : settings.endMinute;
      final time = TimeOfDay(hour: minute ~/ 60, minute: minute % 60);
      final title = start ? label('Starts at', 'Bắt đầu lúc') : label('Ends at', 'Kết thúc lúc');
      return ListTile(
        key: Key(start ? 'night-reading-start' : 'night-reading-end'),
        title: Text(title),
        trailing: Text(MaterialLocalizations.of(context).formatTimeOfDay(
          time,
          alwaysUse24HourFormat: true,
        )),
        onTap: () async {
          final selected = await showTimePicker(context: context, initialTime: time);
          if (!context.mounted || selected == null) return;
          final picked = selected.hour * 60 + selected.minute;
          final current = controller.settings;
          if (picked == (start ? current.endMinute : current.startMinute)) {
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(content: Text(label(
                'Choose different start and end times.',
                'Chọn giờ bắt đầu và giờ kết thúc khác nhau.',
              ))),
            );
            return;
          }
          controller.setSettings(start
              ? current.copyWith(startMinute: picked)
              : current.copyWith(endMinute: picked));
        },
      );
    }

    return Scaffold(
      appBar: AppBar(title: Text(label('Night Reading', 'Đọc ban đêm'))),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Text(label(
              'Dim the reading page without changing the app theme or pausing narration.',
              'Làm dịu trang đọc mà không đổi giao diện ứng dụng hoặc tạm dừng giọng đọc.',
            )),
            const SizedBox(height: 12),
            for (final mode in NightReadingMode.values)
              ListTile(
                key: Key('night-reading-mode-${mode.name}'),
                title: Text(names[mode]!),
                selected: settings.mode == mode,
                trailing: settings.mode == mode ? const Icon(Icons.check) : null,
                onTap: () => controller.setSettings(settings.copyWith(mode: mode)),
              ),
            if (settings.mode == NightReadingMode.scheduled) ...[
              const Divider(),
              timeTile(start: true),
              timeTile(start: false),
            ],
            const SizedBox(height: 8),
            Text(label(
              'In automatic modes, the moon button overrides the mode until its next change or until you reopen Vie.',
              'Trong chế độ tự động, nút mặt trăng đổi tạm thời cho đến lần chuyển tiếp theo hoặc khi bạn mở lại Vie.',
            )),
          ],
        ),
      ),
    );
  }
}
