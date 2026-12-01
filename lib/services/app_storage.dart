import 'dart:convert';
import 'dart:io';

import 'cit_playback.dart';
import 'playback.dart';

typedef StorageUsage = ({int engineBytes, int audioBytes});

class EngineDownloadInProgress implements Exception {
  const EngineDownloadInProgress();
}

class AppStorage {
  const AppStorage({
    required this.modelsRoot,
    required this.support,
    required this.audioDir,
    required this.sectionCache,
    required this.waitForAudioWrites,
    required this.deleteReaderAudio,
    this.prepareEngineDeletion,
  });

  final Directory modelsRoot;
  final Directory support;
  final Directory audioDir;
  final Directory sectionCache;
  final Future<void> Function() waitForAudioWrites;
  final Future<void> Function(Iterable<String>) deleteReaderAudio;
  final Future<void> Function(ReaderEngine)? prepareEngineDeletion;

  static const _engineFolders = {
    ReaderEngine.kokoro: 'kokoro',
    ReaderEngine.supertonic: 'supertonic',
    ReaderEngine.vieneu: 'vieneu_turbo',
    ReaderEngine.nano: 'vieneu_nano',
  };

  Set<String> get _modelRoots => {
    modelsRoot.path,
    '${support.path}/vieneu-models',
  };

  Iterable<String> _downloadPaths(ReaderEngine engine) sync* {
    yield '${modelsRoot.path}/.engine-downloads/${engine.modelId}';
    yield '${support.path}/engine-downloads/${engine.modelId}';
  }

  Future<List<String>> _engineFiles(ReaderEngine engine) async {
    final folder = _engineFolders[engine]!;
    final paths = [for (final root in _modelRoots) '$root/$folder'];
    if (engine.isVieNeu) {
      final other = engine == ReaderEngine.vieneu
          ? ReaderEngine.nano
          : ReaderEngine.vieneu;
      final otherFolder = _engineFolders[other]!;
      final otherPaths = [
        for (final root in _modelRoots) '$root/$otherFolder',
        ..._downloadPaths(other),
      ];
      final otherTypes = await Future.wait(
        otherPaths.map(
          (path) => FileSystemEntity.type(path, followLinks: false),
        ),
      );
      if (otherTypes.every((type) => type == FileSystemEntityType.notFound) &&
          (engine == ReaderEngine.vieneu ||
              await Future.wait(paths.map((path) => Directory(path).exists()))
                  .then((found) => found.contains(true)))) {
        for (final root in _modelRoots) {
          paths.addAll(['$root/moss_onnx', '$root/sea_g2p.bin']);
        }
      }
      // Both VieNeu variants use this folder, including user-created voices.
    }
    return [...paths, ..._downloadPaths(engine)];
  }

  Future<Map<ReaderEngine, int>> engineSizes() async => {
    for (final engine in ReaderEngine.values)
      if (await _sumSizes(await _engineFiles(engine)) case final bytes
          when bytes > 0)
        engine: bytes,
  };

  Future<void> deleteEngine(ReaderEngine engine) async {
    await prepareEngineDeletion?.call(engine);
    await waitForAudioWrites();
    for (final path in await _engineFiles(engine)) {
      final type = await FileSystemEntity.type(path, followLinks: false);
      if (type == FileSystemEntityType.directory) {
        await Directory(path).delete(recursive: true);
      } else if (type == FileSystemEntityType.file) {
        await File(path).delete();
      } else if (type == FileSystemEntityType.link) {
        await Link(path).delete();
      }
    }
  }

  Iterable<String> get _enginePaths sync* {
    for (final root in _modelRoots) {
      for (final name in const [
        'kokoro',
        'supertonic',
        'vieneu_turbo',
        'vieneu_nano',
        'moss_onnx',
        'voices',
        'sea_g2p.bin',
      ]) {
        yield '$root/$name';
      }
    }
    yield '${modelsRoot.path}/.engine-downloads';
    yield '${support.path}/engine-downloads';
  }

  Set<String> get _localAudioPaths => {audioDir.path, sectionCache.path};

  Future<StorageUsage> measure() async {
    final recordings = await _readerRecordings();
    final engineBytes = await _sumSizes(_enginePaths);
    final audioBytes = await _sumSizes([
      ..._localAudioPaths,
      ...recordings.values,
    ]);
    return (engineBytes: engineBytes, audioBytes: audioBytes);
  }

  Future<void> clearGeneratedAudio() async {
    await waitForAudioWrites();
    final recordings = await _readerRecordings();
    for (final path in _localAudioPaths) {
      if (await FileSystemEntity.type(path, followLinks: false) ==
          FileSystemEntityType.directory) {
        await Directory(path).delete(recursive: true);
      }
    }
    if (recordings.isNotEmpty) {
      await deleteReaderAudio(recordings.keys);
      if (await _sumSizes(recordings.values) != 0) {
        throw FileSystemException('Reader recordings remain after cleanup');
      }
    }
  }

  Future<Map<String, String>> _readerRecordings() async {
    final history = '${support.path}/history';
    final index = File('$history/entries.json');
    if (!await index.exists()) return {};
    final rows = jsonDecode(await index.readAsString()) as List;
    final recordings = <String, String>{};
    for (final row in rows.whereType<Map>()) {
      if (row['mode'] != LocalHistoryStore.sectionMode) continue;
      final id = row['id'];
      final format = row['format'];
      if (id is String &&
          _historyId.hasMatch(id) &&
          (format == 'wav' || format == 'mp3')) {
        recordings[id] = '$history/$id.$format';
      }
    }
    return recordings;
  }

  static final _historyId = RegExp(r'^[A-Za-z0-9_-]+$');

  static Future<int> _sumSizes(Iterable<String> paths) async {
    var bytes = 0;
    for (final path in paths) {
      final type = await FileSystemEntity.type(path, followLinks: false);
      if (type == FileSystemEntityType.file) {
        bytes += await _fileSize(path);
      } else if (type == FileSystemEntityType.directory) {
        await for (final entry in Directory(
          path,
        ).list(recursive: true, followLinks: false)) {
          if (entry is File) bytes += await _fileSize(entry.path);
        }
      }
    }
    return bytes;
  }

  static Future<int> _fileSize(String path) async {
    final stat = await FileStat.stat(path);
    return stat.type == FileSystemEntityType.file ? stat.size : 0;
  }
}
