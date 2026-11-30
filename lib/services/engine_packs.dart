import 'engine_pack_assets.dart';
import 'playback.dart';

export 'engine_pack_assets.dart' show EngineAsset;

class EnginePack {
  const EnginePack(this.engine, this.assets, {int? archiveBytes})
    : _archiveBytes = archiveBytes;

  final ReaderEngine engine;
  String get label => engine.label;
  final List<EngineAsset> assets;
  final int? _archiveBytes;
  int get downloadBytes => _archiveBytes ?? totalBytes;
  int get totalBytes => assets.fold(0, (total, file) => total + file.bytes);

  static const downloadableEngines = [
    ReaderEngine.vieneu,
    ReaderEngine.kokoro,
    ReaderEngine.supertonic,
  ];

  // Combined engine and voices ZIP sizes from the hosted v1 catalog.
  static EnginePack forEngine(ReaderEngine engine) => switch (engine) {
    ReaderEngine.kokoro => EnginePack(
      ReaderEngine.kokoro,
      kokoroAssets,
      archiveBytes: 315907538,
    ),
    ReaderEngine.vieneu => EnginePack(
      ReaderEngine.vieneu,
      vieneuAssets,
      archiveBytes: 405381849,
    ),
    ReaderEngine.supertonic => EnginePack(
      ReaderEngine.supertonic,
      supertonicAssets,
      archiveBytes: 372508208,
    ),
    ReaderEngine.nano => throw UnsupportedError(
      'There is no Nano download pack',
    ),
  };
}

String downloadMegabytes(int bytes) => (bytes / 1000000).toStringAsFixed(2);
