import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:archive/archive.dart';
import 'package:crypto/crypto.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vie_app/services/engine_pack_download.dart';
import 'package:vie_app/services/engine_pack_zip.dart';
import 'package:vie_app/services/engine_packs.dart';
import 'package:vie_app/services/model_download.dart';
import 'package:vie_app/services/playback.dart';
import 'package:vie_app/services/reader_replay.dart';

void main() {
  late Directory root;
  late HttpServer server;
  late EnginePackDownloadClient client;
  late List<int> zip;
  late String digest;
  late List<int> voices;
  late bool splitPack;
  late bool ignoreRange;
  late bool pauseFirstRequest;
  late Completer<void> releaseResponse;
  final ranges = <String?>[];
  final voiceRanges = <String?>[];

  const asset = EngineAsset('', 'kokoro/model.bin', 128);
  const voice = EngineAsset('', 'kokoro/voices/default.bin', 128);

  EnginePackDownloadClient createClient() => EnginePackDownloadClient(
    root: root.path,
    pack: EnginePack(ReaderEngine.kokoro, [asset, if (splitPack) voice]),
    manifest: Uri.parse('http://127.0.0.1:${server.port}/v1.json'),
  );

  List<int> archiveWith(String name) => ZipEncoder().encode(
    Archive()
      ..addFile(ArchiveFile(name, asset.bytes, List.filled(asset.bytes, 3))),
  )!;

  setUp(() async {
    root = await Directory.systemTemp.createTemp('vtts-hosted-');
    server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    zip = archiveWith(asset.path);
    voices = archiveWith(voice.path);
    splitPack = false;
    digest = sha256.convert(zip).toString();
    ignoreRange = false;
    pauseFirstRequest = false;
    releaseResponse = Completer<void>();
    ranges.clear();
    voiceRanges.clear();
    server.listen((request) async {
      final response = request.response;
      if (request.uri.path == '/v1.json') {
        response.write(
          jsonEncode({
            'kokoro': {
              'engine': {
                'url': 'http://127.0.0.1:${server.port}/kokoro.zip',
                'bytes': zip.length,
                'sha256': digest,
              },
              if (splitPack)
                'voices': {
                  'url': 'http://127.0.0.1:${server.port}/voices.zip',
                  'bytes': voices.length,
                  'sha256': sha256.convert(voices).toString(),
                },
            },
          }),
        );
      } else {
        final range = request.headers.value(HttpHeaders.rangeHeader);
        final isVoice = request.uri.path == '/voices.zip';
        final payload = isVoice ? voices : zip;
        final requests = isVoice ? voiceRanges : ranges;
        requests.add(range);
        if (range != null && !ignoreRange) {
          final offset = int.parse(range.substring(6, range.length - 1));
          response.statusCode = HttpStatus.partialContent;
          response.headers.set(
            HttpHeaders.contentRangeHeader,
            'bytes $offset-${payload.length - 1}/${payload.length}',
          );
          response.add(payload.sublist(offset));
        } else if (pauseFirstRequest &&
            isVoice == splitPack &&
            requests.length == 1) {
          response.bufferOutput = false;
          response.add(payload.take(40).toList());
          await response.flush();
          await releaseResponse.future;
        } else {
          response.add(payload);
        }
      }
      await response.close();
    });
    client = createClient();
  });

  tearDown(() async {
    if (!releaseResponse.isCompleted) releaseResponse.complete();
    await client.cancel();
    await server.close(force: true);
    await root.delete(recursive: true);
  });

  Future<DownloadStatus> waitFor(bool Function(DownloadStatus) ready) async {
    for (var i = 0; i < 300; i++) {
      final status = await client.status();
      if (ready(status)) return status;
      await Future<void>.delayed(const Duration(milliseconds: 10));
    }
    final status = await client.status();
    throw StateError('Last state: ${status.state} ${status.message}');
  }

  for (final supportsRange in [true, false]) {
    test(
      'a new client resumes a partial ZIP (range: $supportsRange)',
      () async {
        pauseFirstRequest = true;
        ignoreRange = !supportsRange;
        await client.start();
        await waitFor((status) => status.doneBytes == 40);
        await client.cancel();
        releaseResponse.complete();
        expect((await client.status()).state, 'cancelled');

        client = createClient();
        await client.start();
        final ready = await waitFor((status) => !status.isActive);
        expect(ready.state, 'ready', reason: ready.message);
        expect(ready.totalBytes, zip.length);
        expect(ranges, [null, 'bytes=40-']);
        expect(
          File('${root.path}/${asset.path}').readAsBytesSync(),
          List.filled(asset.bytes, 3),
        );
      },
    );
  }

  test('resuming voices reuses the engine archive and installs both', () async {
    splitPack = true;
    pauseFirstRequest = true;
    client = createClient();
    await client.start();
    await waitFor((status) => status.doneBytes == zip.length + 40);
    await client.cancel();
    releaseResponse.complete();
    expect(File('${root.path}/${asset.path}').existsSync(), isFalse);

    client = createClient();
    await client.start();
    final ready = await waitFor((status) => !status.isActive);
    expect(ready.state, 'ready', reason: ready.message);
    expect(ready.doneBytes, zip.length + voices.length);
    expect(ready.totalBytes, ready.doneBytes);
    expect(ranges, [null]);
    expect(voiceRanges, [null, 'bytes=40-']);
    expect(File('${root.path}/${asset.path}').lengthSync(), asset.bytes);
    expect(File('${root.path}/${voice.path}').lengthSync(), voice.bytes);
    final receipt = await readReaderReplayReceipt(root, ReaderEngine.kokoro.modelId);
    expect(receipt?.model, digest);
    expect(receipt?.voices, sha256.convert(voices).toString());
  });

  test('a bad checksum is discarded without installing files', () async {
    digest = '0' * 64;
    await client.start();
    final status = await waitFor((status) => status.state == 'error');
    expect(status.message, contains('checksum mismatch'));
    expect(File('${root.path}/${asset.path}').existsSync(), isFalse);
    await client.start();
    await waitFor((status) => status.state == 'error');
    expect(ranges, [null, null]);
  });

  test(
    'illustrated ZIP extracts allowed portraits beside existing files',
    () async {
      const path = 'voices/ngoc_huyen/avatar.webp';
      final packed = ZipEncoder().encode(
        Archive()
          ..addFile(
            ArchiveFile(voice.path, voice.bytes, List.filled(voice.bytes, 3)),
          )
          ..addFile(ArchiveFile(path, 3, [1, 2, 3])),
      )!;
      final archive = EnginePackZip(
        Uri.parse('https://example.com/voices.zip'),
        packed.length,
        sha256.convert(packed).toString(),
      );
      final draft = await File('${root.path}/illustrated.zip')
          .writeAsBytes(packed);
      final stage = await Directory('${root.path}/stage').create();
      await expectLater(
        archive.extract(draft, stage, [voice], () => false),
        throwsFormatException,
      );
      expect(
        await archive.extract(
          draft,
          stage,
          [voice],
          () => false,
          optionalPortraits: {path},
        ),
        [path],
      );
      expect(File('${stage.path}/$path').readAsBytesSync(), [1, 2, 3]);
      expect(File('${stage.path}/${voice.path}').lengthSync(), voice.bytes);
    },
  );

  test('a ZIP containing an unexpected path cannot install anything', () async {
    zip = archiveWith('../model.bin');
    digest = sha256.convert(zip).toString();
    await client.start();
    final status = await waitFor((status) => status.state == 'error');
    expect(status.message, contains('Unexpected file in engine archive'));
    expect(File('${root.path}/model.bin').existsSync(), isFalse);
    expect(File('${root.path}/${asset.path}').existsSync(), isFalse);
  });
}
