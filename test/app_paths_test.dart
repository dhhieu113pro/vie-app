import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:vieneu_app/services/app_paths.dart';

void main() {
  test('pickWritableRoot skips unwritable candidates', () async {
    final dir = await Directory.systemTemp.createTemp('vieneu-root-');
    addTearDown(() => dir.delete(recursive: true));
    final blocker = File('${dir.path}/not-a-directory');
    await blocker.create();
    final chosen = await pickWritableRoot([blocker.path, dir.path]);
    expect(chosen, dir.path);
    expect(File('${dir.path}/.vieneu_probe').existsSync(), isFalse);
  });

  test('pickWritableRoot throws when nothing is writable', () async {
    final dir = await Directory.systemTemp.createTemp('vieneu-root-');
    addTearDown(() => dir.delete(recursive: true));
    final blocker = File('${dir.path}/not-a-directory');
    await blocker.create();
    expect(pickWritableRoot([blocker.path]), throwsA(isA<StateError>()));
  });
}
