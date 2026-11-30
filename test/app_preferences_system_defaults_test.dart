import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vieneu_app/services/app_preferences.dart';

Future<File> emptyPrefs() async {
  final dir = await Directory.systemTemp.createTemp('vieneu-prefs-');
  return File('${dir.path}/preferences.json');
}

void main() {
  test('fresh preferences follow a Vietnamese system locale and default to dark',
      () async {
    final preferences = await AppPreferences.load(
      await emptyPrefs(),
      systemLocale: const Locale('vi', 'VN'),
    );
    expect(preferences.locale.languageCode, 'vi');
    expect(preferences.theme, ThemeMode.dark);
  });

  test('saved light and auto choices are preserved', () async {
    final file = await emptyPrefs();
    for (final mode in [ThemeMode.light, ThemeMode.system]) {
      await file.writeAsString('{"theme":"${mode.name}"}');
      final preferences = await AppPreferences.load(file);
      expect(preferences.theme, mode);
    }
  });

  test('fresh preferences use English for any other system locale', () async {
    final preferences = await AppPreferences.load(
      await emptyPrefs(),
      systemLocale: const Locale('en', 'US'),
    );
    expect(preferences.locale.languageCode, 'en');
    expect(preferences.theme, ThemeMode.dark);
  });
}
