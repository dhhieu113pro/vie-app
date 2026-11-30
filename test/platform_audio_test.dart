import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:vieneu_app/services/platform_audio.dart';
import 'package:vieneu_app/services/playback.dart';

void main() {
  test('adapters satisfy the playback ports', () {
    final AudioSink sink = JustAudioSink();
    final AudioActions actions =
        SharePlusActions(downloads: Directory.systemTemp);
    expect(sink, isA<AudioSink>());
    expect(actions, isA<AudioActions>());
  });

  test('save copies the generated audio into the downloads directory',
      () async {
    final temp = await Directory.systemTemp.createTemp('vieneu-save-');
    final downloads = await Directory.systemTemp.createTemp('vieneu-downloads-');
    addTearDown(() async {
      await temp.delete(recursive: true);
      await downloads.delete(recursive: true);
    });
    final source = File('${temp.path}/clip.wav')..writeAsBytesSync([1, 2, 3]);

    await SharePlusActions(downloads: downloads).save(source.path);

    final saved = File('${downloads.path}/clip.wav');
    expect(saved.existsSync(), isTrue);
    expect(saved.readAsBytesSync(), [1, 2, 3]);
  });
}
