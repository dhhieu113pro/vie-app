import 'dart:async';
import 'dart:io';

import 'package:audio_service/audio_service.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:vieneu_app/app_brand.dart';

import 'playback.dart';

/// Mirrors the reader's playback in the Android notification and lock screen.
class ReadingMediaHandler extends BaseAudioHandler with WidgetsBindingObserver {
  ReadingMediaHandler(
    this.controller, {
    ({Uri light, Uri dark})? artwork,
    this.artworkLoader,
  }) : _artwork = artwork {
    if (artwork != null || artworkLoader != null) {
      WidgetsBinding.instance.addObserver(this);
    }
    controller.addListener(_publish);
    _publish();
  }

  final PlaybackController controller;
  final Future<({Uri light, Uri dark})> Function()? artworkLoader;
  ({Uri light, Uri dark})? _artwork;
  bool _requestedArtwork = false;

  Future<void> _loadArtwork() async {
    try {
      _artwork = await artworkLoader?.call();
      _publish();
    } catch (error) {
      debugPrint('Loading media artwork failed: $error');
    }
  }

  static Future<({Uri light, Uri dark})> loadArtwork(
    Directory directory,
  ) async {
    Future<Uri> copy(String theme) async {
      final bytes = await rootBundle.load('assets/media/playback-$theme.png');
      final file = File('${directory.path}/huhi-playback-$theme.png');
      await file.writeAsBytes(
        bytes.buffer.asUint8List(bytes.offsetInBytes, bytes.lengthInBytes),
      );
      return file.uri;
    }

    final files = await Future.wait([copy('light'), copy('dark')]);
    return (light: files[0], dark: files[1]);
  }

  @override
  void didChangePlatformBrightness() => _publish();

  void _publish() {
    final title = controller.playbackTitle;
    final current = mediaItem.value;
    if (title == null) {
      if (current != null) {
        playbackState.add(PlaybackState());
        mediaItem.add(null);
      }
      return;
    }

    final duration = controller.duration;
    final canSeek = !controller.isPreparing && duration > Duration.zero;
    final mediaDuration = canSeek ? duration : null;
    if (_artwork == null && !_requestedArtwork && artworkLoader != null) {
      _requestedArtwork = true;
      unawaited(_loadArtwork());
    }
    final art = _artwork;
    final artUri = art == null
        ? null
        : WidgetsBinding.instance.platformDispatcher.platformBrightness ==
              Brightness.dark
        ? art.dark
        : art.light;
    if (current?.title != title ||
        current?.duration != mediaDuration ||
        current?.artUri != artUri) {
      mediaItem.add(
        MediaItem(
          id: title,
          title: title,
          artist: appName,
          artUri: artUri,
          duration: mediaDuration,
        ),
      );
    }
    final playing = controller.isPlaying;
    final buffering =
        controller.isBuffering ||
        controller.isPreparing && duration == Duration.zero;
    playbackState.add(
      PlaybackState(
        controls: [
          playing ? MediaControl.pause : MediaControl.play,
          MediaControl.stop,
        ],
        androidCompactActionIndices: const [0, 1],
        systemActions: {if (canSeek) MediaAction.seek},
        processingState: playing && buffering
            ? AudioProcessingState.buffering
            : AudioProcessingState.ready,
        playing: playing,
        updatePosition: controller.position,
        bufferedPosition: duration,
        speed: controller.playbackRate,
      ),
    );
  }

  @override
  Future<void> play() => controller.resume();

  @override
  Future<void> pause() => controller.pause();

  @override
  Future<void> stop() => controller.stop();

  @override
  Future<void> seek(Duration position) => controller.seek(position);
}
