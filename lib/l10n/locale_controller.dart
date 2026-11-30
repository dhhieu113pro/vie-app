import 'dart:ui';

import 'package:flutter/foundation.dart';

/// Holds the active UI locale and notifies listeners on change.
class LocaleController extends ValueNotifier<Locale> {
  LocaleController(super.initial);

  void setLocale(Locale locale) => value = locale;
}
