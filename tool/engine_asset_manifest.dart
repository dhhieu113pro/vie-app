import 'dart:convert';
import 'dart:io';

import '../lib/services/engine_pack_assets.dart';

void main() {
  const encoder = JsonEncoder.withIndent('  ');
  stdout.writeln(
    encoder.convert({
      for (final entry in {
        'kokoro': kokoroAssets,
        'vieneu-turbo': vieneuAssets,
        'supertonic-3': supertonicAssets,
      }.entries)
        entry.key: [
          for (final asset in entry.value)
            {
              'url': asset.url,
              'path': asset.path,
              'bytes': asset.bytes,
              'group': asset.isVoice ? 'voices' : 'engine',
            },
        ],
    }),
  );
}
