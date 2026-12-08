import 'dart:convert';
import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:vie_app/theme/app_theme.dart';

import 'night_reading.dart';
import 'playback.dart';

class AppPreferences {
  AppPreferences._(this.file, this._values);

  final File file;
  (Locale, ThemeMode, double, int, NightReadingSettings) _values;
  Future<void> _pending = Future.value();

  Locale get locale => _values.$1;
  ThemeMode get theme => _values.$2;
  double get speed => _values.$3;
  int get paragraphPauseSeconds => _values.$4;
  NightReadingSettings get nightReading => _values.$5;

  static Future<AppPreferences> load(
    File file, {
    Locale systemLocale = const Locale('en'),
  }) async {
    final defaults = (
      systemLocale.languageCode == 'vi'
          ? const Locale('vi')
          : const Locale('en'),
      AppTheme.defaultMode,
      1.0,
      PlaybackController.defaultParagraphPauseSeconds,
      const NightReadingSettings(),
    );
    try {
      final data = jsonDecode(await file.readAsString());
      if (data is Map) {
        final locale = data['language'] == 'en'
            ? const Locale('en')
            : defaults.$1;
        final theme = ThemeMode.values.firstWhere(
          (mode) => mode.name == data['theme'],
          orElse: () => defaults.$2,
        );
        final speed = data['speed'];
        final pause = data['paragraphPauseSeconds'];
        return AppPreferences._(file, (
          locale,
          theme,
          speed is num && PlaybackController.speeds.contains(speed)
              ? speed.toDouble()
              : defaults.$3,
          pause is int && PlaybackController.paragraphPauseOptions.contains(pause)
              ? pause
              : defaults.$4,
          NightReadingSettings.fromJson(data['nightReading']),
        ));
      }
    } on FileSystemException {
      // A fresh installation has no preferences file.
    } on FormatException {
      // Recover the default settings if the saved file is malformed.
    }
    return AppPreferences._(file, defaults);
  }

  Future<void> save(
    Locale locale,
    ThemeMode theme,
    double speed,
    int paragraphPauseSeconds, {
    NightReadingSettings? nightReading,
  }) {
    final next = (
      locale,
      theme,
      speed,
      paragraphPauseSeconds,
      nightReading ?? this.nightReading,
    );
    if (_values == next) return _pending;
    _values = next;
    final contents = jsonEncode({
      'language': locale.languageCode,
      'theme': theme.name,
      'speed': speed,
      'paragraphPauseSeconds': paragraphPauseSeconds,
      'nightReading': next.$5.toJson(),
    });
    _pending = _pending.then((_) async {
      try {
        final temp = File('${file.path}.tmp');
        await temp.writeAsString(contents, flush: true);
        await temp.rename(file.path);
      } on FileSystemException catch (error) {
        debugPrint('Saving app preferences: $error');
      }
    });
    return _pending;
  }
}
