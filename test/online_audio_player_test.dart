import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:vieneu_app/data/online.dart';
import 'package:vieneu_app/services/online_audio_player.dart';

class FakeBackend implements OnlineAudioBackend {
  final played = <List<String>>[];
  final starts = <int>[];
  int pauses = 0;
  int resumes = 0;
  int stops = 0;
  bool disposed = false;
  final _index = StreamController<int>.broadcast();

  @override
  Future<void> playUrls(List<String> urls, {int startIndex = 0}) async {
    played.add(List.of(urls));
    starts.add(startIndex);
    _index.add(startIndex);
  }

  @override
  Future<void> pause() async => pauses++;

  @override
  Future<void> resume() async => resumes++;

  @override
  Future<void> stop() async => stops++;

  @override
  Stream<int> get sectionIndex => _index.stream;

  @override
  void dispose() => disposed = true;
}

OnlineDocument document(List<String> urls) => OnlineDocument(
      id: 'a',
      title: 'A',
      author: '',
      date: '',
      cover: '',
      source: '',
      sections: [
        OnlineSection(
          image: '',
          sentences: [
            for (final url in urls)
              OnlineSentence(text: 'Câu', audio: url),
          ],
        ),
      ],
    );

void main() {
  test('play skips empty audio URLs and reports playing', () async {
    final backend = FakeBackend();
    final player = OnlineAudioPlayer(backend: backend);
    await player.play(document(['a.mp3', '', 'b.mp3']));
    expect(backend.played.single, ['a.mp3', 'b.mp3']);
    expect(player.playing, isTrue);
    player.dispose();
  });

  test('pause and resume toggle playing and reach the backend', () async {
    final backend = FakeBackend();
    final player = OnlineAudioPlayer(backend: backend);
    await player.play(document(['a.mp3']));
    await player.pause();
    expect(player.playing, isFalse);
    expect(backend.pauses, 1);
    await player.resume();
    expect(player.playing, isTrue);
    expect(backend.resumes, 1);
    player.dispose();
  });

  test('next advances one section and stops at the last one', () async {
    final backend = FakeBackend();
    final player = OnlineAudioPlayer(backend: backend);
    await player.play(document(['a.mp3', 'b.mp3']));
    await player.next();
    expect(player.index, 1);
    expect(backend.starts, [0, 1]);
    await player.next();
    expect(player.index, 1);
    expect(backend.starts, [0, 1]);
    player.dispose();
  });

  test('playing another document replaces the previous URL list', () async {
    final backend = FakeBackend();
    final player = OnlineAudioPlayer(backend: backend);
    await player.play(document(['a.mp3', 'b.mp3']));
    await player.play(document(['c.mp3']));
    expect(backend.played.last, ['c.mp3']);
    await player.next();
    expect(backend.starts.last, 0);
    player.dispose();
  });

  test('dispose releases the backend', () {
    final backend = FakeBackend();
    final player = OnlineAudioPlayer(backend: backend);
    player.dispose();
    expect(backend.disposed, isTrue);
  });
}
