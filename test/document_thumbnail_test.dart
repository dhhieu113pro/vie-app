import 'dart:convert';
import 'dart:io';

import 'package:archive/archive.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vie_app/data/library.dart';
import 'package:vie_app/services/document_thumbnail.dart';
import 'package:vie_app/services/library_store.dart';

import 'support/fakes.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  for (final legacy in [false, true]) {
    test('reads an EPUB ${legacy ? '2' : '3'} package cover', () async {
      final archive = Archive();
      final cover = File('assets/brand/vie-logo.png').readAsBytesSync();
      void add(String name, List<int> bytes) =>
          archive.addFile(ArchiveFile(name, bytes.length, bytes));
      add(
        'META-INF/container.xml',
        utf8.encode(
          '<container><rootfiles><rootfile full-path="EPUB/book.opf"/></rootfiles></container>',
        ),
      );
      add(
        'EPUB/book.opf',
        utf8.encode(
          '<package><metadata>'
          '${legacy ? '<meta name="cover" content="art"/>' : ''}'
          '</metadata><manifest>'
          '<item id="art" media-type="image/png" href="art%20work.png"'
          '${legacy ? '' : ' properties="cover-image"'} />'
          '</manifest></package>',
        ),
      );
      add('EPUB/art work.png', cover);
      final bytes = Uint8List.fromList(ZipEncoder().encode(archive)!);
      final thumbnail = await readDocumentThumbnail('epub', '', bytes: bytes);
      expect(thumbnail, isNotNull);
      final header = ByteData.sublistView(thumbnail!);
      expect(header.getUint32(16), lessThanOrEqualTo(144));
      expect(header.getUint32(20), lessThanOrEqualTo(192));
    });
  }

  test('recovers existing PDF art and saves it with the document', () async {
    final storage = FakeLibraryStorage();
    final store = LibraryStore(storage);
    addTearDown(store.dispose);
    final book = await store.add(
      LibraryBook(
        id: 'pdf',
        title: 'Report',
        author: '',
        format: 'pdf',
        sourcePath: '/cached/report.pdf',
        text: 'Report',
        favorite: true,
        addedAt: DateTime(2026),
      ),
    );
    final image = File('assets/brand/vie-logo.png').readAsBytesSync();
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    const channel = MethodChannel('vie/document-thumbnail');
    messenger.setMockMethodCallHandler(channel, (call) async {
      expect(call.method, 'pdf');
      expect(call.arguments, book.sourcePath);
      return image;
    });
    addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
    await store.restoreThumbnails(readDocumentThumbnail);

    final reloaded = LibraryStore(storage);
    addTearDown(reloaded.dispose);
    await reloaded.load();
    expect(reloaded.books.single.thumbnail, image);
    expect(reloaded.books.single.favorite, isTrue);
  });

  test(
    'missing art falls back and invalid persisted art stays optional',
    () async {
      expect(await readDocumentThumbnail('epub', '/missing.epub'), isNull);
      expect(await readDocumentThumbnail('pdf', '/missing.pdf'), isNull);
      final book = LibraryBook.fromJson({
        'id': 'old',
        'title': 'Old document',
        'thumbnail': 'invalid!',
      });
      expect(book.thumbnail, isNull);
    },
  );
}
