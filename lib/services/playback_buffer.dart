import 'dart:io';

import 'package:flutter/foundation.dart';

class PlaybackBuffer extends ValueNotifier<int> {
  PlaybackBuffer({File? file, int sections = defaultSections})
    : _file = file,
      super(_read(file, sections));

  static const defaultSections = 4;
  static const options = [1, 2, 3, 4, 6, 8];

  final File? _file;

  static int _read(File? file, int fallback) {
    try {
      final saved = file == null ? null : int.tryParse(file.readAsStringSync());
      if (options.contains(saved)) return saved!;
    } on FileSystemException {
      // Use the default when there is no saved preference.
    }
    return options.contains(fallback) ? fallback : defaultSections;
  }

  void setSections(int sections) {
    if (!options.contains(sections) || sections == value) return;
    final file = _file;
    if (file != null) {
      try {
        final draft = File('${file.path}.tmp');
        draft.writeAsStringSync('$sections', flush: true);
        draft.renameSync(file.path);
      } on FileSystemException catch (error) {
        debugPrint('Saving the playback buffer failed: $error');
      }
    }
    value = sections;
  }
}
