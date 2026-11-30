import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:vieneu_app/l10n/locale_controller.dart';

void main() {
  test('setLocale notifies listeners', () {
    final c = LocaleController(const Locale('vi'));
    var notifications = 0;
    c.addListener(() => notifications++);
    c.setLocale(const Locale('en'));
    expect(c.value.languageCode, 'en');
    expect(notifications, 1);
  });
}
