import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:archive/archive.dart';
import 'package:flutter/foundation.dart' show compute;
import 'package:flutter/services.dart';
import 'package:xml/xml.dart';

const _channel = MethodChannel('vie/document-thumbnail');
const _width = 144;
const _height = 192;

Future<Uint8List?> readDocumentThumbnail(
  String format,
  String path, {
  Uint8List? bytes,
}) async {
  try {
    switch (format.toLowerCase()) {
      case 'epub':
        final source = bytes ?? await File(path).readAsBytes();
        final cover = await compute(_epubCover, source);
        return cover == null ? null : await _resizeCover(cover);
      case 'pdf':
        return await _channel.invokeMethod<Uint8List>('pdf', path);
      default:
        return null;
    }
  } catch (_) {
    // A missing source or unreadable cover leaves the existing format icon.
    return null;
  }
}

Uint8List? _epubCover(Uint8List bytes) {
  final archive = ZipDecoder().decodeBytes(bytes);
  final files = {
    for (final file in archive.files)
      if (file.isFile) file.name: file,
  };
  XmlDocument xml(ArchiveFile entry) =>
      XmlDocument.parse(utf8.decode(entry.content as List<int>));

  ArchiveFile? cover;
  if (files['META-INF/container.xml'] case final container?) {
    final path = xml(container)
        .findAllElements('rootfile')
        .firstOrNull
        ?.getAttribute('full-path');
    if (files[path] case final opf?) {
      final package = xml(opf);
      final images = package
          .findAllElements('item')
          .where(
            (item) =>
                item.getAttribute('media-type')?.startsWith('image/') ?? false,
          );
      final legacyId = package
          .findAllElements('meta')
          .where((item) => item.getAttribute('name') == 'cover')
          .firstOrNull
          ?.getAttribute('content');
      final item =
          images
              .where(
                (item) => (item.getAttribute('properties') ?? '')
                    .split(RegExp(r'\s+'))
                    .contains('cover-image'),
              )
              .firstOrNull ??
          images
              .where(
                (item) =>
                    legacyId != null && item.getAttribute('id') == legacyId,
              )
              .firstOrNull;
      if (item?.getAttribute('href') case final href?) {
        final uri = Uri(path: opf.name).resolve(href);
        if (!uri.hasScheme && !uri.hasAuthority) {
          cover = files[uri.pathSegments.join('/')];
        }
      }
    }
  }
  cover ??= files.values
      .where(
        (entry) => RegExp(
          r'(?:^|/)cover\.(?:jpe?g|png|webp)$',
          caseSensitive: false,
        ).hasMatch(entry.name),
      )
      .firstOrNull;
  if (cover == null || cover.size > 8 * 1024 * 1024) return null;
  return Uint8List.fromList(cover.content as List<int>);
}

Future<Uint8List?> _resizeCover(Uint8List bytes) async {
  final buffer = await ui.ImmutableBuffer.fromUint8List(bytes);
  ui.ImageDescriptor? descriptor;
  ui.Codec? codec;
  ui.Image? image;
  try {
    descriptor = await ui.ImageDescriptor.encoded(buffer);
    if (descriptor.width * descriptor.height > 40000000) return null;
    final scale = math.min(
      1.0,
      math.min(_width / descriptor.width, _height / descriptor.height),
    );
    codec = await descriptor.instantiateCodec(
      targetWidth: math.max(1, (descriptor.width * scale).round()),
      targetHeight: math.max(1, (descriptor.height * scale).round()),
    );
    image = (await codec.getNextFrame()).image;
    final png = await image.toByteData(format: ui.ImageByteFormat.png);
    return png?.buffer.asUint8List(png.offsetInBytes, png.lengthInBytes);
  } finally {
    image?.dispose();
    codec?.dispose();
    descriptor?.dispose();
    buffer.dispose();
  }
}
