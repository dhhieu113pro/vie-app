import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vie_app/services/cit_playback.dart';
import 'package:vie_app/services/native_reader.dart';
import 'package:vie_app/services/playback.dart';
import 'package:vie_app/services/voice_profiles.dart';
import 'package:vie_app/services/reader_replay.dart';
import 'package:vie_app/services/wave_header.dart';

class FakeReader extends NativeReader {
  FakeReader(super.modelsRoot);

  final calls = <(String, String, String?, String?, double)>[];
  final replayCalls = <Map<String, Object?>>[];
  final chunks = StreamController<Uint8List>();
  final streaming = Completer<void>();
  bool cancelled = false;

  @override
  Future<double> synthesize({
    required String model,
    required String text,
    required String output,
    required double speed,
    String? voice,
    String? language,
  }) async {
    calls.add((model, text, voice, language, speed));
    await File(output)
        .writeAsBytes([...pcm16MonoWaveHeader(4, 24000), 1, 2, 3, 4]);
    return 1.25;
  }

  @override
  String replayKey(Map<String, Object?> input) {
    replayCalls.add(input);
    // The real Rust ABI is covered by the golden vector in vieffi.
    return 'v1-${sha256.convert(utf8.encode(jsonEncode(input)))}';
  }

  @override
  Future<List<dynamic>> voices(String model) async => [
    {'id': 'F1', 'name': 'F1', 'gender': 'female'},
    {'id': 'F1', 'name': 'Duplicate'},
  ];

  @override
  NativeTurboStream streamTurbo(String text, String? voice) {
    streaming.complete();
    return (
      pcm: chunks.stream,
      cancel: () {
        cancelled = true;
        if (!chunks.isClosed) {
          chunks.addError(StateError('cancelled'));
          unawaited(chunks.close());
        }
      },
    );
  }
}

void main() {
  late Directory root;
  late FakeReader native;
  late LocalSynthesisClient client;
  late LocalHistoryStore history;

  Future<void> touch(String relative) async {
    final file = File('${root.path}/$relative');
    await file.parent.create(recursive: true);
    await file.writeAsString('');
  }

  LocalSynthesisClient openClient(
    FakeReader reader, {
    ReaderEngine engine = ReaderEngine.vieneu,
  }) => LocalSynthesisClient(
    native: reader,
    support: root,
    initialEngine: engine,
    audioDir: Directory('${root.path}/audio'),
    cacheDir: Directory('${root.path}/cache'),
  );

  setUp(() async {
    root = await Directory.systemTemp.createTemp('local-reader-test-');
    native = FakeReader(root);
    client = openClient(native);
    history = LocalHistoryStore(root);
  });

  tearDown(() => root.delete(recursive: true));

  test(
    'sends synthesis options to Rust and reuses the section cache',
    () async {
      Future<AudioAsset> generate() => client.generate(
        'A short sentence.',
        voiceId: 'F1',
        voiceName: 'A voice',
        language: 'en',
        speed: 1.25,
      );

      final assets = await Future.wait([generate(), generate()]);
      final first = assets.first;
      expect(assets.last.localPath, first.localPath);
      expect(first.duration, 1.25);
      expect(native.calls.single, (
        'vieneu-turbo',
        'A short sentence.',
        'F1',
        'en',
        1.25,
      ));
      expect(await client.fetchAudio(first.audioUrl), first.localPath);
      expect((await generate()).localPath, first.localPath);
      expect(native.calls, hasLength(1));

      await touch('supertonic/onnx/tts.json');
      await client.switchReaderEngine(ReaderEngine.supertonic);
      expect((await client.listEngines()).activeModelId, 'supertonic-3');
      expect((await client.listVoices()).single.id, 'F1');
      expect(
        jsonDecode(await File('${root.path}/engine.json').readAsString()),
        {'model_id': 'supertonic-3'},
      );
      expect((await generate()).localPath, isNot(first.localPath));
      expect(native.calls.last.$1, 'supertonic-3');
    },
  );

  test(
    'verified packs reuse only unchanged replay settings and readable audio',
    () async {
      final client = openClient(native, engine: ReaderEngine.supertonic);
      Future<AudioAsset> play(
        String text, {
        String voice = 'F1',
        double speed = 1,
      }) => client.generate(text, voiceId: voice, language: 'vi', speed: speed);
      const first = 'Tiếng Việt 🎧';
      const second = 'Chương hai';
      await touch('supertonic/onnx/tts.json');
      final model = List.filled(32, '01').join();
      final voices = List.filled(32, '02').join();
      await writeReaderReplayReceipt(
        root,
        'supertonic-3',
        verifiedDigests: [model, voices],
      );
      final a = await play(first);
      final b = await play(second);
      expect(native.calls, hasLength(2));
      expect(native.replayCalls.first['model_revision'], model);
      expect(native.replayCalls.first['voice_revision'], voices);
      expect(native.replayCalls.first['text'], first);
      expect((await play(first)).localPath, a.localPath);
      expect(
        (await client.lookupCached(
          first,
          speed: 1,
          voiceId: 'F1',
          language: 'vi',
        ))?.localPath,
        a.localPath,
      );
      expect(native.calls, hasLength(2));

      final edited = await play('Tiếng Việt đã sửa 🎧');
      expect(edited.localPath, isNot(a.localPath));
      expect((await play(second)).localPath, b.localPath);
      expect(native.calls, hasLength(3));
      expect((await play(first, voice: 'F2')).localPath, isNot(a.localPath));
      expect((await play(first, speed: 1.25)).localPath, isNot(a.localPath));
      expect(native.calls, hasLength(5));
      await File(a.localPath).delete();
      await File(b.localPath)
          .writeAsBytes(List.filled(await File(b.localPath).length(), 0));
      expect(
        await client.lookupCached(
          first,
          speed: 1,
          voiceId: 'F1',
          language: 'vi',
        ),
        isNull,
      );
      expect(
        await client.lookupCached(
          second,
          speed: 1,
          voiceId: 'F1',
          language: 'vi',
        ),
        isNull,
      );
      await play(first);
      await play(second);
      expect(native.calls, hasLength(7));

      await writeReaderReplayReceipt(
        root,
        'supertonic-3',
        verifiedDigests: [List.filled(32, '03').join(), voices],
      );
      expect((await play(first)).localPath, isNot(a.localPath));
      expect(native.calls, hasLength(8));
    },
  );

  test('a named voice preview is reused after reopening the cache', () async {
    Future<AudioAsset> preview(LocalSynthesisClient client) => client.generate(
      voicePreviewText('Clara', language: 'en'),
      voiceId: 'F2',
      voiceName: 'Clara',
      language: 'en',
    );

    final first = await preview(
      openClient(native, engine: ReaderEngine.supertonic),
    );
    expect(native.calls.single.$2, "Hello, I'm Clara. This is a sample voice.");

    final reopenedReader = FakeReader(root);
    final replay = await preview(
      openClient(reopenedReader, engine: ReaderEngine.supertonic),
    );
    expect(replay.localPath, first.localPath);
    expect(reopenedReader.calls, isEmpty);
  });

  test('converts native PCM chunks to one cached PCM16 WAV', () async {
    await touch('moss_onnx/moss_audio_tokenizer_decode_step.onnx');
    final stream = client.streamTurboSection(
      'Xin chào.',
      voiceId: 'ngoc_huyen',
    );
    final live = stream.live.toList();
    await native.streaming.future;
    native.chunks.add(Uint8List.fromList([1, 0]));
    native.chunks.add(Uint8List.fromList([2, 0, 3, 0]));
    await native.chunks.close();
    final asset = await stream.audio;
    final bytes = await File(asset.localPath).readAsBytes();
    expect(ascii.decode(bytes.take(4).toList()), 'RIFF');
    expect(ByteData.sublistView(bytes).getUint32(24, Endian.little), 48000);
    expect(ByteData.sublistView(bytes).getUint32(40, Endian.little), 6);
    expect(bytes.sublist(44), [1, 0, 2, 0, 3, 0]);
    expect(await live, [
      [1, 0],
      [2, 0, 3, 0],
    ]);
    expect(asset.duration, 3 / 48000);
    expect(native.calls, isEmpty);
  });

  test('cancelling a Turbo stream leaves no partial cached WAV', () async {
    await touch('moss_onnx/moss_audio_tokenizer_decode_step.onnx');
    final stream = client.streamTurboSection('Xin chào.');
    final failure = expectLater(stream.audio, throwsStateError);
    await native.streaming.future;
    native.chunks.add(Uint8List.fromList([1, 0]));
    stream.cancel();
    await failure;
    expect(native.cancelled, isTrue);
    expect(await client.cacheDir!.list().toList(), isEmpty);
  });

  test(
    'Turbo falls back to one native generation without the stream graph',
    () async {
      final asset = await client.streamTurboSection('Xin chào.').audio;
      expect(asset.duration, 1.25);
      expect(native.calls, hasLength(1));
      expect(native.streaming.isCompleted, isFalse);
    },
  );

  test(
    'preserves legacy history and purges only reader section audio',
    () async {
      await touch('history/legacy.mp3');
      await touch('history/section.wav');
      await File('${root.path}/history/entries.json').writeAsString(
        jsonEncode([
          {
            'id': 'legacy',
            'text': 'Previous audio',
            'mode': 'tts',
            'audio_url': '/api/history/legacy/audio',
            'timestamp': 1760000000,
          },
          {'id': 'section', 'mode': LocalHistoryStore.sectionMode},
        ]),
      );
      await history.saveDocument(title: 'Draft', text: 'Some text');
      final entries = await history.list();
      expect(entries.map((item) => item.text), ['Some text', 'Previous audio']);
      expect(entries.last.timestamp, 1760000000000);
      expect(
        await client.fetchAudio(entries.last.audioUrl),
        '${root.path}/history/legacy.mp3',
      );
      await history.deleteReaderAudio(['section']);
      expect(await File('${root.path}/history/section.wav').exists(), isFalse);
      expect(await File('${root.path}/history/legacy.mp3').exists(), isTrue);
      await history.clear();
      expect(await history.list(), isEmpty);
    },
  );
}
