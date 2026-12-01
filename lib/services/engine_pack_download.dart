import 'dart:async';
import 'dart:io';

import 'engine_pack_zip.dart';
import 'engine_packs.dart';
import 'model_download.dart';
import 'voice_profiles.dart';

/// Installs an engine ZIP, falling back to pinned files when the ZIP is unavailable.
class EnginePackDownloadClient implements ModelDownloadClient {
  EnginePackDownloadClient({
    required this.root,
    required this.pack,
    Uri? manifest,
    this.cachePath,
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
  Directory get _cache => Directory(
    '${cachePath ?? '$root/.engine-downloads'}/${pack.engine.modelId}',
  );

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
  Future<void> start() async {
    if (_worker != null) return;
    _cancelled = false;
    _doneBytes = 0;
    _totalBytes = manifest == null ? pack.totalBytes : pack.downloadBytes;
    _phase = 'model';
    _currentFile = '';
    _status = _snapshot('downloading');
    final http = HttpClient()..connectionTimeout = const Duration(seconds: 20);
    _http = http;
    _worker = _download(http);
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

  Future<void> _download(HttpClient http) async {
    try {
      final missing = <EngineAsset>[];
      for (final asset in pack.assets) {
        final file = File('$root/${asset.path}');
        if (!await file.exists() || await file.length() != asset.bytes) {
          missing.add(asset);
        }
      }
      if (missing.isEmpty) {
        _doneBytes = _totalBytes;
      } else {
        List<EnginePackZip>? zips;
        for (final uri in [_artworkManifest, manifest].whereType<Uri>()) {
          if (_cancelled) break;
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
            await _installZips(http, zips);
          } else {
            await _downloadFiles(http);
          }
        }
      }
      _status = _snapshot(_cancelled ? 'cancelled' : 'ready');
    } catch (error) {
      _status = _cancelled
          ? _snapshot('cancelled')
          : _snapshot('error', message: '$error');
    } finally {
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

  Future<void> _installZips(HttpClient http, List<EnginePackZip> zips) async {
    final cache = _cache;
    await cache.create(recursive: true);
    _totalBytes = zips.fold(0, (total, zip) => total + zip.bytes);
    final drafts = <File>[];
    var completed = 0;
    for (final (index, zip) in zips.indexed) {
      if (_cancelled) return;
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
    if (_cancelled) return;
    _phase = 'verifying';
    _status = _snapshot('applying');
    for (final (index, zip) in zips.indexed) {
      if (_cancelled) return;
      final draft = drafts[index];
      if (!await zip.verify(draft)) {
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
      for (final path in [
        ...portraits,
        ...pack.assets.map((asset) => asset.path),
      ]) {
        final target = File('$root/$path');
        await target.parent.create(recursive: true);
        await File('${stage.path}/$path').rename(target.path);
      }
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
