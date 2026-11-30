import 'dart:io';

/// Picks the first candidate where a probe file can be written and removed.
Future<String> pickWritableRoot(Iterable<String> candidates) async {
  for (final path in candidates) {
    try {
      final dir = Directory(path);
      if (!dir.existsSync()) await dir.create(recursive: true);
      final probe = File('${dir.path}/.vieneu_probe');
      await probe.writeAsString('ok');
      await probe.delete();
      return dir.path;
    } catch (_) {
      // Android reports Directory.current as '/' (read-only); keep looking.
    }
  }
  throw StateError('no writable app data directory');
}

Future<String> appDataRoot() =>
    pickWritableRoot([Directory.current.path, Directory.systemTemp.path]);
