import 'dart:async';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:vieneu_app/services/engine_pack_download.dart';
import 'package:vieneu_app/services/engine_packs.dart';
import 'package:vieneu_app/services/model_download.dart';
import 'package:vieneu_app/services/playback.dart';

void main() {
  late Directory root;
  late HttpServer server;
  late EnginePackDownloadClient client;
  final requested = <String>[];
  Completer<void>? gate;
  int? modelBytes;

  setUp(() async {
    root = await Directory.systemTemp.createTemp('vtts-packs-');
    requested.clear();
    modelBytes = 8;
    gate = null;
    server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    server.listen((request) async {
      final path = request.uri.path;
      requested.add(path);
      if (path == '/weights') await gate?.future;
      request.response.add(
        List.filled(path == '/weights' ? modelBytes! : 2, 1),
      );
      await request.response.close();
    });
    final base = 'http://127.0.0.1:${server.port}';
    client = EnginePackDownloadClient(
      root: root.path,
      useHostedPacks: false,
      pack: EnginePack(ReaderEngine.kokoro, [
        EngineAsset('$base/weights', 'kokoro/weights', 8),
        EngineAsset('$base/config', 'kokoro/config', 2),
      ]),
    );
  });

  tearDown(() async {
    await client.cancel();
    await server.close(force: true);
    await root.delete(recursive: true);
  });

  Future<DownloadStatus> waitFor(String state) async {
    for (var i = 0; i < 200; i++) {
      final status = await client.status();
      if (status.state == state) return status;
      await Future<void>.delayed(const Duration(milliseconds: 10));
    }
    throw StateError('Expected $state, got ${(await client.status()).state}');
  }

  test(
    'reports the full size, installs the pack and reuses installed files',
    () async {
      await client.start();
      expect((await client.status()).totalBytes, 10);
      final ready = await waitFor('ready');
      expect(ready.doneBytes, 10);
      expect(ready.percent, 100);
      expect(File('${root.path}/kokoro/weights').lengthSync(), 8);
      expect(requested, ['/weights', '/config']);

      requested.clear();
      await client.start();
      await waitFor('ready');
      expect(requested, isEmpty);
    },
  );

  test('rejects a truncated file and keeps the next file untouched', () async {
    modelBytes = 3;
    await client.start();
    expect(
      (await waitFor('error')).message,
      contains('Incomplete engine file'),
    );
    expect(requested, ['/weights']);
    expect(File('${root.path}/kokoro/config').existsSync(), isFalse);
    expect(
      File('${root.path}/.engine-downloads/kokoro/files/kokoro/weights.part')
          .lengthSync(),
      3,
    );
  });

  test(
    'cancel stops the current request so the next file is not fetched',
    () async {
      gate = Completer<void>();
      await client.start();
      for (var i = 0; i < 200 && requested.isEmpty; i++) {
        await Future<void>.delayed(const Duration(milliseconds: 10));
      }
      await client.cancel();
      gate!.complete();
      await waitFor('cancelled');
      expect(requested, ['/weights']);
      expect(File('${root.path}/kokoro/weights').existsSync(), isFalse);
    },
  );
}
