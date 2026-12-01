import 'dart:convert';

import 'package:archive/archive.dart';
import 'package:file_picker/file_picker.dart';
import 'package:html/dom.dart' as html;
import 'package:html/parser.dart' as html;
import 'package:vie_app/data/library.dart';
import 'package:xml/xml.dart';

import 'document_thumbnail.dart';

Future<LibraryBook?> pickLibraryDocument() async {
  final files = await FilePicker.pickFiles(
    type: FileType.custom,
    allowedExtensions: ['pdf', 'epub', 'txt'],
  );
  final file = files.firstOrNull;
  final path = file?.path;
  if (file == null || path == null) return null;
  final bytes = await file.readAsBytes();
  final book = buildBook(
    filename: path.split(RegExp(r'[\\/]')).last,
    bytes: bytes,
    sourcePath: path,
  );
  final thumbnail = await readDocumentThumbnail(book.format, path, bytes: bytes);
  return thumbnail == null ? book : book.copyWith(thumbnail: thumbnail);
}

typedef _ImportedText = ({String text, List<DocumentPart> parts});
typedef _ImportPart = ({int number, String title, String text});

/// Returns empty text when the file cannot be read by the importer.
String extractText({required String filename, required List<int> bytes}) =>
    _extractDocument(filename, bytes).text;

_ImportedText _extractDocument(String filename, List<int> bytes) {
  final dot = filename.lastIndexOf('.');
  if (dot >= 0) {
    try {
      switch (filename.substring(dot + 1).toLowerCase()) {
        case 'txt':
          return (
            text: utf8.decode(bytes, allowMalformed: true).trim(),
            parts: const [],
          );
        case 'epub':
          return _joinParts(_epubParts(bytes));
        case 'pdf':
          return _pdfDocument(bytes);
      }
    } catch (_) {
      // The caller reports that the file has no extractable text.
    }
  }
  return (text: '', parts: const []);
}

_ImportedText _joinParts(Iterable<_ImportPart> input) {
  final text = StringBuffer();
  final parts = <DocumentPart>[];
  for (final part in input) {
    if (part.text.isEmpty) continue;
    if (text.isNotEmpty) text.write('\n\n');
    final start = text.length;
    text.write(part.text);
    parts.add((
      start: start,
      end: text.length,
      number: part.number,
      title: part.title,
    ));
  }
  return (text: text.toString(), parts: List.unmodifiable(parts));
}

LibraryBook buildBook({
  required String filename,
  required List<int> bytes,
  required String sourcePath,
}) {
  final (:text, :parts) = _extractDocument(filename, bytes);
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
    parts: parts,
    addedAt: DateTime.now(),
  );
}

Iterable<_ImportPart> _epubParts(List<int> bytes) sync* {
  final archive = ZipDecoder().decodeBytes(bytes);
  final files = {
    for (final file in archive.files)
      if (file.isFile) file.name: file,
  };
  String contents(ArchiveFile file) =>
      utf8.decode(file.content as List<int>, allowMalformed: true);
  final container = files['META-INF/container.xml'];
  Iterable<ArchiveFile> readingOrder = files.values.where(
    (file) => RegExp(r'\.x?html?$', caseSensitive: false).hasMatch(file.name),
  );
  if (container != null) {
    final rootfile = XmlDocument.parse(contents(container))
        .findAllElements('rootfile')
        .firstOrNull
        ?.getAttribute('full-path');
    final opf = files[rootfile];
    if (opf == null) return;
    final package = XmlDocument.parse(contents(opf));
    final items = {
      for (final item in package.findAllElements('item'))
        if (!(item.getAttribute('properties') ?? '')
            .split(RegExp(r'\s+'))
            .contains('nav'))
          item.getAttribute('id'): item.getAttribute('href'),
    };
    final base = Uri(path: opf.name);
    readingOrder = [
      for (final itemref in package.findAllElements('itemref'))
        if (itemref.getAttribute('linear') != 'no')
          if (items[itemref.getAttribute('idref')] case final href?)
            if (files[base.resolve(href).pathSegments.join('/')]
                case final file?)
              file,
    ];
  }

  final singleFile = readingOrder.length == 1;
  for (final (index, file) in readingOrder.indexed) {
    final document = html.parse(contents(file));
    final body = document.body!;
    for (final ignored in body.querySelectorAll(
      'script, style, nav, [hidden]',
    )) {
      ignored.remove();
    }
    final title =
        body.querySelector('h1, h2, h3, h4, h5, h6')?.text ??
        document.querySelector('title')?.text ??
        '';
    final buffer = StringBuffer();
    _writeHtmlText(body, buffer);
    final paragraphs = buffer
        .toString()
        .split('\n')
        .map((line) => line.replaceAll(RegExp(r'\s+'), ' ').trim())
        .where((line) => line.isNotEmpty)
        .toList();
    final label = title.replaceAll(RegExp(r'\s+'), ' ').trim();
    final chapters = singleFile ? _numberedChapterStarts(paragraphs) : <int>[];
    if (chapters.isEmpty) {
      yield (number: index + 1, title: label, text: paragraphs.join('\n\n'));
      continue;
    }

    final starts = [if (chapters.first > 0) 0, ...chapters, paragraphs.length];
    for (var part = 0; part < starts.length - 1; part++) {
      final start = starts[part];
      final labelForPart = start == 0 && chapters.first > 0
          ? (label.isEmpty ? 'Front matter' : label)
          : paragraphs[start];
      yield (
        number: part + 1,
        title: labelForPart,
        text: paragraphs.sublist(start, starts[part + 1]).join('\n\n'),
      );
    }
  }
}

final _numberedChapter = RegExp(r'^Chapter ([0-9]+)$', caseSensitive: false);

List<int> _numberedChapterStarts(List<String> paragraphs) {
  final starts = <int>[];
  for (final (index, paragraph) in paragraphs.indexed) {
    final match = _numberedChapter.firstMatch(paragraph);
    if (match == null) continue;
    // Consecutive labels without intervening prose commonly form a contents list.
    if (int.tryParse(match[1]!) != starts.length + 1 ||
        (starts.isNotEmpty && index == starts.last + 1)) {
      return const [];
    }
    starts.add(index);
  }
  if (starts.length < 2 || starts.last == paragraphs.length - 1) {
    return const [];
  }
  return starts;
}

void _writeHtmlText(html.Node node, StringBuffer buffer) {
  if (node is html.Text) {
    buffer.write(node.data.replaceAll(RegExp(r'\s+'), ' '));
    return;
  }
  final tag = node is html.Element ? node.localName : null;
  if (tag == 'br') {
    buffer.write(' ');
    return;
  }
  final block = const {
    'p',
    'div',
    'blockquote',
    'li',
    'section',
    'article',
    'pre',
    'h1',
    'h2',
    'h3',
    'h4',
    'h5',
    'h6',
  }.contains(tag);
  if (block) buffer.writeln();
  for (final child in node.nodes) {
    _writeHtmlText(child, buffer);
  }
  if (block) buffer.writeln();
}

final _pdfReference = RegExp(r'(\d+)\s+(\d+)\s+R\b');
final _pdfObject = RegExp(
  r'\b(\d+)\s+(\d+)\s+obj\b(.*?)\bendobj\b',
  dotAll: true,
);
final _pdfStream = RegExp(r'\bstream(?:\r\n|\n|\r)');
final _pdfContents = RegExp(r'/Contents\s*(\[[^\]]*\]|\d+\s+\d+\s+R\b)');
final _pdfKids = RegExp(r'/Kids\s*\[([^\]]*)\]');
final _pdfPage = RegExp(r'/Type\s*/Page\b');
final _pdfPages = RegExp(r'/Pages\s+(\d+)\s+(\d+)\s+R\b');

String _pdfObjectKey(Match match) => '${match[1]} ${match[2]}';

_ImportedText _pdfDocument(List<int> bytes) {
  final raw = String.fromCharCodes(bytes);
  final objects = {
    for (final object in _pdfObject.allMatches(raw))
      _pdfObjectKey(object): object[3]!,
  };
  final catalog = objects.values
      .where((value) => RegExp(r'/Type\s*/Catalog\b').hasMatch(value))
      .lastOrNull;
  final root = catalog == null ? null : _pdfPages.firstMatch(catalog);
  if (root != null) {
    final pending = [_pdfObjectKey(root)];
    final visited = <String>{};
    final parts = <_ImportPart>[];
    var page = 0;
    while (pending.isNotEmpty) {
      final key = pending.removeLast();
      if (!visited.add(key)) continue;
      final object = objects[key];
      if (object == null) continue;
      if (!_pdfPage.hasMatch(object)) {
        final children = _pdfKids.firstMatch(object);
        if (children != null) {
          pending.addAll(
            _pdfReference
                .allMatches(children[1]!)
                .map(_pdfObjectKey)
                .toList()
                .reversed,
          );
        }
        continue;
      }
      page++;
      final contents = _pdfContents.firstMatch(object)?[1] ?? '';
      final references = _pdfReference.allMatches(contents).map(_pdfObjectKey);
      final partsOfPage = <String>[];
      for (final reference in references) {
        final content = objects[reference]?.trimLeft() ?? '';
        if (content.startsWith('[')) {
          for (final stream in _pdfReference.allMatches(content)) {
            partsOfPage.add(
              _pdfStreamText(objects[_pdfObjectKey(stream)] ?? ''),
            );
          }
        } else {
          partsOfPage.add(_pdfStreamText(content));
        }
      }
      parts.add((
        number: page,
        title: '',
        text: partsOfPage.where((t) => t.isNotEmpty).join(' '),
      ));
    }
    if (page > 0) return _joinParts(parts);
  }

  // Retain text extraction for files whose page tree could not be decoded.
  final streams = objects.values
      .map(_pdfStreamText)
      .where((text) => text.isNotEmpty);
  final text = streams.join(' ');
  return (text: text.isNotEmpty ? text : _pdfContentText(raw), parts: const []);
}

String _pdfStreamText(String object) {
  final stream = _pdfStream.firstMatch(object);
  if (stream == null) return '';
  final end = object.lastIndexOf('endstream');
  if (end < stream.end) return '';
  final content = object.substring(stream.end, end);
  if (!object.substring(0, stream.start).contains('/FlateDecode')) {
    return _pdfContentText(content);
  }
  try {
    final decoded = ZLibDecoder().decodeBytes(content.codeUnits);
    return _pdfContentText(String.fromCharCodes(decoded));
  } catch (_) {
    return '';
  }
}

String _pdfContentText(String chunk) {
  final words = <String>[];
  for (final block in RegExp(
    r'\bBT\b(.*?)\bET\b',
    dotAll: true,
  ).allMatches(chunk)) {
    for (final str in RegExp(r'\(((?:\\.|[^\\()])*)\)').allMatches(block[1]!)) {
      final value = _unescapePdf(str[1]!);
      if (value.isNotEmpty) words.add(value);
    }
  }
  return words.join(' ');
}

String _unescapePdf(String value) {
  final plain = value.replaceAllMapped(RegExp(r'\\([nrtbf()\\])'), (match) {
    return switch (match.group(1)!) {
      'n' => '\n',
      'r' => '\r',
      't' => '\t',
      'b' => '\b',
      'f' => '\f',
      _ => match.group(1)!,
    };
  }).trim();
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
