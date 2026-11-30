import 'dart:io';

/// Persists whether the first-run setup flow has been completed.
abstract class SetupStore {
  bool get isComplete;
  Future<void> setComplete();
}

/// File-backed store; [root] is the Android app data directory in production.
class FileSetupStore implements SetupStore {
  FileSetupStore(this.root);

  final Directory root;

  File get _marker => File('${root.path}/setup_complete.marker');

  Future<DateTime> firstLaunchDate(DateTime startedAt) async {
    final stamp = File('${root.path}/first_launch.txt');
    var firstLaunch = startedAt;
    try {
      if (await stamp.exists()) {
        final saved = DateTime.tryParse(await stamp.readAsString());
        if (saved != null) return saved;
      }
      // Older installs did not record startup. Use their earliest setup file.
      for (final file in [_marker, File('${root.path}/library.json')]) {
        final stat = await file.stat();
        if (stat.type == FileSystemEntityType.file &&
            stat.modified.isBefore(firstLaunch)) {
          firstLaunch = stat.modified;
        }
      }
      await root.create(recursive: true);
      await stamp.writeAsString(firstLaunch.toIso8601String(), flush: true);
    } on FileSystemException {
      // Startup and library access can proceed without a writable stamp.
    }
    return firstLaunch;
  }

  @override
  bool get isComplete => _marker.existsSync();

  @override
  Future<void> setComplete() async {
    await root.create(recursive: true);
    await _marker.create();
  }
}

class MemorySetupStore implements SetupStore {
  MemorySetupStore({this.isComplete = false});

  @override
  bool isComplete;

  @override
  Future<void> setComplete() async => isComplete = true;
}
