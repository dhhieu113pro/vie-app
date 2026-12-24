import 'dart:async';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:just_audio/just_audio.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

import 'playback.dart';
import 'wave_header.dart';

typedef _SectionPosition = ({int index, Duration offset});

/// Real audible playback, backed by just_audio's registered native plugin.
class JustAudioSink implements AudioSink {
  JustAudioSink({AudioPlayer? player}) : _injected = player;

  final AudioPlayer? _injected;
  AudioPlayer? _player;
  int _transportRevision = 0;
  Directory? _clips;
  int _clipCount = 0;
  AudioPlayer get player => _player ??= _injected ?? AudioPlayer();

  @override
  Stream<Duration> get position => player.positionStream.map((position) {
    final tag = player.sequenceState.currentSource?.tag;
    return tag is _SectionPosition ? tag.offset + position : position;
  });

  @override
  Future<void> play(String path) async {
    final revision = ++_transportRevision;
    await player.setFilePath(path);
    if (revision != _transportRevision) return;
    // just_audio's play() future completes when playback stops, not when it
    // starts; awaiting it would block every caller for the whole section.
    unawaited(player.play());
  }

  Future<List<IndexedAudioSource>> _tracks(
    PlaylistSection section,
    int index,
  ) async => [
    if (section.offset == Duration.zero ||
        section.speechDuration > Duration.zero)
      AudioSource.uri(
        Uri.file(section.path),
        tag: (index: index, offset: section.offset),
      ),
    if (section.pauseAfter > Duration.zero)
      await _pauseTrack(section.pauseAfter, (
        index: index,
        offset: section.offset + section.speechDuration,
      )),
  ];

  Future<IndexedAudioSource> _pauseTrack(
    Duration duration,
    _SectionPosition tag,
  ) async {
    if (Platform.isAndroid)
      return SilenceAudioSource(duration: duration, tag: tag);
    // just_audio's silence source is Android-only. Other platforms play a silent WAV.
    const sampleRate = 24000;
    final bytes =
        duration.inMicroseconds *
        sampleRate ~/
        Duration.microsecondsPerSecond *
        2;
    final directory = await getTemporaryDirectory();
    final file = File('${directory.path}/vie-silence-$bytes.wav');
    if (!await file.exists()) {
      final draft = await directory.createTemp('vie-silence-');
      try {
        final wave = Uint8List(44 + bytes)
          ..setAll(0, pcm16MonoWaveHeader(bytes, sampleRate));
        final output = await File('${draft.path}/audio.wav').writeAsBytes(wave);
        await output.rename(file.path);
      } finally {
        await draft.delete(recursive: true);
      }
    }
    return AudioSource.uri(file.uri, tag: tag);
  }

  @override
  Future<void> playPlaylist(
    List<PlaylistSection> sections, {
    required int startIndex,
    bool startPlaying = true,
  }) async {
    final revision = ++_transportRevision;
    final tracks = <IndexedAudioSource>[];
    var index = -1;
    for (final section in sections) {
      if (section.offset == Duration.zero) index++;
      tracks.addAll(await _tracks(section, index));
    }
    if (revision != _transportRevision) return;
    await player.setAudioSources(
      tracks,
      initialIndex: tracks.indexWhere(
        (source) => (source.tag as _SectionPosition).index == startIndex,
      ),
      initialPosition: Duration.zero,
    );
    if (startPlaying && revision == _transportRevision)
      unawaited(player.play());
  }

  @override
  Future<void> appendToPlaylist(PlaylistSection section) async {
    final revision = _transportRevision;
    final last = player.sequence.last.tag as _SectionPosition;
    final tracks = await _tracks(
      section,
      section.offset == Duration.zero ? last.index + 1 : last.index,
    );
    if (revision == _transportRevision) await player.addAudioSources(tracks);
  }

  @override
  Future<String> saveClip(Uint8List pcm) async {
    final directory = _clips ??= await _createClips();
    final wave = Uint8List(44 + pcm.length)
      ..setAll(0, pcm16MonoWaveHeader(pcm.length, 48000))
      ..setAll(44, pcm);
    final file = File('${directory.path}/${_clipCount++}.wav');
    return (await file.writeAsBytes(wave)).path;
  }

  Future<Directory> _createClips() async {
    final temporary = await getTemporaryDirectory();
    if (_clipCount == 0) {
      // Clips left behind when the app was closed while reading.
      await for (final entry in temporary.list()) {
        if (entry is Directory && entry.path.contains('/vie-live-')) {
          await _deleteClips(entry);
        }
      }
    }
    return temporary.createTemp('vie-live-');
  }

  Future<void> _deleteClips(Directory directory) async {
    try {
      await directory.delete(recursive: true);
    } on FileSystemException {
      // The system can reclaim temporary clips first.
    }
  }

  @override
  Stream<int> get playlistIndex => player.sequenceStateStream
      .map((state) => state.currentSource?.tag)
      .where((tag) => tag is _SectionPosition)
      .map((tag) => (tag as _SectionPosition).index)
      .distinct();

  @override
  Stream<void> get completed => player.processingStateStream
      .where((state) => state == ProcessingState.completed)
      .map<void>((_) {});

  @override
  Future<void> seekInPlaylist(int index, Duration to) {
    final sequence = player.sequence;
    final track = sequence.lastIndexWhere((source) {
      final tag = source.tag as _SectionPosition;
      return tag.index == index && tag.offset <= to;
    });
    final tag = sequence[track].tag as _SectionPosition;
    return player.seek(to - tag.offset, index: track);
  }

  @override
  Future<void> pause() => player.pause();

  @override
  Future<void> resume() async => unawaited(player.play());

  @override
  Future<void> stop() async {
    _transportRevision++;
    final clips = _clips;
    _clips = null;
    await player.stop();
    if (clips != null) await _deleteClips(clips);
  }

  @override
  Future<void> seek(Duration to) => player.seek(to);

  @override
  Future<Duration> duration() async => player.duration ?? Duration.zero;
}

/// Share sheet and a real copy into the device Downloads folder.
class SharePlusActions implements AudioActions {
  SharePlusActions({Directory? downloads}) : _downloads = downloads;

  final Directory? _downloads;

  static const _exportChannel = MethodChannel('vieneu/audio-export');

  @override
  Future<bool> export(AudioExportRequest request) async {
    final paths = await _exportChannel.invokeListMethod<String>('prepare', {
      'title': request.title,
      'paragraphs': request.paragraphs,
      'recording': request.recording,
      'rate': request.rate,
      'pauseSeconds': request.pauseSeconds,
      'separate': request.separate,
    });
    if (paths == null || paths.isEmpty) return false;
    try {
      if (request.destination == AudioExportDestination.share) {
        final result = await SharePlus.instance.share(ShareParams(
          files: paths.map((path) => XFile(path)).toList(),
        ));
        return result.status != ShareResultStatus.dismissed;
      }
      return await _exportChannel.invokeMethod<bool>('save', {
        'paths': paths,
        'destination': request.destination.name,
      }) ?? false;
    } finally {
      await File(paths.first).parent.delete(recursive: true);
    }
  }

  @override
  Future<void> share(String path) =>
      SharePlus.instance.share(ShareParams(files: [XFile(path)]));

  @override
  Future<void> save(String path) async {
    final downloads =
        _downloads ?? Directory('/storage/emulated/0/Download');
    if (!downloads.existsSync()) await downloads.create(recursive: true);
    final name = path.split(Platform.pathSeparator).last;
    await File(path).copy('${downloads.path}/$name');
  }
}
