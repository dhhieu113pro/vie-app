import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:vie_app/services/app_storage.dart';
import 'package:vie_app/services/cit_playback.dart';
import 'package:vie_app/services/playback.dart';

void main() {
  test(
    'deletes one engine while preserving shared files and custom voices',
    () async {
      final root = await Directory.systemTemp.createTemp('engine-storage-');
      addTearDown(() => root.delete(recursive: true));
      Future<File> write(String path) async {
        final file = File('${root.path}/$path');
        await file.parent.create(recursive: true);
        return file.writeAsString('123');
      }

      final turbo = await write('models/vieneu_turbo/config.json');
      final nano = await write('models/vieneu_nano/config.json');
      final kokoro = await write('models/kokoro/onnx/model.onnx');
      final shared = await write('models/moss_onnx/data');
      final voice = await write('models/voices/huhi-custom/speaker.emb.txt');
      final partial = await write('engine-downloads/vieneu-turbo/part');
      final audio = await write('section_audio/section.wav');
      final storage = AppStorage(
        modelsRoot: Directory('${root.path}/models'),
        support: root,
        audioDir: Directory('${root.path}/audio'),
        sectionCache: audio.parent,
        waitForAudioWrites: () async {},
        deleteReaderAudio: (_) async {},
      );

      expect((await storage.engineSizes())[ReaderEngine.vieneu], 6);
      await storage.deleteEngine(ReaderEngine.vieneu);
      expect(await turbo.exists(), isFalse);
      expect(await partial.exists(), isFalse);
      expect(await shared.exists(), isTrue);
      expect(await nano.exists(), isTrue);
      await partial.parent.create(recursive: true);
      await storage.deleteEngine(ReaderEngine.nano);
      expect(await shared.exists(), isFalse);
      expect(await kokoro.exists(), isTrue);
      expect(await voice.exists(), isTrue);
      expect(await audio.exists(), isTrue);
    },
  );

  test(
    'counts real files once and clears only generated reader audio',
    () async {
      final root = await Directory.systemTemp.createTemp('reader-storage-');
      addTearDown(() => root.delete(recursive: true));
      final cache = Directory('${root.path}/code_cache');
      final support = Directory('${root.path}/files');
      Future<File> write(String path, String data) async {
        final file = File('${root.path}/$path');
        await file.parent.create(recursive: true);
        return file.writeAsString(data);
      }

      final engine = await write(
        'files/vieneu-models/kokoro/model.onnx',
        'model',
      );
      await cache.create();
      await Link('${cache.path}/kokoro').create(engine.parent.path);
      final partial = await write('files/engine-downloads/part', '123');
      final voice = await write('code_cache/voices/ref_codes.txt', 'voice');
      final section = await write('files/section_audio/section.wav', '1234');
      final sectionMetadata = await write(
        'files/section_audio/section.json',
        '{}',
      );
      final fetched = await write('code_cache/audio/history.wav', 'wav');
      final generated = await write('files/history/reader.wav', '12345');
      final unrelated = await write('files/history/user.wav', 'saved audio');
      final readingHistory = await write('files/reading_history.json', '[]');
      final index = await write(
        'files/history/entries.json',
        jsonEncode([
          {
            'id': 'reader',
            'mode': LocalHistoryStore.sectionMode,
            'format': 'wav',
          },
          {'id': 'user', 'mode': 'studio', 'format': 'wav'},
        ]),
      );
      await Link('${section.parent.path}/outside.wav').create(unrelated.path);

      final deleted = <String>[];
      final storage = AppStorage(
        modelsRoot: cache,
        support: support,
        audioDir: fetched.parent,
        sectionCache: section.parent,
        waitForAudioWrites: () async {},
        deleteReaderAudio: (ids) async {
          deleted.addAll(ids);
          await generated.delete();
          await index.writeAsString(
            '[{"id":"user","mode":"studio","format":"wav"}]',
          );
        },
      );

      expect(await storage.measure(), (engineBytes: 13, audioBytes: 14));
      await storage.clearGeneratedAudio();
      expect(deleted, ['reader']);
      expect(await storage.measure(), (engineBytes: 13, audioBytes: 0));
      for (final file in [engine, voice, partial, unrelated, readingHistory]) {
        expect(await file.exists(), isTrue);
      }
      for (final file in [section, sectionMetadata, fetched, generated]) {
        expect(await file.exists(), isFalse);
      }
      await storage.clearGeneratedAudio();
      expect(deleted, ['reader']);
    },
  );
}
