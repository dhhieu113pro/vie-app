import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'engine_pack_zip.dart';
import 'engine_packs.dart';
import 'ios_engine_archives.dart';
import 'model_download.dart';
import 'reader_replay.dart';
import 'voice_profiles.dart';

/// Installs an engine ZIP, falling back to pinned files when the ZIP is unavailable.
class EnginePackDownloadClient implements ModelDownloadClient {
  EnginePackDownloadClient({
    required this.root,
    required this.pack,
    Uri? manifest,
    this.cachePath,
    this.iosArchives,
    this.canInstall,
    bool useHostedPacks = true,
  }) : manifest = useHostedPacks
           ? manifest ?? catalogUrl
           : null,
       _artworkManifest = useHostedPacks && manifest == null
           ? Uri.https('termux.io.vn', '/tts-engine/v2.json')
           : null;

  static final catalogUrl = Uri.https('termux.io.vn', '/tts-engine/v1.json');

  final String root;
  final EnginePack pack;
  final Uri? manifest;
  final Uri? _artworkManifest;
  final String? cachePath;
  final IosEngineArchives? iosArchives;
  final bool Function()? canInstall;
  Directory get _cache => Directory(
    '${cachePath ?? '$root/.engine-downloads'}/${pack.engine.modelId}',
  );

  File get _journal => File('${_cache.path}/ios-transfer.json');
  List<EnginePackZip>? _pendingZips;
  bool _installInProgress = false;

  /// Reconnect without starting new work, including when iOS relaunched Vie.
  Future<void> restore() async {
    if (iosArchives == null || !await _journal.exists()) return;
    try {
      final data = jsonDecode(await _journal.readAsString()) as Map<String, dynamic>;
      final zips = [
        for (final entry in data['archives'] as List)
          EnginePackZip(Uri.parse(entry['url'] as String), entry['bytes'] as int,
              entry['digest'] as String),
      ];
      final count = pack.assets.any((asset) => asset.isVoice) ? 2 : 1;
      if (zips.length != count ||
          zips.any((zip) => zip.uri.scheme != 'https' || !zip.uri.hasAuthority ||
              zip.bytes <= 0 || !RegExp(r'^[a-f0-9]{64}$').hasMatch(zip.digest))) {
        throw const FormatException('Invalid saved engine archives');
      }
      _pendingZips = zips;
      _installInProgress = data['installing'] == true;
      _totalBytes = zips.fold(0, (total, zip) => total + zip.bytes);
      _doneBytes = (data['bytes'] as int? ?? 0).clamp(0, _totalBytes);
      if (data['active'] == true) {
        _begin(reattach: true);
      } else {
        _status = _snapshot('cancelled');
      }
    } on Exception {
      // Corrupt or inaccessible state must not prevent startup or a new attempt.
    } on TypeError {
      // An older or corrupt journal may not have the current schema.
    }
  }

  Future<void> _saveJob(List<EnginePackZip> zips, {required bool active}) async {
    final journal = _journal;
    await journal.parent.create(recursive: true);
    final temp = File('${journal.path}.tmp');
    await temp.writeAsString(jsonEncode({
      'active': active,
      'installing': _installInProgress,
      'bytes': _doneBytes,
      'archives': [
        for (final zip in zips)
          {'url': zip.uri.toString(), 'bytes': zip.bytes, 'digest': zip.digest},
      ],
    }), flush: true);
    await temp.rename(journal.path);
  }

  DownloadStatus _status = const DownloadStatus();
  HttpClient? _http;
  bool _committing = false;
  Future<void>? _worker;
  bool _cancelled = false;
  String _currentFile = '';
  int _doneBytes = 0;
  int _totalBytes = 0;
  String _phase = 'model';

  @override
  Future<DownloadStatus> status() async => _status;

  @override
  Future<void> start() async => _begin();

  void _begin({bool reattach = false}) {
    if (_worker != null) return;
    _cancelled = false;
    final pending = _pendingZips;
    if (pending == null) _doneBytes = 0;
    _totalBytes = pending?.fold<int>(0, (total, zip) => total + zip.bytes) ??
        (manifest == null ? pack.totalBytes : pack.downloadBytes);
    _phase = 'model';
    _currentFile = '';
    _status = _snapshot('downloading');
    final http = HttpClient()..connectionTimeout = const Duration(seconds: 20);
    _http = http;
    _worker = _download(http, reattach: reattach);
  }

  @override
  Future<void> cancel() async {
    if (_worker == null || _committing) return;
    _cancelled = true;
    _http?.close(force: true);
    await _worker;
  }

  DownloadStatus _snapshot(String state, {String message = ''}) =>
      DownloadStatus(
        state: state,
        doneBytes: _doneBytes,
        totalBytes: _totalBytes,
        phase: _phase,
        percent: state == 'ready' || state == 'applying'
            ? 100
            : (_doneBytes * 100 ~/ _totalBytes).clamp(0, 99),
        currentFile: _currentFile,
        message: message,
      );

  Future<void> _download(HttpClient http, {required bool reattach}) async {
    try {
      final missing = <EngineAsset>[];
      for (final asset in pack.assets) {
        final file = File('$root/${asset.path}');
        if (!await file.exists() || await file.length() != asset.bytes) {
          missing.add(asset);
        }
      }
      final pending = _pendingZips;
      // A killed process can leave every file in place but the receipt still
      // in the fallback namespace. Verify and replay the interrupted install
      // from its original archives instead of treating file sizes as a commit.
      final needsRecovery =
          _installInProgress &&
          pending != null &&
          !await _hasVerifiedReceipt(pending);
      if (missing.isEmpty && !needsRecovery) {
        _doneBytes = _totalBytes;
      } else {
        var zips = _pendingZips;
        for (final uri in [_artworkManifest, manifest].whereType<Uri>()) {
          if (_cancelled || zips != null) break;
          try {
            zips = await EnginePackZip.lookup(http, uri, pack);
            if (zips != null) break;
          } on IOException {
            // Try the next catalog before falling back to pinned files.
          } on TimeoutException {
            // A mirror may be temporarily unavailable.
          }
        }
        if (!_cancelled) {
          if (zips != null) {
            if (iosArchives == null) {
              final drafts = await _transferZips(http, zips);
              if (!_cancelled) await _installZips(zips, drafts);
            } else {
              final drafts = await _transferIosZips(zips, reattach: reattach);
              if (!_cancelled) await _installZips(zips, drafts);
            }
          } else {
            await writeReaderReplayReceipt(Directory(root), pack.engine.modelId);
            await _downloadFiles(http);
          }
        }
      }
      if (iosArchives != null && !_cancelled && _pendingZips != null) {
        if (await _journal.exists()) await _journal.delete();
        _pendingZips = null;
        _installInProgress = false;
      }
      _status = _snapshot(_cancelled ? 'cancelled' : 'ready');
    } catch (error) {
      _status = _cancelled
          ? _snapshot('cancelled')
          : _snapshot('error', message: '$error');
    } finally {
      final pending = _pendingZips;
      if (iosArchives != null && _cancelled && pending != null) {
        try {
          await _saveJob(pending, active: false);
          await iosArchives!.pause(pack.engine.modelId, pending);
        } on Exception catch (error) {
          _status = _snapshot('error', message: '$error');
        }
      }
      http.close(force: true);
      _http = null;
      _worker = null;
    }
  }

  Future<void> _downloadFiles(HttpClient http) async {
    _totalBytes = pack.totalBytes;
    for (final asset in pack.assets) {
      if (_cancelled) break;
      _currentFile = asset.path;
      _status = _snapshot('downloading');
      final target = File('$root/${asset.path}');
      if (!await target.exists() || await target.length() != asset.bytes) {
        await _fetch(http, asset, target);
      } else {
        _doneBytes += asset.bytes;
      }
    }
  }

  Future<List<File>> _transferZips(HttpClient http, List<EnginePackZip> zips) async {
    final cache = _cache;
    await cache.create(recursive: true);
    _totalBytes = zips.fold(0, (total, zip) => total + zip.bytes);
    final drafts = <File>[];
    var completed = 0;
    for (final (index, zip) in zips.indexed) {
      if (_cancelled) break;
      final downloadPhase = index == 0 ? 'archive' : 'voices';
      final draft = File('${cache.path}/${zip.digest}.zip.part');
      drafts.add(draft);
      var initialProgress = true;
      await transferEngineFile(
        zip.uri,
        zip.bytes,
        http,
        draft,
        () => _cancelled,
        (bytes) {
          if (initialProgress || bytes == 0) {
            _phase = initialProgress && bytes > 0 ? 'resuming' : downloadPhase;
          }
          initialProgress = false;
          _doneBytes = completed + bytes;
          _status = _snapshot('downloading');
        },
      );
      completed += zip.bytes;
    }
    return drafts;
  }

  Future<List<File>> _transferIosZips(
    List<EnginePackZip> zips, {
    required bool reattach,
  }) async {
    final client = iosArchives!;
    final modelId = pack.engine.modelId;
    _pendingZips = zips;
    _totalBytes = zips.fold(0, (total, zip) => total + zip.bytes);
    if (!reattach) {
      await _saveJob(zips, active: true);
      if (!_cancelled) await client.start(modelId, zips);
    }
    var missingPolls = 0;
    while (!_cancelled) {
      final progress = await client.progress(modelId, zips);
      if (progress.length != zips.length) {
        throw const ModelDownloadException('Incomplete engine transfer status');
      }
      final drafts = <File>[];
      var done = 0;
      String? error;
      var missingTask = false;
      for (final (index, item) in progress.indexed) {
        if (item['path'] case final String path) {
          drafts.add(File(path));
          done += zips[index].bytes;
        } else if (item['running'] == true) {
          done += (item['bytes'] as int? ?? 0).clamp(0, zips[index].bytes);
        } else {
          missingTask = true;
          error ??= item['error'] as String?;
        }
      }
      _doneBytes = done;
      if (error != null) throw ModelDownloadException(error);
      // A task can briefly disappear from the session before its file callback.
      missingPolls = missingTask ? missingPolls + 1 : 0;
      if (missingPolls >= 3) {
        throw const ModelDownloadException('Engine transfer stopped. Tap Resume to retry.');
      }
      if (drafts.length == zips.length) {
        _phase = 'downloaded';
        _status = _snapshot('applying');
        if (canInstall?.call() != false) return drafts;
      } else {
        _phase = 'model';
        _status = _snapshot('downloading');
      }
      await Future<void>.delayed(const Duration(seconds: 1));
    }
    return const [];
  }

  Future<bool> _hasVerifiedReceipt(List<EnginePackZip> zips) async {
    final receipt = await readReaderReplayReceipt(
      Directory(root),
      pack.engine.modelId,
    );
    return receipt?.model == zips.first.digest &&
        receipt?.voices == zips.last.digest;
  }

  Future<void> _installZips(List<EnginePackZip> zips, List<File> drafts) async {
    final cache = _cache;
    if (_cancelled) return;
    _phase = 'verifying';
    _status = _snapshot('applying');
    for (final (index, zip) in zips.indexed) {
      if (_cancelled) return;
      final draft = drafts[index];
      if (await draft.length() != zip.bytes || !await zip.verify(draft)) {
        await draft.delete();
        throw const FormatException('Engine archive checksum mismatch');
      }
    }
    if (_cancelled) return;
    _phase = 'extracting';
    _status = _snapshot('applying');
    final stage = Directory('${cache.path}/extract');
    if (await stage.exists()) await stage.delete(recursive: true);
    await stage.create();
    try {
      final portraits = <String>[];
      for (final (index, zip) in zips.indexed) {
        final assets = pack.assets.where(
          (asset) => asset.isVoice == (index == 1),
        );
        portraits.addAll(
          await zip.extract(
            drafts[index],
            stage,
            assets.toList(),
            () => _cancelled,
            optionalPortraits: index == 1
                ? voicePortraitFiles(pack.engine.modelId)
                : const {},
          ),
        );
        if (_cancelled) return;
      }
      // Move the pack's readiness marker last, after all files are verified.
      _committing = true;
      if (iosArchives != null) {
        _installInProgress = true;
        await _saveJob(zips, active: true);
      }
      await writeReaderReplayReceipt(Directory(root), pack.engine.modelId);
      for (final path in [
        ...portraits,
        ...pack.assets.map((asset) => asset.path),
      ]) {
        final target = File('$root/$path');
        await target.parent.create(recursive: true);
        await File('${stage.path}/$path').rename(target.path);
      }
      await writeReaderReplayReceipt(
        Directory(root),
        pack.engine.modelId,
        verifiedDigests: [for (final zip in zips) zip.digest],
      );
      for (final draft in drafts) {
        await draft.delete();
      }
    } finally {
      _committing = false;
      await stage.delete(recursive: true);
    }
  }

  Future<void> _fetch(HttpClient http, EngineAsset asset, File target) async {
    final draft = File('${_cache.path}/files/${asset.path}.part');
    await draft.parent.create(recursive: true);
    final completed = _doneBytes;
    var initialProgress = true;
    _phase = 'model';
    await transferEngineFile(
      Uri.parse(asset.url),
      asset.bytes,
      http,
      draft,
      () => _cancelled,
      (bytes) {
        if (initialProgress && bytes > 0) _phase = 'resuming';
        if (bytes == 0) _phase = 'model';
        initialProgress = false;
        _doneBytes = completed + bytes;
        _status = _snapshot('downloading');
      },
    );
    if (!_cancelled) {
      await target.parent.create(recursive: true);
      await draft.rename(target.path);
    }
  }
}
