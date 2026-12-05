import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:vie_app/services/native_reader.dart';

void main() {
  test(
    'Dart and Rust agree on the shared replay golden key',
    () {
      // Key calculation must not open the reader or load any models.
      final native = NativeReader(Directory('unused'));
      final key = native.replayKey({
        'text': 'Tiếng Việt 🎧',
        'engine': 'vieneu-turbo',
        'voice': 'fixture-voice',
        'model_revision': List.filled(32, '01').join(),
        'voice_revision': List.filled(32, '02').join(),
        'recipe_revision': List.filled(32, '03').join(),
        'language': 'vi',
        'speed': 1.0,
      });
      expect(
        key,
        'v1-52b405201a786134a4e08a78ff9839dec3f3e20abe73f37649166635aaa768f9',
      );
    },
    skip: Platform.environment['VIE_TEST_REPLAY_FFI'] != '1'
        ? 'Build libvieffi and set VIE_TEST_REPLAY_FFI=1 to test the real ABI.'
        : false,
  );
}
