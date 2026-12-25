import 'dart:io';

import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:flutter/foundation.dart';
import 'package:vie_app/services/cit_playback.dart';
import 'package:vie_app/services/voice_clone.dart';
import 'package:vie_app/services/library_store.dart';
import 'package:vie_app/services/playback.dart';

Future<List<VoiceOption>> fakeVoiceCatalog() async => const [
      VoiceOption(id: 'F1', name: 'Ngọc Huyền', description: 'Nữ'),
      VoiceOption(id: 'M1', name: 'Mạnh Dũng', description: 'Nam'),
    ];

class FakeSynthesisClient implements SynthesisClient {
  FakeSynthesisClient({this.fail = false});

  final bool fail;
  final List<String> calls = <String>[];
  final List<String> fetched = <String>[];

  @override
  Future<AudioAsset> generate(
    String text, {
    double speed = 1.0,
    String? voiceId,
    String? voiceName,
    String? language,
  }) async {
    calls.add(text);
    if (fail) throw StateError('server boom');
    return AudioAsset(
      id: 'a${calls.length}',
      audioUrl: '/audio/a${calls.length}',
      localPath: '/tmp/a${calls.length}.wav',
      duration: 12,
    );
  }

  @override
  Future<String> fetchAudio(String audioUrl) async {
    fetched.add(audioUrl);
    if (audioUrl.contains('missing')) throw StateError('404 $audioUrl');
    return '/tmp/history.wav';
  }
}

class FakeAudioSink implements AudioSink {
  final List<String> played = <String>[];
  final playlists = <List<String>>[];
  final playlistSections = <List<PlaylistSection>>[];
  final playlistSeeks = <(int, Duration)>[];
  final _indices = StreamController<int>.broadcast();
  final _completions = StreamController<void>.broadcast();
  int pauseCalls = 0;
  int resumeCalls = 0;
  int stopCalls = 0;
  final List<Duration> seeks = <Duration>[];
  final StreamController<Duration> _controller =
      StreamController<Duration>.broadcast();

  @override
  Stream<Duration> get position => _controller.stream;

  @override
  Future<void> play(String path) async => played.add(path);

  @override
  Future<void> playPlaylist(
    List<PlaylistSection> sections, {
    required int startIndex,
    bool startPlaying = true,
  }) async {
    playlistSections.add(List.of(sections));
    playlists.add(sections.map((section) => section.path).toList());
    if (startPlaying) played.add(sections[startIndex].path);
  }

  @override
  Future<void> appendToPlaylist(PlaylistSection section) async {
    playlistSections.last.add(section);
    playlists.last.add(section.path);
  }

  int _clips = 0;

  @override
  Future<String> saveClip(Uint8List pcm) async => 'clip-${_clips++}';

  @override
  Stream<int> get playlistIndex => _indices.stream;

  @override
  Stream<void> get completed => _completions.stream;

  @override
  Future<void> seekInPlaylist(int index, Duration to) async {
    playlistSeeks.add((index, to));
  }

  void emitIndex(int index) => _indices.add(index);
  void emitCompleted() => _completions.add(null);

  @override
  Future<void> pause() async => pauseCalls++;

  @override
  Future<void> resume() async => resumeCalls++;

  @override
  Future<void> stop() async => stopCalls++;

  @override
  Future<void> seek(Duration to) async => seeks.add(to);

  @override
  Future<Duration> duration() async => const Duration(seconds: 12);

  void emit(Duration at) => _controller.add(at);
}

class FakeHistoryStore implements HistoryStore {
  FakeHistoryStore([List<HistoryItem>? items]) : _items = [...?items];

  final List<HistoryItem> _items;
  int clearCalls = 0;

  @override
  Future<List<HistoryItem>> list() async => List.unmodifiable(_items);

  @override
  Future<void> saveDocument({
    required String title,
    required String text,
    ({String title, String text})? previous,
  }) async {
    _items.removeWhere((item) {
      final content = (title: item.title, text: item.text);
      return content == (title: title, text: text) || content == previous;
    });
    _items.insert(0, HistoryItem(
      id: 'document',
      title: title,
      text: text,
      timestamp: DateTime.now().millisecondsSinceEpoch,
      audioUrl: '',
      duration: 0,
    ));
  }

  @override
  Future<void> clear() async {
    clearCalls++;
    _items.clear();
  }
}

class FakeAudioActions implements AudioActions {
  final List<String> shared = <String>[];
  final List<String> saved = <String>[];
  final List<AudioExportRequest> exports = [];

  @override
  Future<bool> export(AudioExportRequest request) async {
    exports.add(request);
    return true;
  }

  @override
  Future<void> share(String path) async => shared.add(path);

  @override
  Future<void> save(String path) async => saved.add(path);
}

HistoryItem historyItem(String id, String url) => HistoryItem(
      id: id,
      text: 'Bài đọc $id',
      timestamp: 1700000000000,
      audioUrl: url,
      duration: 8,
    );

class FakeLibraryStorage implements LibraryStorage {
  String? value;
  String? progress;
  int writes = 0;

  @override
  Future<String?> read() async => value;

  @override
  Future<void> write(String data) async {
    value = data;
    writes++;
  }

  @override
  Future<String?> readProgress() async => progress;

  @override
  Future<void> writeProgress(String data) async => progress = data;
}


/// just_audio's play() completes only when playback stops; this sink mimics
/// that so tests can prove the UI does not wait for the whole section.
class BlockingAudioSink extends FakeAudioSink {
  final Completer<void> _never = Completer<void>();

  @override
  Future<void> playPlaylist(
    List<PlaylistSection> sections, {
    required int startIndex,
    bool startPlaying = true,
  }) => _never.future;
}

class FakeVoiceClones extends VoiceCloneClient {
  FakeVoiceClones() : super(modelsRoot: Directory.systemTemp);

  final saved = <SavedVoice>[];
  String? model = VoiceCloneClient.turbo;

  @override
  Future<String?> activeModel() async => model;

  @override
  Future<List<SavedVoice>> list() async => saved.toList();

  @override
  Future<void> enroll({
    required String id,
    required String name,
    required String model,
    required File wav,
  }) async {
    saved.add(SavedVoice(id, name, model));
  }
}

/// Remembers what it generated, like the on-disk audio cache.
class FakeCachedSynthesisClient extends FakeSynthesisClient
    implements CachedSynthesisClient {
  final _cache = <String, AudioAsset>{};

  @override
  Future<AudioAsset> generate(
    String text, {
    double speed = 1,
    String? voiceId,
    String? voiceName,
    String? language,
  }) async => _cache[text] = await super.generate(text);

  @override
  Future<AudioAsset?> lookupCached(
    String text, {
    required double speed,
    String? voiceId,
    String? voiceName,
    String? language,
  }) async => _cache[text];
}

/// Opens the player's menu and taps the item called `player-[item]`.
Future<void> tapPlayerMenu(WidgetTester tester, String item) async {
  await tester.tap(find.byKey(const Key('player-more')));
  await tester.pumpAndSettle();
  await tester.tap(find.byKey(Key('player-$item')));
}
