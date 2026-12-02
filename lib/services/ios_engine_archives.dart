import 'package:flutter/services.dart';

import 'engine_pack_zip.dart';

/// Native URLSession bridge. The system owns transfers while Flutter is suspended.
class IosEngineArchives {
  const IosEngineArchives();

  static const _channel = MethodChannel('vie/ios-engine-archives');

  List<Map<String, String>> _arguments(String modelId, List<EnginePackZip> zips) =>
      [
        for (final zip in zips)
          {'key': '$modelId/${zip.digest}', 'url': zip.uri.toString()},
      ];

  Future<void> start(String modelId, List<EnginePackZip> zips) =>
      _channel.invokeMethod<void>('start', _arguments(modelId, zips));

  Future<void> pause(String modelId, List<EnginePackZip> zips) =>
      _channel.invokeMethod<void>('pause', _arguments(modelId, zips));

  Future<List<Map<Object?, Object?>>> progress(
    String modelId,
    List<EnginePackZip> zips,
  ) async =>
      (await _channel.invokeListMethod<Map<Object?, Object?>>(
        'progress',
        _arguments(modelId, zips),
      )) ??
      (throw const FormatException('Missing iOS engine transfer status'));
}
