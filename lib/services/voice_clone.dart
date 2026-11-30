import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'cit_playback.dart';
import 'native_reader.dart';

class SavedVoice {
  const SavedVoice(this.id, this.name, this.model);

  final String id;
  final String name;
  final String model;
}

class VoiceCloneClient {
  VoiceCloneClient({
    required this.modelsRoot,
    NativeReader? native,
    this.selectedModel,
  }) : native = native ?? NativeReader(modelsRoot);

  final Directory modelsRoot;
  final NativeReader native;
  final String? Function()? selectedModel;
  static const turbo = 'vieneu-turbo';
  static const nano = 'vieneu-nano';
  static const _metadata = '.vieneu-http.json';

  static bool supports(String? model) => model == turbo || model == nano;

  String newId() {
    final random = Random.secure();
    final suffix = List.generate(
      12,
      (_) => random.nextInt(16).toRadixString(16),
    ).join();
    return 'huhi-$suffix';
  }

  Future<String?> activeModel() async => selectedModel?.call();

  Future<List<SavedVoice>> list() async {
    final root = Directory('${modelsRoot.path}/voices');
    if (!await root.exists()) return const [];
    final voices = <SavedVoice>[];
    await for (final entry in root.list(followLinks: false)) {
      if (entry is! Directory) continue;
      final voice = await _read(entry);
      if (voice != null) voices.add(voice);
    }
    voices.sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
    return voices;
  }

  Future<SavedVoice?> _read(Directory directory) async {
    final id = directory.uri.pathSegments.where((part) => part.isNotEmpty).last;
    try {
      final meta = jsonDecode(
        await File('${directory.path}/$_metadata').readAsString(),
      );
      if (meta is! Map || meta['mine'] != true) return null;
      final model = meta['engine'] == 'Nano' ? nano : turbo;
      if (!await File('${directory.path}/speaker.emb.txt').exists() ||
          (model == turbo &&
              !await File('${directory.path}/ref_codes.txt').exists())) {
        return null;
      }
      final label = id.startsWith('huhi-') || id.startsWith('vtts-')
          ? meta['description']
          : meta['label'];
      return SavedVoice(
        id,
        label is String && label.isNotEmpty ? label : id,
        model,
      );
    } on FileSystemException {
      return null;
    } on FormatException {
      return null;
    }
  }

  Future<void> enroll({
    required String id,
    required String name,
    required String model,
    required File wav,
  }) async {
    if (!supports(model))
      throw const PlaybackException('Hãy chọn bộ đọc VieNeu.');
    final length = await wav.length();
    if (length < 44 || length > 32 * 1024 * 1024) {
      throw const PlaybackException(
        'Chọn tệp WAV có âm thanh và nhỏ hơn 32 MB.',
      );
    }
    final head = await wav.openRead(0, 12).expand((chunk) => chunk).toList();
    if (ascii.decode(head.take(4).toList(), allowInvalid: true) != 'RIFF' ||
        ascii.decode(head.skip(8).toList(), allowInvalid: true) != 'WAVE') {
      throw const PlaybackException('Tệp âm thanh phải có định dạng WAV.');
    }

    await native.enroll(model, id, name, wav.path);
  }

  Future<void> delete(SavedVoice voice) async {
    if (!RegExp(r'^[A-Za-z0-9_.-]+$').hasMatch(voice.id) ||
        voice.id == '.' ||
        voice.id == '..')
      return;
    final directory = Directory('${modelsRoot.path}/voices/${voice.id}');
    if (await FileSystemEntity.type(directory.path, followLinks: false) ==
            FileSystemEntityType.directory &&
        await _read(directory) != null) {
      await directory.delete(recursive: true);
    }
  }

  Future<void> preview(SavedVoice voice, File output) async {
    await native.synthesize(
      model: voice.model,
      text: 'Xin chào, đây là giọng mẫu.',
      voice: voice.id,
      language: 'vi',
      speed: 1,
      output: output.path,
    );
  }
}
