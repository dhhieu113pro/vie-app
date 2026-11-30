import 'dart:convert';

import 'package:archive/archive.dart';
import 'package:file_picker/file_picker.dart';
import 'package:vieneu_app/data/library.dart';

Future<LibraryBook?> pickLibraryDocument() async {
  final files = await FilePicker.pickFiles(
    type: FileType.custom,
    allowedExtensions: ['pdf', 'epub', 'txt'],
  );
  final file = files.firstOrNull;
  final path = file?.path;
  if (file == null || path == null) return null;
  final bytes = await file.readAsBytes();
  return buildBook(
    filename: path.split(RegExp(r'[\\/]')).last,
    bytes: bytes,
    sourcePath: path,
  );
}

class ImportResult {
  const ImportResult({
    required this.title,
    required this.author,
    required this.text,
    required this.format,
  });

  final String title;
  final String author;
  final String text;
  final String format;
}

/// Pure text extraction. Returns '' when the bytes cannot be read as text,
/// so callers can explain "no text found" instead of crashing.
String extractText({required String filename, required List<int> bytes}) {
  final dot = filename.lastIndexOf('.');
  if (dot < 0) return '';
  final ext = filename.substring(dot + 1).toLowerCase();
  try {
    switch (ext) {
      case 'txt':
        return utf8.decode(bytes, allowMalformed: true).trim();
      case 'epub':
        return _epubText(bytes);
      case 'pdf':
        return _pdfText(bytes);
      default:
        return '';
    }
  } catch (_) {
    return '';
  }
}

LibraryBook buildBook({
  required String filename,
  required List<int> bytes,
  required String sourcePath,
}) {
  final text = extractText(filename: filename, bytes: bytes);
  if (text.isEmpty) throw ArgumentError('no text found');
  final base = filename.split(RegExp(r'[\\/]')).last;
  final dot = base.lastIndexOf('.');
  final title = dot > 0 ? base.substring(0, dot) : base;
  final ext = dot > 0 ? base.substring(dot + 1).toLowerCase() : 'txt';
  return LibraryBook(
    id: '${DateTime.now().microsecondsSinceEpoch}-${Object().hashCode}',
    title: title,
    author: '',
    format: ext,
    sourcePath: sourcePath,
    text: text,
    addedAt: DateTime.now(),
  );
}

String _epubText(List<int> bytes) {
  final archive = ZipDecoder().decodeBytes(bytes);
  final parts = <String>[];
  for (final file in archive.files) {
    if (!file.isFile) continue;
    final name = file.name.toLowerCase();
    if (!name.endsWith('.html') &&
        !name.endsWith('.xhtml') &&
        !name.endsWith('.htm')) {
      continue;
    }
    final content = file.content;
    final raw = content is List<int>
        ? utf8.decode(content, allowMalformed: true)
        : content.toString();
    final plain = _stripHtml(raw);
    if (plain.isNotEmpty) parts.add(plain);
  }
  return parts.join('\n\n').trim();
}

String _stripHtml(String html) {
  var text = html.replaceAll(
      RegExp(r'<(script|style)[^>]*>.*?</\1>',
          caseSensitive: false, dotAll: true),
      ' ');
  text = text.replaceAll(RegExp(r'<[^>]+>'), ' ');
  text = text.replaceAllMapped(RegExp(r'&(#x?[0-9a-fA-F]+|[a-zA-Z]+);'),
      (match) => _entity(match.group(1)!));
  return text.replaceAll(RegExp(r'\s+'), ' ').trim();
}

String _entity(String name) => switch (name) {
      'amp' => '&',
      'lt' => '<',
      'gt' => '>',
      'quot' => '"',
      'apos' => "'",
      'nbsp' => ' ',
      _ => name.startsWith('#x')
          ? String.fromCharCode(int.tryParse(name.substring(2), radix: 16) ?? 32)
          : name.startsWith('#')
              ? String.fromCharCode(int.tryParse(name.substring(1)) ?? 32)
              : name,
    };

String _pdfText(List<int> bytes) {
  final raw = String.fromCharCodes(bytes);
  final chunks = <String>[raw];
  for (final match in RegExp(r'stream\r?\n').allMatches(raw)) {
    final start = match.end;
    final end = raw.indexOf('endstream', start);
    if (end < start) continue;
    final header = raw.substring(match.start > 300 ? match.start - 300 : 0, match.start);
    if (!header.contains('/FlateDecode')) continue;
    var slice = bytes.sublist(start, end);
    while (slice.isNotEmpty && (slice.last == 10 || slice.last == 13)) {
      slice = slice.sublist(0, slice.length - 1);
    }
    try {
      chunks.add(String.fromCharCodes(ZLibDecoder().decodeBytes(slice)));
    } catch (_) {}
  }

  final words = <String>[];
  for (final chunk in chunks) {
    for (final block in RegExp(r'BT(.*?)ET', dotAll: true).allMatches(chunk)) {
      for (final str in RegExp(r'\(((?:\\.|[^\\()])*)\)')
          .allMatches(block.group(1)!)) {
        final value = _unescapePdf(str.group(1)!);
        if (value.isNotEmpty) words.add(value);
      }
    }
  }
  return words.join(' ').trim();
}

String _unescapePdf(String value) {
  final plain = value
      .replaceAllMapped(RegExp(r'\\([nrtbf()\\])'), (match) {
        return switch (match.group(1)!) {
          'n' => '\n',
          'r' => '\r',
          't' => '\t',
          'b' => '\b',
          'f' => '\f',
          _ => match.group(1)!,
        };
      })
      .trim();
  // Strings are read byte-wise; re-decode high bytes as UTF-8 before
  // collapsing whitespace, or a Vietnamese byte such as 0xA0 is lost.
  final decoded = _decodePdfBytes(plain);
  return decoded.replaceAll(RegExp(r'\s+'), ' ').trim();
}

String _decodePdfBytes(String value) {
  try {
    return utf8.decode(latin1.encode(value));
  } catch (_) {
    return value;
  }
}
