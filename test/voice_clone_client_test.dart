import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:vieneu_app/services/cit_playback.dart';
import 'package:vieneu_app/services/native_reader.dart';
import 'package:vieneu_app/services/voice_clone.dart';

class FakeReader extends NativeReader {
  FakeReader(super.modelsRoot);

  (String, String, String, String)? call;

  @override
  Future<void> enroll(String model, String id, String label, String wav) async {
    call = (model, id, label, wav);
  }
}

void main() {
  test('enrollment passes a local WAV path to Rust and lists only persisted clone packs', () async {
    final root = await Directory.systemTemp.createTemp('vtts-clones-test-');
    addTearDown(() => root.delete(recursive: true));
    final reader = FakeReader(root);
    final client = VoiceCloneClient(modelsRoot: root, native: reader);
    final wav = File('${root.path}/sample.wav');
    await wav.writeAsBytes([
      ...ascii.encode('RIFF0000WAVE'),
      ...List.filled(80, 0),
    ]);
    final id = client.newId();
    expect(id, matches(RegExp(r'^huhi-[0-9a-f]{12}$')));
    await client.enroll(
      id: id,
      name: 'Giọng mẫu',
      model: VoiceCloneClient.turbo,
      wav: wav,
    );
    expect(reader.call, (VoiceCloneClient.turbo, id, 'Giọng mẫu', wav.path));
    expect(await client.list(), isEmpty);
    final dir = await Directory('${root.path}/voices/$id')
        .create(recursive: true);
    await File('${dir.path}/.vieneu-http.json')
        .writeAsString(jsonEncode({'mine': true, 'description': 'Giọng mẫu'}));
    await File('${dir.path}/speaker.emb.txt').writeAsString('fixture');
    expect(await client.list(), isEmpty);
    await File('${dir.path}/ref_codes.txt').writeAsString('fixture');
    final voice = (await client.list()).single;
    expect(voice.name, 'Giọng mẫu');
    await dir.rename('${dir.parent.path}/vtts-0123456789ab');
    final legacyVoice = (await client.list()).single;
    expect(legacyVoice.name, 'Giọng mẫu');
    expect(legacyVoice.id, 'vtts-0123456789ab');
    await client.delete(legacyVoice);
    expect(await client.list(), isEmpty);
  });

  test('rejects files with non-WAV content before sending them', () async {
    final root = await Directory.systemTemp.createTemp('vtts-clones-test-');
    addTearDown(() => root.delete(recursive: true));
    final file = await File('${root.path}/broken.wav')
        .writeAsBytes(List.filled(50, 0));
    final client = VoiceCloneClient(modelsRoot: root);
    await expectLater(
      client.enroll(
        id: client.newId(),
        name: 'Voice',
        model: VoiceCloneClient.turbo,
        wav: file,
      ),
      throwsA(
        isA<PlaybackException>().having(
          (error) => error.message,
          'message',
          contains('WAV'),
        ),
      ),
    );
  });
}
