import 'dart:convert';

import 'package:archive/archive.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vieneu_app/services/document_import.dart';

List<int> _epub(String html) {
  final archive = Archive();
  final bytes = utf8.encode(html);
  archive.addFile(ArchiveFile('OEBPS/ch1.xhtml', bytes.length, bytes));
  return ZipEncoder().encode(archive)!;
}

void main() {
  test('txt decodes UTF-8 Vietnamese', () {
    expect(
      extractText(filename: 'note.txt', bytes: utf8.encode('Xin chào Việt Nam')),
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

  test('corrupt epub yields no text', () {
    expect(extractText(filename: 'bad.epub', bytes: [1, 2, 3]), '');
  });

  test('uncompressed PDF content stream yields text', () {
    final pdf = utf8.encode(
      '1 0 obj\n<< /Length 24 >>\nstream\nBT (Hello) Tj ET\nendstream\nendobj',
    );
    expect(extractText(filename: 'a.pdf', bytes: pdf), 'Hello');
  });

  test('PDF with no text operators yields no text', () {
    final pdf = utf8.encode('1 0 obj\n<< /Type /Catalog >>\nendobj');
    expect(extractText(filename: 'a.pdf', bytes: pdf), '');
  });

  test('flate-compressed PDF stream yields text', () {
    final content = utf8.encode('BT (Chào bạn) Tj ET');
    final compressed = ZLibEncoder().encode(content);
    final pdf = <int>[...utf8.encode('1 0 obj\n<< /Filter /FlateDecode >>\nstream\n'), ...compressed,
      ...utf8.encode('\nendstream\nendobj')];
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
