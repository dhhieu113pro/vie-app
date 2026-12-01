import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:just_audio/just_audio.dart';

import '../data/online.dart';

/// The audio engine used by [OnlineAudioPlayer], fakeable in tests.
abstract class OnlineAudioBackend {
  Future<void> playUrls(List<String> urls, {int startIndex = 0});
  Future<void> pause();
  Future<void> resume();
  Future<void> stop();
  Stream<int> get sectionIndex;
  void dispose();
}

/// just_audio implementation: remote URLs stream, local paths play offline.
class JustAudioOnlineBackend implements OnlineAudioBackend {
  JustAudioOnlineBackend({AudioPlayer? player}) : _player = player;

  AudioPlayer? _player;
  AudioPlayer get player => _player ??= AudioPlayer();

  Uri _uri(String url) =>
      url.startsWith('http://') || url.startsWith('https://')
          ? Uri.parse(url)
          : Uri.file(url);

  @override
  Future<void> playUrls(List<String> urls, {int startIndex = 0}) async {
    await player.setAudioSources(
      [for (final url in urls) AudioSource.uri(_uri(url))],
      initialIndex: startIndex,
    );
    unawaited(player.play());
  }

  @override
  Future<void> pause() => player.pause();

  @override
  Future<void> resume() async => unawaited(player.play());

  @override
  Future<void> stop() => player.stop();

  @override
  Stream<int> get sectionIndex => player.sequenceStateStream
      .map((state) => state.currentIndex ?? 0)
      .distinct();

  @override
  void dispose() => player.dispose();
}

/// Plays one online document's sentences without touching the TTS playback.
class OnlineAudioPlayer extends ChangeNotifier {
  OnlineAudioPlayer({OnlineAudioBackend? backend})
      : _backend = backend ?? JustAudioOnlineBackend() {
    _subscription = _backend.sectionIndex.listen((index) {
      _index = index;
      notifyListeners();
    });
  }

  final OnlineAudioBackend _backend;
  late final StreamSubscription<int> _subscription;
  List<String> _urls = const [];
  int _index = 0;
  bool _playing = false;

  int get index => _index;
  bool get playing => _playing;
  bool get hasAudio => _urls.isNotEmpty;

  Future<void> play(OnlineDocument document, {int startIndex = 0}) =>
      playUrls(document.audioUrls, startIndex: startIndex);

  /// Play explicit URLs — remote when streaming, local paths when offline.
  Future<void> playUrls(Iterable<String> urls, {int startIndex = 0}) async {
    final resolved = urls.where((url) => url.isNotEmpty).toList();
    if (resolved.isEmpty) return;
    _urls = List.unmodifiable(resolved);
    _index = startIndex.clamp(0, resolved.length - 1);
    await _backend.playUrls(_urls, startIndex: _index);
    _playing = true;
    notifyListeners();
  }

  Future<void> pause() async {
    if (!_playing) return;
    await _backend.pause();
    _playing = false;
    notifyListeners();
  }

  Future<void> resume() async {
    if (_playing || !hasAudio) return;
    await _backend.resume();
    _playing = true;
    notifyListeners();
  }

  Future<void> next() async {
    if (_index + 1 >= _urls.length) return;
    await playAt(_index + 1);
  }

  Future<void> playAt(int index) async {
    if (index < 0 || index >= _urls.length) return;
    _index = index;
    await _backend.playUrls(_urls, startIndex: index);
    _playing = true;
    notifyListeners();
  }

  Future<void> stop() async {
    await _backend.stop();
    _playing = false;
    notifyListeners();
  }

  @override
  void dispose() {
    _subscription.cancel();
    _backend.dispose();
    super.dispose();
  }
}
