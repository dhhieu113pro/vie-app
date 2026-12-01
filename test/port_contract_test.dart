import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  test('mobile package has no embedded HTTP service', () {
    final manifest = File('android/app/src/main/AndroidManifest.xml')
        .readAsStringSync();
    expect(manifest, isNot(contains('dev.vieneu.http.ServerService')));
    expect(manifest, contains('mediaPlayback'));
    expect(manifest, contains('EngineDownloadService'));
    final libs = Directory('android/app/src/main/jniLibs/arm64-v8a');
    expect(File('${libs.path}/libvieneu_http.so').existsSync(), isFalse);
    final bindings = File('lib/services/native_reader.dart').readAsStringSync();
    expect(bindings, contains("DynamicLibrary.open('libvieffi.so')"));
    final ios = File('ios/Runner.xcodeproj/project.pbxproj').readAsStringSync();
    expect(ios, contains(r'$(PLATFORM_NAME)/libvieffi.a'));
    if (libs.existsSync()) {
      expect(File('${libs.path}/libvieffi.so').existsSync(), isTrue);
    }
  });
}
