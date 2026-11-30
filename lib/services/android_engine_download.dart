import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import 'engine_pack_download.dart';
import 'engine_packs.dart';
import 'model_download.dart';
import 'playback.dart';

class AndroidEngineDownloadClient implements ModelDownloadClient {
  const AndroidEngineDownloadClient(this.root, this.pack);

  final String root;
  final EnginePack pack;
  static const _channel = MethodChannel('vieneu/engine-download');

  static Future<EnginePack?> pendingPack() async {
    final id = await _channel.invokeMethod<String>('pending');
    for (final engine in EnginePack.downloadableEngines) {
      if (engine.modelId == id) return EnginePack.forEngine(engine);
    }
    return null;
  }

  static void listen({
    void Function()? onOpen,
    void Function(ReaderEngine)? onInstalled,
  }) {
    _channel.setMethodCallHandler(
      onOpen == null && onInstalled == null
          ? null
          : (call) async {
              if (call.method == 'openDownload') onOpen?.call();
              if (call.method == 'engineInstalled') {
                final engine = EnginePack.downloadableEngines
                    .where((engine) => engine.modelId == call.arguments)
                    .firstOrNull;
                if (engine != null) onInstalled?.call(engine);
              }
            },
    );
  }

  @override
  Future<void> start() async {
    try {
      await _channel.invokeMethod<void>('start', {
        'root': root,
        'model_id': pack.engine.modelId,
        'label': pack.label,
      });
    } on PlatformException catch (error) {
      throw ModelDownloadException(error.message ?? error.code);
    }
  }

  @override
  Future<DownloadStatus> status() async {
    final status = await peekStatus();
    if (status.state == 'ready') {
      try {
        await _channel.invokeMethod<void>('acknowledge', pack.engine.modelId);
      } on PlatformException catch (error) {
        throw ModelDownloadException(error.message ?? error.code);
      }
    }
    return status;
  }

  Future<DownloadStatus> peekStatus() async {
    try {
      return await _readStatus(pack.engine.modelId);
    } on PlatformException catch (error) {
      throw ModelDownloadException(error.message ?? error.code);
    }
  }

  static Future<(ReaderEngine, DownloadStatus)?> pendingStatus() async {
    for (final engine in EnginePack.downloadableEngines) {
      final status = await _readStatus(engine.modelId);
      if (status.state != 'idle') return (engine, status);
    }
    return null;
  }

  static Future<DownloadStatus> _readStatus(String modelId) async {
    final map = await _channel.invokeMapMethod<String, dynamic>(
      'status',
      modelId,
    );
    return DownloadStatus.fromJson(map ?? {});
  }

  @override
  Future<void> cancel() async {
    try {
      await _channel.invokeMethod<void>('cancel', pack.engine.modelId);
    } on PlatformException catch (error) {
      throw ModelDownloadException(error.message ?? error.code);
    }
  }
}

Future<void> runEngineDownloadService() async {
  WidgetsFlutterBinding.ensureInitialized();
  const channel = MethodChannel('vieneu/engine-download-worker');
  EnginePackDownloadClient? client;
  channel.setMethodCallHandler((call) async {
    if (call.method == 'cancel') {
      await client?.cancel();
      return;
    }
    if (call.method != 'start') return;
    final args = call.arguments as Map;
    final pack = EnginePack.forEngine(
      EnginePack.downloadableEngines.singleWhere(
        (engine) => engine.modelId == args['model_id'],
      ),
    );
    final worker = EnginePackDownloadClient(
      root: args['root'] as String,
      cachePath: args['cache'] as String,
      pack: pack,
    );
    client = worker;
    unawaited(() async {
      await worker.start();
      while (true) {
        final status = await worker.status();
        await channel.invokeMethod<void>('progress', {
          'state': status.state,
          'phase': status.phase,
          'percent': status.percent,
          'done_bytes': status.doneBytes,
          'total_bytes': status.totalBytes,
          'current_file': status.currentFile,
          'message': status.message,
        });
        if (!status.isActive) break;
        await Future<void>.delayed(const Duration(milliseconds: 750));
      }
    }());
  });
  await channel.invokeMethod<void>('ready');
}
