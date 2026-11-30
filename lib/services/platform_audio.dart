import 'dart:async';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:just_audio/just_audio.dart';
import 'package:share_plus/share_plus.dart';

import 'playback.dart';

typedef _SectionPosition = ({int index, Duration offset});

/// Real audible playback, backed by just_audio's registered native plugin.
class JustAudioSink implements AudioSink {
  JustAudioSink({AudioPlayer? player}) : _injected = player;

  final AudioPlayer? _injected;
  AudioPlayer? _player;
  AudioPlayer get player => _player ??= _injected ?? AudioPlayer();

  @override
  Stream<Duration> get position => player.positionStream.map((position) {
    final tag = player.sequenceState.currentSource?.tag;
    return tag is _SectionPosition ? tag.offset + position : position;
  });

  @override
  Future<void> play(String path) async {
    await player.setFilePath(path);
    // just_audio's play() future completes when playback stops, not when it
    // starts; awaiting it would block every caller for the whole section.
    unawaited(player.play());
  }

  List<IndexedAudioSource> _tracks(PlaylistSection section, int index) => [
    AudioSource.uri(
      Uri.file(section.path),
      tag: (index: index, offset: Duration.zero),
    ),
    if (section.pauseAfter > Duration.zero)
      SilenceAudioSource(
        duration: section.pauseAfter,
        tag: (index: index, offset: section.speechDuration),
      ),
  ];

  @override
  Future<void> playPlaylist(
    List<PlaylistSection> sections, {
    required int startIndex,
    bool startPlaying = true,
  }) async {
    final tracks = [
      for (final (index, section) in sections.indexed) ..._tracks(section, index),
    ];
    await player.setAudioSources(
      tracks,
      initialIndex: tracks.indexWhere(
        (source) => (source.tag as _SectionPosition).index == startIndex,
      ),
      initialPosition: Duration.zero,
    );
    if (startPlaying) unawaited(player.play());
  }

  @override
  Future<void> appendToPlaylist(PlaylistSection section) {
    final last = player.sequence.last.tag as _SectionPosition;
    return player.addAudioSources(_tracks(section, last.index + 1));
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
  Future<void> stop() => player.stop();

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
