import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';

import 'native_reader.dart';
import 'playback.dart';
import 'reader_replay.dart';
import 'voice_profiles.dart';
import 'wave_header.dart';

class PlaybackException implements Exception {
  const PlaybackException(this.message, {this.statusCode});

  final String message;
  final int? statusCode;

  @override
  String toString() => 'PlaybackException: $message';
}

class VoiceOption {
  const VoiceOption({
    required this.id,
    required this.name,
    this.description = '',
    this.gender,
    this.avatarAsset,
    this.avatarFile,
  });

  final String id;
  final String name;
  final String description;
  final VoiceGender? gender;
  final String? avatarAsset;
  final File? avatarFile;
}

typedef VoiceLoader = Future<List<VoiceOption>> Function();

class EngineOption {
  const EngineOption(this.engine, {required this.installed});

  final ReaderEngine engine;
  final bool installed;
}

class EngineCatalog {
  const EngineCatalog(this.activeModelId, this.options);

  final String? activeModelId;
  final List<EngineOption> options;
}

/// Produces and caches reader audio directly from the native engine.
class LocalSynthesisClient
    implements CachedSynthesisClient, TurboStreamingSynthesisClient {
  LocalSynthesisClient({
    required this.native,
    required this.support,
    required ReaderEngine? initialEngine,
    required this.audioDir,
    required this.cacheDir,
  }) : _engine = initialEngine;

  final NativeReader native;
  final Directory support;
  final Directory audioDir;
  final Directory? cacheDir;
  ReaderEngine? _engine;
  bool _switchingModel = false;
  final _audioWrites = <Future<Object>>{};
  final _inFlight = <String, Future<AudioAsset>>{};

  // Existing section cache keys include the former transport address.
  static const _legacyCacheOrigin = 'http://127.0.0.1:63275';

  String? get activeModel => _engine?.modelId;
  Directory get _root => native.modelsRoot;

  static const _markers = {
    ReaderEngine.kokoro: 'kokoro/onnx/model.onnx',
    ReaderEngine.vieneu: 'vieneu_turbo/config.json',
    ReaderEngine.nano: 'vieneu_nano/config.json',
    ReaderEngine.supertonic: 'supertonic/onnx/tts.json',
  };

  static bool modelInstalled(Directory root, ReaderEngine engine) =>
      File('${root.path}/${_markers[engine]}').existsSync();

  Future<EngineCatalog> listEngines() async => EngineCatalog(activeModel, [
    for (final engine in ReaderEngine.values)
      EngineOption(engine, installed: modelInstalled(_root, engine)),
  ]);

  Future<void> switchReaderEngine(ReaderEngine engine) async {
    _switchingModel = true;
    try {
      await waitForAudioWrites();
      if (!modelInstalled(_root, engine)) {
        throw PlaybackException(
          '${engine.label} is not installed',
          statusCode: 400,
        );
      }
      final marker = File('${support.path}/engine.json');
      final draft = File('${marker.path}.part');
      await draft.writeAsString(
        jsonEncode({'model_id': engine.modelId}),
        flush: true,
      );
      await draft.rename(marker.path);
      _engine = engine;
    } finally {
      _switchingModel = false;
    }
  }

  Future<void> clearReaderEngine() async {
    _switchingModel = true;
    try {
      await waitForAudioWrites();
      final marker = File('${support.path}/engine.json');
      if (await marker.exists()) await marker.delete();
      _engine = null;
    } finally {
      _switchingModel = false;
    }
  }

  Future<List<VoiceOption>> listVoices({ReaderEngine? engine}) async {
    final selected = engine ?? _engine;
    if (selected == null) return [];
    final rows = await native.voices(selected.modelId);
    return _voiceOptions(rows, selected);
  }

  Future<AudioAsset> _generate(
    Map<String, dynamic> body, {
    String? cacheKey,
  }) async {
    final model = activeModel;
    if (model == null) throw const PlaybackException('Choose a reading engine');
    final directory = cacheDir ?? audioDir;
    await directory.create(recursive: true);
    final draft = await directory.createTemp('.reader-');
    try {
      final output = File('${draft.path}/audio.wav');
      final duration = await native.synthesize(
        model: model,
        text: body['text'] as String,
        output: output.path,
        speed: (body['speed'] as num).toDouble(),
        voice: body['voice_id'] as String?,
        language: body['language'] as String?,
      );
      final cachePath = cacheKey != null && await _cacheKey(body) == cacheKey
          ? '${directory.path}/$cacheKey'
          : null;
      final path =
          cachePath ??
          '${audioDir.path}/${DateTime.now().microsecondsSinceEpoch}';
      await File('$path.wav').parent.create(recursive: true);
      final audio = await output.rename('$path.wav');
      final asset = AudioAsset(
        id: '',
        audioUrl: audio.uri.toString(),
        localPath: audio.path,
        duration: duration,
      );
      if (cachePath != null) await _writeCacheMetadata(cachePath, asset);
      return asset;
    } finally {
      await _deleteTurboDraft(draft);
    }
  }

  @override
  TurboAudioStream streamTurboSection(
    String text, {
    String? voiceId,
    String? voiceName,
  }) {
    final body = _request(
      text,
      speed: 1,
      voiceId: voiceId,
      voiceName: voiceName,
      language: 'vi',
    );
    NativeTurboStream? stream;
    var cancelled = false;
    // Broadcast, so audio nobody plays live is dropped instead of queued.
    final live = StreamController<Uint8List>.broadcast();
    return (
      live: live.stream,
      audio: _trackAudioWrite(
        _writeNativeStream(body, () {
          if (cancelled)
            throw const PlaybackException('Turbo stream cancelled');
          return stream = native.streamTurbo(text, voiceId);
        }, live.add).whenComplete(() => unawaited(live.close())),
      ),
      cancel: () {
        cancelled = true;
        stream?.cancel();
      },
    );
  }

  Future<AudioAsset> _writeNativeStream(
    Map<String, dynamic> body,
    NativeTurboStream Function() start,
    void Function(Uint8List pcm) onPcm,
  ) async {
    NativeTurboStream? stream;
    final directory = cacheDir ?? audioDir;
    final key = await _cacheKey(body);
    final path = key == null ? null : '${directory.path}/$key';
    try {
      final existing = path == null ? null : await _readCached(path);
      if (existing != null) return existing;
      if (!await File(
        '${_root.path}/moss_onnx/moss_audio_tokenizer_decode_step.onnx',
      ).exists()) {
        return await _generateCached(body);
      }

      await directory.create(recursive: true);
      final draft = await directory.createTemp('.turbo-');
      final output = File('${draft.path}/audio.wav');
      RandomAccessFile? writer;
      try {
        writer = await output.open(mode: FileMode.write);
        await writer.writeFrom(Uint8List(44));
        var bytes = 0;
        stream = start();
        await for (final pcm in stream.pcm) {
          bytes += pcm.length;
          if (bytes > 0xffffffff - 36) {
            throw const PlaybackException('Turbo audio exceeds the WAV limit');
          }
          onPcm(pcm);
          await writer.writeFrom(pcm);
        }
        if (bytes == 0)
          throw const PlaybackException('Turbo returned no audio');
        await writer.setPosition(0);
        await writer.writeFrom(pcm16MonoWaveHeader(bytes, 48000));
        await writer.close();
        writer = null;
        final currentPath = path != null && await _cacheKey(body) == key
            ? path
            : null;
        final saved = await output.rename(
          currentPath == null ? '${draft.path}.wav' : '$currentPath.wav',
        );
        final asset = _turboAsset(saved, bytes);
        if (currentPath != null) await _writeCacheMetadata(currentPath, asset);
        return asset;
      } finally {
        await writer?.close();
        await _deleteTurboDraft(draft);
      }
    } finally {
      stream?.cancel();
    }
  }

  @override
  Future<String> fetchAudio(String audioUrl) async {
    final uri = Uri.tryParse(audioUrl);
    if (uri?.scheme == 'file') return uri!.toFilePath();
    final id = RegExp(r'^/api/history/([\w-]+)/audio$')
        .firstMatch(audioUrl)
        ?.group(1);
    if (id != null) {
      for (final extension in ['wav', 'mp3']) {
        final file = File('${support.path}/history/$id.$extension');
        if (await file.exists()) return file.path;
      }
    }
    throw const PlaybackException('The saved audio file is missing');
  }

  static String readerModelRevision(String modelId) =>
      modelId == 'vieneu-turbo' ? 'vieneu-turbo-fp32-v1' : modelId;

  List<VoiceOption> _voiceOptions(List<dynamic> data, ReaderEngine? engine) {
    final voices = <VoiceOption>[];
    final ids = <String>{};
    final englishVoice = engine == ReaderEngine.kokoro
        ? RegExp(r'^[ab][fm]_')
        : null;
    for (final row in data.whereType<Map>()) {
      final id = row['id'];
      if (id is! String || id.isEmpty || !ids.add(id)) continue;
      if (englishVoice != null && !englishVoice.hasMatch(id)) continue;
      final name = row['name'];
      final description = row['description'];
      final portrait = voicePortrait(engine?.modelId, id);
      final artworkRoot = _root;
      final avatar = portrait != null
          ? File('${artworkRoot.path}/${portrait.file}')
          : null;
      final displayName = switch (engine) {
        ReaderEngine.kokoro => kokoroVoiceNames[id],
        ReaderEngine.supertonic => supertonicVoiceNames[id],
        _ => null,
      };
      voices.add(
        VoiceOption(
          id: id,
          name: displayName ?? (name is String && name.isNotEmpty ? name : id),
          description: displayName == null && description is String
              ? description
              : '',
          gender: engine == ReaderEngine.kokoro
              ? kokoroVoiceGenders[id]
              : engine?.isVieNeu == true
              ? vieneuVoiceGenders[id]
              : VoiceGender.fromApi(row['gender']),
          avatarAsset: portrait?.asset,
          avatarFile: avatar?.existsSync() == true ? avatar : null,
        ),
      );
    }
    return voices;
  }

  Map<String, dynamic> _request(
    String text, {
    required double speed,
    String? voiceId,
    String? voiceName,
    String? language,
  }) => {
    'text': text,
    'speed': speed,
    if (voiceId != null && voiceId.isNotEmpty) 'voice_id': voiceId,
    if (voiceName != null && voiceName.isNotEmpty) 'voice_name': voiceName,
    if (language != null && language.isNotEmpty) 'language': language,
  };

  String _legacyCacheKey(
    Map<String, dynamic> body,
    String model, {
    String? epoch,
  }) => sha256
      .convert(
        utf8.encode(
          jsonEncode([
            'section-wav-v1',
            _legacyCacheOrigin,
            readerModelRevision(model),
            if (epoch != null) epoch,
            body,
          ]),
        ),
      )
      .toString();

  static final _replayRecipe = sha256
      .convert(utf8.encode('vie-mobile-reader-pcm-v1'))
      .toString();

  Future<String?> _cacheKey(Map<String, dynamic> body) async {
    final engine = _engine;
    if (engine == null) return null;
    final model = engine.modelId;
    final receipt = await readReaderReplayReceipt(_root, model);
    if (receipt == null) return _legacyCacheKey(body, model);
    if (receipt.epoch case final epoch?) {
      return _legacyCacheKey(body, model, epoch: epoch);
    }
    final modelRevision = receipt.model;
    if (modelRevision == null || !modelInstalled(_root, engine)) return null;
    final voiceId = body['voice_id'] as String?;
    final isTurbo = model == 'vieneu-turbo';
    final voiceRevision = voiceId != null && (isTurbo || model == 'vieneu-nano')
        ? await readerVoiceRevision(_root, voiceId, turbo: isTurbo)
        : receipt.voices;
    if (voiceRevision == null) return null;
    return native.replayKey({
      'text': body['text'],
      'engine': model,
      'voice': voiceId ?? '@engine-default',
      'model_revision': modelRevision,
      'voice_revision': voiceRevision,
      'recipe_revision': _replayRecipe,
      'language': body['language'],
      'speed': body['speed'],
    });
  }

  @override
  Future<AudioAsset?> lookupCached(
    String text, {
    required double speed,
    String? voiceId,
    String? voiceName,
    String? language,
  }) async {
    if (cacheDir == null) return null;
    final request = _request(
      text,
      speed: speed,
      voiceId: voiceId,
      voiceName: voiceName,
      language: language,
    );
    final key = await _cacheKey(request);
    return key == null ? null : _readCached('${cacheDir!.path}/$key');
  }

  Future<AudioAsset?> _readCached(String path) async {
    try {
      final metadata = jsonDecode(await File('$path.json').readAsString());
      if (metadata is! Map) return null;
      final bytes = metadata['bytes'];
      final duration = metadata['duration'];
      final audio = File('$path.wav');
      if (bytes is! int ||
          bytes <= 0 ||
          duration is! num ||
          !duration.isFinite ||
          duration <= 0 ||
          await audio.length() != bytes ||
          !await _hasWaveHeader(audio)) {
        return null;
      }
      return AudioAsset(
        id: metadata['id'] is String ? metadata['id'] as String : '',
        audioUrl: metadata['url'] is String ? metadata['url'] as String : '',
        localPath: audio.path,
        duration: duration.toDouble(),
      );
    } on FormatException {
      return null;
    } on FileSystemException {
      return null;
    }
  }

  Future<bool> _hasWaveHeader(File audio) async {
    final reader = await audio.open();
    try {
      final header = await reader.read(12);
      return header.length == 12 &&
          ascii.decode(header.sublist(0, 4), allowInvalid: true) == 'RIFF' &&
          ascii.decode(header.sublist(8, 12), allowInvalid: true) == 'WAVE';
    } finally {
      await reader.close();
    }
  }

  @override
  Future<AudioAsset> generate(
    String text, {
    double speed = 1.0,
    String? voiceId,
    String? voiceName,
    String? language,
  }) async {
    if (_switchingModel) {
      throw const PlaybackException('The reading engine is switching');
    }
    final body = _request(
      text,
      speed: speed,
      voiceId: voiceId,
      voiceName: voiceName,
      language: language,
    );
    return _trackAudioWrite(_generateCached(body));
  }

  Future<T> _trackAudioWrite<T extends Object>(Future<T> request) async {
    _audioWrites.add(request);
    try {
      return await request;
    } finally {
      _audioWrites.remove(request);
    }
  }

  Future<void> waitForAudioWrites() => Future.wait(
    _audioWrites.map(
      (request) => request.then<void>((_) {}, onError: (Object _) {}),
    ),
  );

  Future<AudioAsset> _generateCached(Map<String, dynamic> body) async {
    final directory = cacheDir;
    if (directory == null) return _generate(body);
    final key = await _cacheKey(body);
    if (key == null) return _generate(body);
    final path = '${directory.path}/$key';
    return _inFlight.putIfAbsent(key, () async {
      try {
        return await _readCached(path) ?? await _generate(body, cacheKey: key);
      } finally {
        _inFlight.remove(key);
      }
    });
  }

  Future<void> _writeCacheMetadata(String path, AudioAsset asset) async {
    try {
      final metadata = File('$path.json');
      final draft = File('${metadata.path}.part');
      await draft.writeAsString(
        jsonEncode({
          'id': asset.id,
          'url': asset.audioUrl,
          'duration': asset.duration,
          'bytes': await File(asset.localPath).length(),
        }),
        flush: true,
      );
      await draft.rename(metadata.path);
    } on FileSystemException {
      // The audio can still play for the current session.
    }
  }

  AudioAsset _turboAsset(File file, int pcmBytes) => AudioAsset(
    id: '',
    audioUrl: '',
    localPath: file.path,
    duration: pcmBytes / 96000,
  );

  Future<void> _deleteTurboDraft(Directory directory) async {
    try {
      await directory.delete(recursive: true);
    } on FileSystemException {
      // Android can reclaim temporary clips through its app cache.
    }
  }
}

/// Keeps legacy history and its audio paths readable after the mobile cutover.
class LocalHistoryStore implements HistoryStore {
  LocalHistoryStore(Directory support)
    : _archive = Directory('${support.path}/history'),
      documentFile = File('${support.path}/reading_history.json');

  static const sectionMode = 'reader-section';

  final File documentFile;
  final Directory _archive;
  Future<void> _pendingWrite = Future<void>.value();
  Future<T> _serialize<T>(Future<T> Function() run) {
    final result = _pendingWrite.then((_) => run());
    _pendingWrite = result.then<void>((_) {}, onError: (Object _) {});
    return result;
  }

  Future<List<HistoryItem>> localDocuments() async {
    final file = documentFile;
    if (!await file.exists()) return [];
    final rows = jsonDecode(await file.readAsString()) as List;
    return rows.whereType<Map>().map(_item).toList();
  }

  static HistoryItem _item(Map row) {
    final timestamp = (row['timestamp'] as num?)?.toInt() ?? 0;
    return HistoryItem(
      id: row['id'] as String? ?? '',
      title: row['title'] as String? ?? '',
      text: row['text'] as String? ?? '',
      timestamp: timestamp > 0 && timestamp < 100000000000
          ? timestamp * 1000
          : timestamp,
      audioUrl: row['audio_url'] as String? ?? '',
      duration: (row['duration_seconds'] as num?)?.toDouble() ?? 0,
    );
  }

  @override
  Future<void> saveDocument({
    required String title,
    required String text,
    ({String title, String text})? previous,
  }) => _serialize(() async {
    final file = documentFile;
    if (text.trim().isEmpty) return;
    final entries = await localDocuments();
    final now = DateTime.now();
    bool matches(HistoryItem entry) {
      final content = (title: entry.title, text: entry.text);
      return content == (title: title, text: text) || content == previous;
    }

    final rows = [
      {
        'id':
            entries.where(matches).firstOrNull?.id ??
            'document-${now.microsecondsSinceEpoch}',
        'title': title,
        'text': text,
        'timestamp': now.millisecondsSinceEpoch,
      },
      for (final entry in entries)
        if (!matches(entry))
          {
            'id': entry.id,
            'title': entry.title,
            'text': entry.text,
            'timestamp': entry.timestamp,
          },
    ];
    await file.parent.create(recursive: true);
    final temporary = File('${file.path}.tmp');
    await temporary.writeAsString(jsonEncode(rows), flush: true);
    await temporary.rename(file.path);
  });

  File get _index => File('${_archive.path}/entries.json');

  Future<List<dynamic>> _entries() async {
    if (!await _index.exists()) return [];
    return jsonDecode(await _index.readAsString()) as List<dynamic>;
  }

  @override
  Future<List<HistoryItem>> list() async {
    await _pendingWrite;
    return [
      ...await localDocuments(),
      for (final row in (await _entries()).whereType<Map>())
        if (row['mode'] != sectionMode) _item(row),
    ];
  }

  Future<void> deleteReaderAudio(Iterable<String> ids) => _serialize(() async {
    final remove = ids.where(_validId.hasMatch).toSet();
    final entries = await _entries();
    await _removeAudioFiles(remove);
    if (await _index.exists()) {
      await _writeIndex([
        for (final row in entries)
          if (row is! Map || !remove.contains(row['id'])) row,
      ]);
    }
  });

  static final _validId = RegExp(r'^[\w-]+$');

  Future<void> _removeAudioFiles(Iterable<String> ids) async {
    for (final id in ids) {
      for (final extension in ['wav', 'mp3', 'srt']) {
        final file = File('${_archive.path}/$id.$extension');
        if (await file.exists()) await file.delete();
      }
    }
  }

  Future<void> _writeIndex(List<dynamic> entries) async {
    final draft = File('${_index.path}.part');
    await draft.writeAsString(jsonEncode(entries), flush: true);
    await draft.rename(_index.path);
  }

  @override
  Future<void> clear() => _serialize(() async {
    if (await _index.exists()) {
      final entries = await _entries();
      await _removeAudioFiles(
        entries
            .whereType<Map>()
            .map((row) => row['id'])
            .whereType<String>()
            .where(_validId.hasMatch),
      );
      await _writeIndex([]);
    }
    final file = documentFile;
    if (await file.exists()) await file.delete();
  });
}
