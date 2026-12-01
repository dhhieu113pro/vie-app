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

  static Future<EnginePack?> pendingPack([String? modelId]) async {
    final id = modelId ?? await _channel.invokeMethod<String>('pending');
    for (final engine in EnginePack.downloadableEngines) {
      if (engine.modelId == id) return EnginePack.forEngine(engine);
    }
    return null;
  }

  static void listen({
    void Function(String?)? onOpen,
    void Function(ReaderEngine)? onInstalled,
  }) {
    _channel.setMethodCallHandler(
      onOpen == null && onInstalled == null
          ? null
          : (call) async {
              if (call.method == 'openDownload')
                onOpen?.call(call.arguments as String?);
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
    final pack = await pendingPack();
    if (pack == null) return null;
    return (pack.engine, await _readStatus(pack.engine.modelId));
  }

  static Future<Map<ReaderEngine, DownloadStatus>> downloadStatuses() async {
    final entries = await Future.wait(
      EnginePack.downloadableEngines.map(
        (engine) async => MapEntry(engine, await _readStatus(engine.modelId)),
      ),
    );
    return Map.fromEntries(
      entries.where((entry) => entry.value.state != 'idle'),
    );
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
  final clients = <String, EnginePackDownloadClient>{};
  channel.setMethodCallHandler((call) async {
    if (call.method == 'cancel') {
      await clients[call.arguments]?.cancel();
      return;
    }
    if (call.method != 'start') return;
    final args = call.arguments as Map;
    final id = args['model_id'] as String;
    if (clients.containsKey(id)) return;
    final pack = EnginePack.forEngine(
      EnginePack.downloadableEngines.singleWhere(
        (engine) => engine.modelId == id,
      ),
    );
    final worker = EnginePackDownloadClient(
      root: args['root'] as String,
      cachePath: args['cache'] as String,
      pack: pack,
    );
    clients[id] = worker;
    unawaited(() async {
      await worker.start();
      while (true) {
        final status = await worker.status();
        if (!status.isActive) clients.remove(id);
        await channel.invokeMethod<void>('progress', {
          'model_id': id,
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
