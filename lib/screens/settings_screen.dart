import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:vie_app/theme/app_palette.dart';
import 'package:vie_app/l10n/locale_controller.dart';
import 'package:vie_app/l10n/strings.dart';
import 'package:vie_app/screens/open_source_credits_screen.dart';
import 'package:vie_app/screens/permissions_screen.dart';
import 'package:vie_app/screens/privacy_policy_screen.dart';
import 'package:vie_app/screens/storage_screen.dart';
import 'package:vie_app/services/app_storage.dart';
import 'package:vie_app/services/playback.dart';
import 'package:vie_app/services/playback_buffer.dart';
import 'package:vie_app/theme/app_theme.dart';
import 'package:vie_app/widgets/vie_logo.dart';
import 'package:vie_app/widgets/night_reading.dart';

class SettingsScreen extends StatelessWidget {
  const SettingsScreen({
    super.key,
    required this.localeController,
    required this.themeModeController,
    this.onOpenEngines,
    this.onOpenVoiceClone,
    this.onOpenWelcome,
    this.bufferSettings,
    this.playback,
    this.storage,
  });

  final LocaleController localeController;
  final ThemeModeController themeModeController;
  final VoidCallback? onOpenEngines;
  final VoidCallback? onOpenVoiceClone;
  final VoidCallback? onOpenWelcome;
  final PlaybackBuffer? bufferSettings;
  final PlaybackController? playback;
  final AppStorage? storage;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: Listenable.merge([
      localeController,
      themeModeController,
      playback,
    ]),
    builder: (context, _) {
      final s = AppStrings(localeController.value);
      final theme = Theme.of(context);
      final engine = playback?.readerEngine;
      final readerBuffer = engine == null || engine.isVieNeu
          ? bufferSettings
          : null;
      final showReaderSettings =
          onOpenEngines != null ||
          onOpenVoiceClone != null ||
          playback != null ||
          readerBuffer != null;
      return ColoredBox(
        color: theme.scaffoldBackgroundColor,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
          children: [
            NightReadingTitle(
              child: BrandedTitle(s.settingsTitle, style: theme.textTheme.headlineLarge),
            ),
            const SizedBox(height: 16),
            if (showReaderSettings) ...[
              _GroupLabel(s.voiceAndReader),
              _SettingsGroup([
                if (onOpenEngines != null)
                  _SettingRow(
                    key: const Key('settings-engines'),
                    icon: Icons.memory,
                    title: s.activeEngine,
                    subtitle: playback?.isSwitchingEngine == true
                        ? s.switchingEngine
                        : engine?.label ?? s.engineList,
                    onTap: playback?.isSwitchingEngine == true
                        ? null
                        : onOpenEngines,
                  ),
                if (onOpenVoiceClone != null)
                  _SettingRow(
                    key: const Key('settings-voice-clone'),
                    icon: Icons.mic,
                    title: s.myVoices,
                    subtitle: s.myVoicesSubtitle,
                    onTap: onOpenVoiceClone,
                  ),
                if (playback case final player?)
                  _SettingRow(
                    icon: Icons.timer_outlined,
                    title: s.settingsParagraphPause,
                    trailing: DropdownButton<int>(
                      key: const Key('settings-paragraph-pause'),
                      value: player.paragraphPauseSeconds,
                      underline: const SizedBox.shrink(),
                      items: [
                        for (final seconds
                            in PlaybackController.paragraphPauseOptions)
                          DropdownMenuItem(
                            value: seconds,
                            child: Text('$seconds s'),
                          ),
                      ],
                      onChanged: (value) {
                        if (value != null) player.setParagraphPause(value);
                      },
                    ),
                  ),
                if (readerBuffer case final buffer?)
                  _SettingRow(
                    icon: Icons.layers_outlined,
                    title: s.playbackBuffer,
                    subtitle: s.playbackBufferSubtitle,
                    trailing: ValueListenableBuilder<int>(
                      valueListenable: buffer,
                      builder: (context, selected, _) => DropdownButton<int>(
                        key: const Key('settings-playback-buffer'),
                        value: selected,
                        underline: const SizedBox.shrink(),
                        items: [
                          for (final sections in PlaybackBuffer.options)
                            DropdownMenuItem(
                              value: sections,
                              child: Text('$sections'),
                            ),
                        ],
                        onChanged: (value) {
                          if (value != null) buffer.setSections(value);
                        },
                      ),
                    ),
                  ),
              ]),
              const SizedBox(height: 24),
            ],
            _GroupLabel(s.generalSettings),
            _SettingsGroup([
              if (NightReadingScope.of(context) != null)
                _SettingRow(
                  key: const Key('settings-night-reading'),
                  icon: Icons.dark_mode_outlined,
                  title: localeController.value.languageCode == 'vi'
                      ? 'Đọc ban đêm'
                      : 'Night Reading',
                  onTap: () => Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => const NightReadingSettingsPage(),
                    ),
                  ),
                ),
              _SettingRow(
                key: const Key('settings-language-appearance'),
                icon: Icons.translate,
                title: s.appearanceLanguage,
                subtitle:
                    '${_languageLabel(s, localeController.value)} · '
                    '${_themeLabel(s, themeModeController.value)}',
                onTap: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => _LanguageAppearanceScreen(
                      localeController: localeController,
                      themeModeController: themeModeController,
                    ),
                  ),
                ),
              ),
              if (storage case final appStorage?)
                _SettingRow(
                  key: const Key('settings-storage'),
                  icon: Icons.storage,
                  title: s.storageTitle,
                  onTap: () => Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => StorageScreen(
                        strings: s,
                        storage: appStorage,
                        playback: playback,
                      ),
                    ),
                  ),
                ),
              _SettingRow(
                key: const Key('settings-permissions'),
                icon: Icons.shield_outlined,
                title: s.permissionsTitle,
                onTap: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => PermissionsScreen(
                      strings: s,
                      showNotifications: Platform.isAndroid,
                    ),
                  ),
                ),
              ),
              _SettingRow(
                key: const Key('settings-privacy-policy'),
                icon: Icons.privacy_tip_outlined,
                title: s.privacyPolicy,
                onTap: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => PrivacyPolicyScreen(strings: s),
                  ),
                ),
              ),
              _SettingRow(
                key: const Key('settings-open-source-credits'),
                icon: Icons.code,
                title: s.openSourceCredits,
                onTap: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => OpenSourceCreditsScreen(strings: s),
                  ),
                ),
              ),
              _SettingRow(
                key: const Key('settings-welcome'),
                icon: Icons.menu_book,
                title: s.setupTitle,
                subtitle: s.setupSubtitle,
                onTap: onOpenWelcome,
              ),
              if (NightReadingScope.of(context) != null)
                _SettingRow(
                  key: const Key('settings-night-reading'),
                  icon: Icons.dark_mode_outlined,
                  title: localeController.value.languageCode == 'vi'
                      ? 'Đọc ban đêm'
                      : 'Night Reading',
                  onTap: () => Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => const NightReadingSettingsPage(),
                    ),
                  ),
                ),
            ]),
          ],
        ),
      );
    },
  );
}

String _languageLabel(AppStrings s, Locale locale) =>
    locale.languageCode == 'en' ? s.languageEn : s.languageVi;

String _themeLabel(AppStrings s, ThemeMode mode) => switch (mode) {
  ThemeMode.light => s.themeLight,
  ThemeMode.dark => s.themeDark,
  ThemeMode.system => s.themeAuto,
};

class _LanguageAppearanceScreen extends StatelessWidget {
  const _LanguageAppearanceScreen({
    required this.localeController,
    required this.themeModeController,
  });

  final LocaleController localeController;
  final ThemeModeController themeModeController;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: Listenable.merge([localeController, themeModeController]),
    builder: (context, _) {
      final s = AppStrings(localeController.value);
      final theme = Theme.of(context);
      return Scaffold(
        appBar: AppBar(
          leadingWidth: 136,
          actions: const [NightReadingButton()],
          leading: TextButton.icon(
            key: const Key('settings-appearance-back'),
            onPressed: () => Navigator.of(context).pop(),
            icon: const Icon(Icons.chevron_left),
            label: Text(s.settingsTitle, maxLines: 1),
            style: TextButton.styleFrom(
              foregroundColor: theme.colorScheme.onSurface,
            ),
          ),
        ),
        body: SafeArea(
          top: false,
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
            children: [
              BrandedTitle(s.appearanceLanguage, style: theme.textTheme.headlineLarge, maxLines: 2),
              const SizedBox(height: 24),
              _GroupLabel(s.languageGroup),
              _SettingsGroup([
                for (final locale in const [Locale('vi'), Locale('en')])
                  _SettingRow(
                    key: Key('lang-${locale.languageCode}'),
                    title: _languageLabel(s, locale),
                    selected:
                        locale.languageCode ==
                        localeController.value.languageCode,
                    onTap: () => localeController.setLocale(locale),
                  ),
              ]),
              const SizedBox(height: 24),
              _GroupLabel(s.appearanceGroup),
              _SettingsGroup([
                for (final (key, mode) in const [
                  ('theme-light', ThemeMode.light),
                  ('theme-dark', ThemeMode.dark),
                  ('theme-auto', ThemeMode.system),
                ])
                  _SettingRow(
                    key: Key(key),
                    title: _themeLabel(s, mode),
                    selected: themeModeController.value == mode,
                    onTap: () => themeModeController.setMode(mode),
                  ),
              ]),
            ],
          ),
        ),
      );
    },
  );
}

class _GroupLabel extends StatelessWidget {
  const _GroupLabel(this.label);

  final String label;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(14, 0, 14, 7),
      child: Text(
        label,
        style: theme.textTheme.labelMedium?.copyWith(
          color: theme.colorScheme.onSurfaceVariant,
        ),
      ),
    );
  }
}

class _SettingsGroup extends StatelessWidget {
  const _SettingsGroup(this.rows);

  final List<_SettingRow> rows;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final sortedRows = [...rows]
      ..sort((a, b) => a.title.toLowerCase().compareTo(b.title.toLowerCase()));
    return Material(
      color: colors.surface,
      borderRadius: BorderRadius.circular(14),
      clipBehavior: Clip.antiAlias,
      child: Column(
        children: [
          for (var index = 0; index < sortedRows.length; index++) ...[
            if (index > 0)
              Divider(
                height: 1,
                thickness: 1,
                indent: sortedRows[index].icon == null ? 14 : 56,
                color: colors.outlineVariant.withValues(alpha: 0.45),
              ),
            sortedRows[index],
          ],
        ],
      ),
    );
  }
}

class _SettingRow extends StatelessWidget {
  const _SettingRow({
    super.key,
    required this.title,
    this.icon,
    this.subtitle,
    this.onTap,
    this.trailing,
    this.selected,
  });

  final IconData? icon;
  final String title;
  final String? subtitle;
  final VoidCallback? onTap;
  final Widget? trailing;
  final bool? selected;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final p = AppPalette.of(context);
    return Semantics(
      selected: selected,
      child: InkWell(
        onTap: onTap,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 48),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
            child: Row(
              children: [
                if (icon != null) ...[
                  Container(
                    width: 30,
                    height: 30,
                    decoration: BoxDecoration(
                      color: p.primaryContainer,
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Icon(icon, size: 17, color: p.onPrimaryContainer),
                  ),
                  const SizedBox(width: 12),
                ],
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(title, style: theme.textTheme.bodyLarge),
                      if (subtitle != null)
                        Text(
                          subtitle!,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: colors.onSurfaceVariant,
                          ),
                        ),
                    ],
                  ),
                ),
                if (trailing != null)
                  trailing!
                else if (selected == true)
                  Icon(Icons.check, color: colors.onSurface, size: 20)
                else if (onTap != null && selected == null)
                  Icon(
                    Icons.chevron_right,
                    color: colors.onSurfaceVariant,
                    size: 20,
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
