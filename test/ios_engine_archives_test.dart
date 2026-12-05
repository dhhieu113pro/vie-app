import 'dart:convert';
import 'dart:io';

import 'package:archive/archive.dart';
import 'package:crypto/crypto.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vie_app/services/engine_pack_download.dart';
import 'package:vie_app/services/engine_pack_zip.dart';
import 'package:vie_app/services/engine_packs.dart';
import 'package:vie_app/services/ios_engine_archives.dart';
import 'package:vie_app/services/model_download.dart';
import 'package:vie_app/services/playback.dart';
import 'package:vie_app/services/reader_replay.dart';

class _Transfers extends IosEngineArchives {
  int starts = 0;
  int pauses = 0;
  List<EnginePackZip> started = [];
  List<Map<Object?, Object?>> items = [];

  @override
  Future<void> start(String modelId, List<EnginePackZip> zips) async {
    starts++;
    started = zips;
  }

  @override
  Future<void> pause(String modelId, List<EnginePackZip> zips) async {
    pauses++;
  }

  @override
  Future<List<Map<Object?, Object?>>> progress(
    String modelId,
    List<EnginePackZip> zips,
  ) async => items;
}

void main() {
  const weights = 'kokoro/weights';
  const voice = 'kokoro/voices/example';
  const pack = EnginePack(ReaderEngine.kokoro, [
    EngineAsset('https://example.com/model', weights, 8),
    EngineAsset('https://example.com/voice', voice, 2),
  ]);

  late Directory root;
  late _Transfers transfers;
  late EnginePackDownloadClient client;
  late File journal;
  late List<File> drafts;
  late List<EnginePackZip> zips;
  late bool foreground;

  setUp(() async {
    root = await Directory.systemTemp.createTemp('vie-ios-download-');
    transfers = _Transfers();
    foreground = false;
    client = EnginePackDownloadClient(
      root: root.path,
      pack: pack,
      iosArchives: transfers,
      canInstall: () => foreground,
    );
    journal = File(
      '${root.path}/.engine-downloads/${pack.engine.modelId}/ios-transfer.json',
    );
    await journal.parent.create(recursive: true);
    drafts = [];
    zips = [];
    for (final (path, size) in [(weights, 8), (voice, 2)]) {
      final archive = Archive()..addFile(ArchiveFile(path, size, List.filled(size, 1)));
      final bytes = ZipEncoder().encode(archive)!;
      final file = File('${root.path}/${drafts.length}.zip');
      await file.writeAsBytes(bytes);
      drafts.add(file);
      zips.add(EnginePackZip(
        Uri.parse('https://example.com/${drafts.length}.zip'),
        bytes.length,
        sha256.convert(bytes).toString(),
      ));
    }
    await journal.writeAsString(jsonEncode({
      'active': true,
      'archives': [
        for (final zip in zips)
          {'url': zip.uri.toString(), 'bytes': zip.bytes, 'digest': zip.digest},
      ],
    }));
  });

  tearDown(() async {
    await client.cancel();
    await root.delete(recursive: true);
  });

  Future<DownloadStatus> waitFor(bool Function(DownloadStatus) predicate) async {
    for (var i = 0; i < 400; i++) {
      final status = await client.status();
      if (predicate(status)) return status;
      await Future<void>.delayed(const Duration(milliseconds: 10));
    }
    final status = await client.status();
    throw StateError('Unexpected download state: ${status.state} ${status.message}');
  }

  test('reattaches, totals both archives and waits to install in foreground', () async {
    transfers.items = [
      {'path': drafts.first.path},
      {'running': true, 'bytes': 4},
    ];
    await client.restore();
    final progress = await waitFor((s) => s.doneBytes == zips.first.bytes + 4);
    expect(progress.state, 'downloading');
    expect(progress.totalBytes, zips.first.bytes + zips.last.bytes);
    expect(transfers.starts, 0);

    transfers.items = [for (final draft in drafts) {'path': draft.path}];
    await waitFor((s) => s.phase == 'downloaded');
    expect(File('${root.path}/$voice').existsSync(), isFalse);

    foreground = true;
    await waitFor((s) => s.state == 'ready');
    expect(File('${root.path}/$weights').lengthSync(), 8);
    expect(File('${root.path}/$voice').lengthSync(), 2);
    expect(journal.existsSync(), isFalse);
    final receipt = await readReaderReplayReceipt(root, pack.engine.modelId);
    expect(receipt?.model, zips.first.digest);
    expect(receipt?.voices, zips.last.digest);
  });

  test('resumes a stopped transfer as one batch and supports pausing', () async {
    transfers.items = [{}, {'error': 'Transfer stopped'}];
    await client.restore();
    final interrupted = await waitFor((s) => s.state == 'error');
    expect(interrupted.message, contains('Transfer stopped'));
    transfers.items = [
      {'running': true, 'bytes': 2},
      {'running': true, 'bytes': 4},
    ];
    await client.start();
    await waitFor((s) => s.doneBytes == 6);
    expect(transfers.starts, 1);
    expect(transfers.started.map((zip) => zip.digest), zips.map((zip) => zip.digest));
    await client.cancel();
    expect(transfers.pauses, 1);
    expect((await client.status()).state, 'cancelled');
    expect(jsonDecode(await journal.readAsString())['active'], isFalse);
  });

  Future<void> simulateFinalMovesBeforeCommit({int fill = 0}) async {
    final data =
        jsonDecode(await journal.readAsString()) as Map<String, dynamic>;
    data['installing'] = true;
    await journal.writeAsString(jsonEncode(data));
    for (final (path, size) in [(weights, 8), (voice, 2)]) {
      final file = File('${root.path}/$path');
      await file.parent.create(recursive: true);
      await file.writeAsBytes(List.filled(size, fill));
    }
  }

  test(
    'recovers an interrupted install even when every file is the right size',
    () async {
      await simulateFinalMovesBeforeCommit();
      await writeReaderReplayReceipt(root, pack.engine.modelId);
      transfers.items = [
        for (final draft in drafts) {'path': draft.path},
      ];
      foreground = true;
      await client.restore();
      await waitFor((s) => s.state == 'ready');
      expect(await File('${root.path}/$voice').readAsBytes(), [1, 1]);
      final receipt = await readReaderReplayReceipt(root, pack.engine.modelId);
      expect(receipt?.model, zips.first.digest);
      expect(receipt?.voices, zips.last.digest);
      expect(transfers.starts, 0);
      expect(journal.existsSync(), isFalse);
    },
  );

  test(
    'recognizes a committed receipt after relaunch without another transfer',
    () async {
      await simulateFinalMovesBeforeCommit(fill: 1);
      await writeReaderReplayReceipt(
        root,
        pack.engine.modelId,
        verifiedDigests: zips.map((zip) => zip.digest).toList(),
      );
      // Simulate a crash after archive cleanup but before journal deletion.
      for (final draft in drafts) {
        await draft.delete();
      }
      foreground = true;
      await client.restore();
      await waitFor((s) => s.state == 'ready');
      expect(transfers.starts, 0);
      expect(journal.existsSync(), isFalse);
    },
  );

  test('rejects an invalid staged archive without installing the engine', () async {
    await drafts.last.writeAsBytes(List.filled(zips.last.bytes, 0));
    transfers.items = [for (final draft in drafts) {'path': draft.path}];
    foreground = true;
    await client.restore();
    final failed = await waitFor((s) => s.state == 'error');
    expect(failed.message, contains('checksum mismatch'));
    expect(File('${root.path}/$weights').existsSync(), isFalse);
    expect(drafts.last.existsSync(), isFalse);
  });
}
