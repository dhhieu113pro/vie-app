import 'dart:async';

import 'package:flutter/foundation.dart';

enum NightReadingMode { off, on, system, scheduled }

/// Page colour while Night Reading is off.
enum ReadingPage { white, paper }

@immutable
class NightReadingSettings {
  const NightReadingSettings({
    this.mode = NightReadingMode.off,
    this.startMinute = 21 * 60,
    this.endMinute = 6 * 60,
    this.page,
    this.textSize = defaultTextSize,
  }) : assert(startMinute >= 0 && startMinute < 1440),
       assert(endMinute >= 0 && endMinute < 1440);

  static const defaultTextSize = 17.0;
  static const minTextSize = 13.0;
  static const maxTextSize = 29.0;

  final NightReadingMode mode;
  final int startMinute;
  final int endMinute;

  /// Null follows the app theme.
  final ReadingPage? page;
  final double textSize;

  factory NightReadingSettings.fromJson(Object? json) {
    if (json is! Map) return const NightReadingSettings();
    int minute(Object? value, int fallback) =>
        value is int && value >= 0 && value < 1440 ? value : fallback;
    final textSize = json['textSize'];
    return NightReadingSettings(
      page: ReadingPage.values.asNameMap()[json['page']],
      textSize: textSize is num
          ? textSize.toDouble().clamp(minTextSize, maxTextSize)
          : defaultTextSize,
      mode: NightReadingMode.values.firstWhere(
        (mode) => mode.name == json['mode'],
        orElse: () => NightReadingMode.off,
      ),
      startMinute: minute(json['startMinute'], 21 * 60),
      endMinute: minute(json['endMinute'], 6 * 60),
    );
  }

  Map<String, Object?> toJson() => {
    'page': page?.name,
    'textSize': textSize,
    'mode': mode.name,
    'startMinute': startMinute,
    'endMinute': endMinute,
  };

  NightReadingSettings copyWith({
    NightReadingMode? mode,
    int? startMinute,
    int? endMinute,
    ReadingPage? page,
    double? textSize,
  }) => NightReadingSettings(
    page: page ?? this.page,
    textSize: textSize ?? this.textSize,
    mode: mode ?? this.mode,
    startMinute: startMinute ?? this.startMinute,
    endMinute: endMinute ?? this.endMinute,
  );

  bool activeAt(DateTime localTime, {required bool systemDark}) {
    final minute = localTime.hour * 60 + localTime.minute;
    return switch (mode) {
      NightReadingMode.off => false,
      NightReadingMode.on => true,
      NightReadingMode.system => systemDark,
      NightReadingMode.scheduled => startMinute == endMinute
          ? false
          : startMinute < endMinute
          ? minute >= startMinute && minute < endMinute
          : minute >= startMinute || minute < endMinute,
    };
  }

  // Construct the next boundary in local time, not by adding 24 elapsed
  // hours. A day containing a daylight-saving transition need not be 24 hours.
  DateTime? nextChangeAfter(DateTime time) {
    if (mode != NightReadingMode.scheduled || startMinute == endMinute) {
      return null;
    }
    final local = time.toLocal();
    final candidates = <DateTime>[
      for (var day = 0; day <= 1; day++)
        for (final minute in [startMinute, endMinute])
          DateTime(
            local.year,
            local.month,
            local.day + day,
            minute ~/ 60,
            minute % 60,
          ),
    ]..sort();
    return candidates.firstWhere((candidate) => candidate.isAfter(time));
  }

  @override
  bool operator ==(Object other) =>
      other is NightReadingSettings &&
      other.mode == mode &&
      other.page == page &&
      other.textSize == textSize &&
      other.startMinute == startMinute &&
      other.endMinute == endMinute;

  @override
  int get hashCode =>
      Object.hash(mode, startMinute, endMinute, page, textSize);
}

class NightReadingController extends ChangeNotifier {
  NightReadingController({
    required NightReadingSettings settings,
    required bool systemDark,
    DateTime Function()? clock,
    bool automatic = true,
  }) : _settings = settings,
       _systemDark = systemDark,
       _clock = clock ?? DateTime.now,
       _automatic = automatic {
    _automaticActive = _baseActive(_clock());
    _scheduleTick();
  }

  final DateTime Function() _clock;
  final bool _automatic;
  NightReadingSettings _settings;
  bool _systemDark;
  late bool _automaticActive;
  bool? _override;
  DateTime? _overrideUntil;
  Timer? _timer;

  NightReadingSettings get settings => _settings;
  bool get active => _override ?? _automaticActive;

  bool _baseActive(DateTime time) =>
      _settings.activeAt(time.toLocal(), systemDark: _systemDark);

  void setSettings(NightReadingSettings settings) {
    if (settings == _settings) return;
    _settings = settings;
    _override = null;
    _overrideUntil = null;
    _automaticActive = _baseActive(_clock());
    _scheduleTick();
    notifyListeners();
  }

  void toggle() {
    refresh();
    if (_settings.mode == NightReadingMode.off ||
        _settings.mode == NightReadingMode.on) {
      setSettings(
        _settings.copyWith(
          mode: active ? NightReadingMode.off : NightReadingMode.on,
        ),
      );
      return;
    }
    _override = !active;
    _overrideUntil = _settings.nextChangeAfter(_clock());
    notifyListeners();
  }

  /// Picks a page colour; null is the dark Night Reading page.
  void setPage(ReadingPage? page) {
    if (active != (page == null)) toggle();
    _setStyle(_settings.copyWith(page: page));
  }

  void setTextSize(double size) => _setStyle(_settings.copyWith(textSize: size));

  // Unlike [setSettings], this leaves a manual override of the schedule alone.
  void _setStyle(NightReadingSettings settings) {
    if (settings == _settings) return;
    _settings = settings;
    notifyListeners();
  }

  void refresh({bool? systemDark}) {
    final wasActive = active;
    if (systemDark != null) _systemDark = systemDark;
    final now = _clock();
    final base = _baseActive(now);
    final end = _overrideUntil;
    if (base != _automaticActive || (end != null && !now.isBefore(end))) {
      _override = null;
      _overrideUntil = null;
    }
    _automaticActive = base;
    _scheduleTick();
    if (active != wasActive) notifyListeners();
  }

  void _scheduleTick() {
    _timer?.cancel();
    if (!_automatic || _settings.mode != NightReadingMode.scheduled) return;
    // Check on the next clock minute. Rechecking every minute also catches
    // manual clock and time zone changes while the app is open.
    final now = _clock();
    final elapsed = now.second * 1000 + now.millisecond;
    _timer = Timer(Duration(milliseconds: 60000 - elapsed), () => refresh());
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }
}
