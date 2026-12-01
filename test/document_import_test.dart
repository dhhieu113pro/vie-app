import 'dart:convert';

import 'package:archive/archive.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vie_app/data/library.dart';
import 'package:vie_app/services/document_import.dart';

List<int> _epub(String html, [Map<String, String> entries = const {}]) {
  final archive = Archive();
  for (final entry in {'OEBPS/ch1.xhtml': html, ...entries}.entries) {
    final bytes = utf8.encode(entry.value);
    archive.addFile(ArchiveFile(entry.key, bytes.length, bytes));
  }
  return ZipEncoder().encode(archive)!;
}

void main() {
  test('txt decodes UTF-8 Vietnamese', () {
    expect(
      extractText(
        filename: 'note.txt',
        bytes: utf8.encode('Xin chào Việt Nam'),
      ),
      'Xin chào Việt Nam',
    );
  });

  test('epub strips tags and decodes XML entities', () {
    final text = extractText(
      filename: 'book.epub',
      bytes: _epub('<html><body><p>Xin chào &amp; chúc mừng</p></body></html>'),
    );
    expect(text, contains('Xin chào & chúc mừng'));
    expect(text, isNot(contains('<p>')));
    expect(text, isNot(contains('&amp;')));
  });

  test(
    'EPUB follows the spine and preserves paragraphs and inline punctuation',
    () {
      final epub = _epub(
        '<head><title>Duplicate</title></head><body><h1>Chapter 2</h1>'
        '<p>First para<br/>wraps here.</p><p>It <em>works</em>.</p></body>',
        {
          'META-INF/container.xml':
              '<container><rootfiles><rootfile full-path="OEBPS/book.opf"/>'
              '</rootfiles></container>',
          'OEBPS/book.opf':
              '<package><manifest>'
              '<item id="two" href="ch1.xhtml"/>'
              '<item id="one" href="chapter%201.xhtml"/>'
              '<item id="nav" href="nav.xhtml" properties="nav"/>'
              '</manifest><spine><itemref idref="nav"/><itemref idref="one"/>'
              '<itemref idref="two"/></spine></package>',
          'OEBPS/chapter 1.xhtml':
              '<h1>Chapter 1</h1><p>Mr. Bennet arrived.</p>',
          'OEBPS/nav.xhtml': '<p>Contents</p>',
        },
      );
      final book = buildBook(
        filename: 'book.epub',
        bytes: epub,
        sourcePath: '',
      );
      expect(
        book.text,
        'Chapter 1\n\nMr. Bennet arrived.\n\nChapter 2\n\nFirst para wraps here.\n\nIt works.',
      );
      expect(book.parts.map((part) => part.title), ['Chapter 1', 'Chapter 2']);
      expect(
        book.text.substring(book.parts.last.start, book.parts.last.end),
        'Chapter 2\n\nFirst para wraps here.\n\nIt works.',
      );
      expect(LibraryBook.fromJson(book.toJson()).parts, book.parts);
      expect(book.copyWith(title: 'Renamed').parts, book.parts);
      expect(book.copyWith(text: 'Edited content').parts, isEmpty);
    },
  );

  test('EPUB finds numbered chapters inside one spine item', () {
    final book = buildBook(
      filename: 'book.epub',
      bytes: _epub(
        '<title>Example</title><p>Front matter</p>'
        '<p>Chapter 1</p><p>Mr. Bennet arrived.</p>'
        '<p>Chapter <em>2</em></p><p>It worked.</p>',
        {
          'META-INF/container.xml':
              '<container><rootfile full-path="OEBPS/book.opf"/></container>',
          'OEBPS/book.opf':
              '<package><manifest><item id="book" href="ch1.xhtml"/>'
              '</manifest><spine><itemref idref="book"/></spine></package>',
        },
      ),
      sourcePath: '',
    );
    expect(book.parts.map((part) => part.title), [
      'Example',
      'Chapter 1',
      'Chapter 2',
    ]);
    expect(
      book.text,
      'Front matter\n\nChapter 1\n\nMr. Bennet arrived.\n\nChapter 2\n\nIt worked.',
    );
    final chapterOne = book.parts[1];
    expect(
      book.text.substring(chapterOne.start, chapterOne.end),
      'Chapter 1\n\nMr. Bennet arrived.',
    );
  });

  test('EPUB keeps a list of adjacent chapter labels together', () {
    final book = buildBook(
      filename: 'book.epub',
      bytes: _epub(
        '<p>Contents</p><p>Chapter 1</p><p>Chapter 2</p><p>About this book.</p>',
      ),
      sourcePath: '',
    );
    expect(book.parts, hasLength(1));
  });

  test('corrupt epub yields no text', () {
    expect(extractText(filename: 'bad.epub', bytes: [1, 2, 3]), '');
  });

  test('uncompressed PDF content stream yields text', () {
    final pdf = utf8.encode(
      '1 0 obj\n<< /Length 24 >>\nstream\nBT (Hello) Tj ET\nendstream\nendobj',
    );
    expect(extractText(filename: 'a.pdf', bytes: pdf), 'Hello');
  });

  test('PDF follows the page tree and keeps each page together', () {
    final data = utf8.encode(
      '%PDF-1.4\n'
      '1 0 obj << /Type /Catalog /Pages 2 0 R >> endobj\n'
      '2 0 obj << /Type /Pages /Kids [4 0 R 3 0 R 5 0 R] /Count 3 >> endobj\n'
      '3 0 obj << /Type /Page /Parent 2 0 R >> endobj\n'
      '4 0 obj << /Type /Page /Parent 2 0 R /Contents [9 0 R 7 0 R] >> endobj\n'
      '5 0 obj << /Type /Page /Parent 2 0 R /Contents 8 0 R >> endobj\n'
      '7 0 obj << >> stream\nBT (first.) Tj ET\nendstream\nendobj\n'
      '8 0 obj << >> stream\nBT (Page three.) Tj ET\nendstream\nendobj\n'
      '9 0 obj << >> stream\nBT (Page one comes) Tj ET\nendstream\nendobj\n',
    );
    final book = buildBook(filename: 'a.pdf', bytes: data, sourcePath: '');
    expect(book.text, 'Page one comes first.\n\nPage three.');
    expect(book.parts.map((part) => part.number), [1, 3]);
  });

  test('PDF with no text operators yields no text', () {
    final pdf = utf8.encode('1 0 obj\n<< /Type /Catalog >>\nendobj');
    expect(extractText(filename: 'a.pdf', bytes: pdf), '');
  });

  test('flate-compressed PDF stream yields text', () {
    final content = utf8.encode('BT (Chào bạn) Tj ET');
    final compressed = ZLibEncoder().encode(content);
    final pdf = <int>[
      ...utf8.encode('1 0 obj\n<< /Filter /FlateDecode >>\nstream\n'),
      ...compressed,
      ...utf8.encode('\nendstream\nendobj'),
    ];
    expect(extractText(filename: 'a.pdf', bytes: pdf), 'Chào bạn');
  });

  test('unsupported extension yields no text', () {
    expect(extractText(filename: 'a.docx', bytes: utf8.encode('x')), '');
  });

  test('buildBook names the document from its filename', () {
    final book = buildBook(
      filename: 'ghi chú.txt',
      bytes: utf8.encode('Nội dung'),
      sourcePath: '/data/ghi chú.txt',
    );
    expect(book.title, 'ghi chú');
    expect(book.format, 'txt');
    expect(book.text, 'Nội dung');
    expect(book.id, isNotEmpty);
  });

  test('buildBook rejects a file with no text', () {
    expect(
      () => buildBook(
        filename: 'scan.pdf',
        bytes: utf8.encode('1 0 obj << >> endobj'),
        sourcePath: '/data/scan.pdf',
      ),
      throwsA(isA<ArgumentError>()),
    );
  });
}
