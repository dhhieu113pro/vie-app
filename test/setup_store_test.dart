import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:vieneu_app/services/setup_store.dart';

void main() {
  test('FileSetupStore persists completion across instances', () async {
    final root = await Directory.systemTemp.createTemp('vieneu-setup-');
    addTearDown(() => root.delete(recursive: true));
    final store = FileSetupStore(root);
    expect(store.isComplete, isFalse);
    await store.setComplete();
    expect(store.isComplete, isTrue);
    expect(File('${root.path}/setup_complete.marker').existsSync(), isTrue);
    expect(FileSetupStore(root).isComplete, isTrue);
  });

  test('MemorySetupStore flips on setComplete', () async {
    final store = MemorySetupStore();
    expect(store.isComplete, isFalse);
    await store.setComplete();
    expect(store.isComplete, isTrue);
    expect(MemorySetupStore(isComplete: true).isComplete, isTrue);
  });
}
