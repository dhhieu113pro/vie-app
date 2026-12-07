import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:crypto/crypto.dart';

/// An install writes this only after checking both archive hashes. Previously
/// installed packs keep their existing cache keys until they are replaced.
typedef ReaderReplayReceipt = ({String? model, String? voices, String? epoch});

File _receipt(Directory root, String modelId) =>
    File('${root.path}/.reader-replay/$modelId.json');

Future<ReaderReplayReceipt?> readReaderReplayReceipt(
  Directory root,
  String modelId,
) async {
  final file = _receipt(root, modelId);
  if (!await file.exists()) return null;
  const invalid = (model: null, voices: null, epoch: null);
  try {
    if (await file.length() > 1024) return invalid;
    final value = jsonDecode(await file.readAsString());
    if (value is! Map) return invalid;
    final model = value['model'];
    final voices = value['voices'];
    final epoch = value['epoch'];
    final digest = RegExp(r'^[0-9a-f]{64}$');
    if (model is String &&
        voices is String &&
        digest.hasMatch(model) &&
        digest.hasMatch(voices)) {
      return (model: model, voices: voices, epoch: null);
    }
    if (epoch is String && digest.hasMatch(epoch)) {
      return (model: null, voices: null, epoch: epoch);
    }
    return invalid;
  } on FormatException {
    return invalid;
  } on FileSystemException {
    return invalid;
  }
}

Future<void> writeReaderReplayReceipt(
  Directory root,
  String modelId, {
  List<String>? verifiedDigests,
}) async {
  final file = _receipt(root, modelId);
  await file.parent.create(recursive: true);
  final stage = await file.parent.createTemp('.receipt-');
  try {
    final draft = File('${stage.path}/receipt.json');
    final random = Random.secure();
    final value = verifiedDigests == null
        ? {
            'epoch': sha256
                .convert(List.generate(32, (_) => random.nextInt(256)))
                .toString(),
          }
        : {'model': verifiedDigests.first, 'voices': verifiedDigests.last};
    await draft.writeAsString(jsonEncode(value), flush: true);
    await draft.rename(file.path);
  } finally {
    await stage.delete(recursive: true);
  }
}

/// Turbo and Nano read these two small files directly for explicitly selected
/// voices. Hash the real voice data, including custom voices outside the ZIP.
Future<String?> readerVoiceRevision(
  Directory root,
  String voice, {
  required bool turbo,
}) async {
  if (!RegExp(r'^[a-zA-Z0-9_.-]+$').hasMatch(voice) ||
      voice == '.' ||
      voice == '..') {
    return null;
  }
  try {
    final files = ['speaker.emb.txt', if (turbo) 'ref_codes.txt'];
    final identities = <String>[];
    for (final name in files) {
      final file = File('${root.path}/voices/$voice/$name');
      if (await file.length() > 256 * 1024) return null;
      identities.add(sha256.convert(await file.readAsBytes()).toString());
    }
    return sha256.convert(utf8.encode(jsonEncode(identities))).toString();
  } on FileSystemException {
    return null;
  }
}
