import 'dart:convert';
import 'dart:io';

import 'package:archive/archive_io.dart';
import 'package:crypto/crypto.dart';

import 'engine_packs.dart';

class EnginePackZip {
  const EnginePackZip(this.uri, this.bytes, this.digest);

  final Uri uri;
  final int bytes;
  final String digest;

  static Future<List<EnginePackZip>?> lookup(
    HttpClient http,
    Uri manifest,
    EnginePack pack,
  ) async {
    final request = await http.getUrl(manifest);
    final response = await request.close().timeout(const Duration(seconds: 10));
    if (response.statusCode == HttpStatus.notFound) return null;
    if (response.statusCode != HttpStatus.ok) {
      throw HttpException('HTTP ${response.statusCode}', uri: manifest);
    }
    final text = await utf8.decoder
        .bind(response.timeout(const Duration(seconds: 10)))
        .join();
    final data = jsonDecode(text) as Map<String, dynamic>;
    final entry = data[pack.engine.modelId] as Map<String, dynamic>?;
    if (entry == null) return null;
    return [
      _parse(manifest, entry['engine']),
      if (pack.assets.any((asset) => asset.isVoice))
        _parse(manifest, entry['voices']),
    ];
  }

  static EnginePackZip _parse(Uri manifest, Object? value) {
    if (value is! Map<String, dynamic>) {
      throw const FormatException('Missing engine or voice archive');
    }
    final uri = Uri.parse(value['url'] as String);
    final bytes = value['bytes'] as int;
    final digest = value['sha256'] as String;
    if (uri.scheme != manifest.scheme ||
        !uri.hasAuthority ||
        bytes <= 0 ||
        !RegExp(r'^[a-f0-9]{64}$').hasMatch(digest)) {
      throw const FormatException('Invalid engine ZIP manifest');
    }
    return EnginePackZip(uri, bytes, digest);
  }

  Future<bool> verify(File draft) async =>
      (await sha256.bind(draft.openRead()).first).toString() == digest;

  Future<List<String>> extract(
    File draft,
    Directory stage,
    List<EngineAsset> assets,
    bool Function() cancelled, {
    Set<String> optionalPortraits = const {},
  }) async {
    final input = InputFileStream(draft.path);
    try {
      final zip = ZipDirectory.read(input);
      final entries = <String, ({ZipFile file, int size})>{};
      final expected = {for (final asset in assets) asset.path: asset.bytes};
      for (final header in zip.fileHeaders) {
        final file = header.file!;
        final path = file.filename;
        if (path.startsWith('licenses/')) continue;
        final mode = (header.externalFileAttributes! >> 16) & 0xf000;
        final size = file.uncompressedSize;
        if (size == null ||
            (expected[path] != size &&
                (!optionalPortraits.contains(path) ||
                    size <= 0 ||
                    size > 64 * 1024)) ||
            entries.containsKey(path) ||
            file.flags & 1 != 0 ||
            (mode != 0 && mode != 0x8000) ||
            (file.compressionMethod != ZipFile.zipCompressionStore &&
                file.compressionMethod != ZipFile.zipCompressionDeflate)) {
          throw const FormatException('Unexpected file in engine archive');
        }
        entries[path] = (file: file, size: size);
      }
      if (!expected.keys.every(entries.containsKey)) {
        throw const FormatException('Missing files in engine archive');
      }
      for (final MapEntry(key: path, value: (:file, :size))
          in entries.entries) {
        if (cancelled()) return const [];
        final target = File('${stage.path}/$path');
        await target.parent.create(recursive: true);
        final sink = await target.open(mode: FileMode.write);
        try {
          final chunks = _chunks(file.rawContent!);
          final data = file.compressionMethod == ZipFile.zipCompressionDeflate
              ? ZLibCodec(raw: true).decoder.bind(chunks)
              : chunks;
          var written = 0;
          await for (final chunk in data) {
            if (cancelled()) return const [];
            written += chunk.length;
            if (written > size) {
              throw const FormatException('Unexpected extracted file size');
            }
            await sink.writeFrom(chunk);
          }
          if (written != size) {
            throw const FormatException('Incomplete extracted file');
          }
        } finally {
          await sink.close();
        }
      }
      return entries.keys.where(optionalPortraits.contains).toList();
    } finally {
      await input.close();
    }
  }

  Stream<List<int>> _chunks(InputStreamBase input) async* {
    while (!input.isEOS) {
      yield input.readBytes(64 * 1024).toUint8List();
    }
  }
}

Future<void> transferEngineFile(
  Uri uri,
  int bytes,
  HttpClient http,
  File draft,
  bool Function() cancelled,
  void Function(int) progress,
) async {
  var offset = await draft.exists() ? await draft.length() : 0;
  if (offset > bytes) {
    await draft.delete();
    offset = 0;
  }
  progress(offset);
  if (offset == bytes || cancelled()) return;

  final request = await http.getUrl(uri);
  request.headers.set(HttpHeaders.acceptEncodingHeader, 'identity');
  if (offset > 0)
    request.headers.set(HttpHeaders.rangeHeader, 'bytes=$offset-');
  final response = await request.close().timeout(const Duration(seconds: 30));
  final partial = response.statusCode == HttpStatus.partialContent;
  if (partial) {
    if (offset == 0 ||
        response.headers.value(HttpHeaders.contentRangeHeader) !=
            'bytes $offset-${bytes - 1}/$bytes') {
      throw const HttpException('Unexpected engine file range');
    }
  } else if (response.statusCode == HttpStatus.ok) {
    offset = 0;
    progress(0);
  } else {
    throw HttpException('HTTP ${response.statusCode}', uri: uri);
  }
  if (response.contentLength != -1 &&
      response.contentLength != bytes - offset) {
    throw const HttpException('Unexpected engine file size');
  }
  final sink = await draft.open(
    mode: partial ? FileMode.append : FileMode.write,
  );
  try {
    await for (final chunk in response.timeout(const Duration(seconds: 30))) {
      if (cancelled()) return;
      if (offset + chunk.length > bytes) {
        throw const HttpException('Unexpected engine file size');
      }
      await sink.writeFrom(chunk);
      offset += chunk.length;
      progress(offset);
    }
  } finally {
    await sink.close();
  }
  if (!cancelled() && offset != bytes) {
    throw const HttpException('Incomplete engine file');
  }
}
