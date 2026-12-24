import 'dart:async';
import 'dart:convert';

import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:vie_app/data/library.dart';
import 'package:vie_app/data/reader_examples.dart';
import 'package:vie_app/l10n/strings.dart';
import 'package:vie_app/services/library_store.dart';
import 'package:vie_app/services/playback.dart';

import 'support/fakes.dart';

LibraryBook book(
  String id, {
  String title = 'Bài đọc',
  String author = 'Tác giả',
  bool favorite = false,
}) => LibraryBook(
  id: id,
  title: title,
  author: author,
  format: 'txt',
  sourcePath: '/tmp/$id.txt',
  text: 'Nội dung $id',
  addedAt: DateTime(2026, 11, 25),
  favorite: favorite,
);

void main() {
  test('automatic titles share a durable sequence across locales', () async {
    final storage = FakeLibraryStorage()
      ..value = jsonEncode([book('old', title: 'Document 3').toJson()]);
    final store = LibraryStore(storage);
    final english = AppStrings(const Locale('en'));
    final vietnamese = AppStrings(const Locale('vi'));
    final added = await Future.wait([
      store.add(book(''), automaticTitle: english.numberedDocumentTitle),
      store.add(book(''), automaticTitle: vietnamese.numberedDocumentTitle),
    ]);
    expect(added.map((entry) => entry.title), ['Document 4', 'Tài liệu 5']);
    await store.remove(added.last.id);

    final reopened = LibraryStore(storage);
    final next = await reopened.add(
      book(''),
      automaticTitle: english.numberedDocumentTitle,
    );
    expect(next.title, 'Document 6');
  });

  test('reading progress survives a restart without rewriting books', () async {
    final storage = FakeLibraryStorage();
    final store = LibraryStore(storage);
    await store.add(book('first'));
    await store.add(book('second'));
    final writes = storage.writes;
    await store.setProgress('first', 0.25);
    await store.setProgress('second', 0.5);
    await store.setProgress('missing', 0.5);
    expect(storage.writes, writes);
    expect(store.continueReading?.id, 'second');

    final reopened = LibraryStore(storage);
    await reopened.load();
    expect(reopened.books.map((entry) => entry.progress), [0.25, 0.5]);
    expect(reopened.continueReading?.id, 'second');
    await reopened.setProgress('second', 1);
    expect(reopened.continueReading?.id, 'first');
    expect(reopened.filter(3).single.id, 'second');
  });

  test('a damaged progress file does not hide the library', () async {
    final storage = FakeLibraryStorage()
      ..value = jsonEncode([book('kept').toJson()])
      ..progress = '{broken';
    final store = LibraryStore(storage);
    await store.load();
    expect(store.books.single.id, 'kept');
  });

  test(
    'first import waits for stored books before writing the library',
    () async {
      final storage = _PendingLibraryStorage();
      final store = LibraryStore(storage);

      final loading = store.load();
      final importing = store.add(book('new'));
      storage.pending.complete(jsonEncode([book('existing').toJson()]));
      await loading;
      await importing;

      expect(storage.reads, 1);
      expect(store.books.map((entry) => entry.id), ['existing', 'new']);
    },
  );
  test(
    'legacy documents and examples are added once, preserving imports',
    () async {
      final storage = FakeLibraryStorage()
        ..value = jsonEncode([book('existing').toJson()]);
      var initialLoads = 0;
      Future<List<LibraryBook>> initialDocuments() async {
        initialLoads++;
        return [
          book(
            'duplicate',
            title: 'Bài đọc',
          ).copyWith(text: 'Nội dung existing'),
          book('example-0', title: 'Example'),
          book('legacy', title: 'Old draft'),
        ];
      }

      final store = LibraryStore(storage, initialDocuments: initialDocuments);
      await store.load();
      expect(store.books.map((book) => book.id), [
        'existing',
        'example-0',
        'legacy',
      ]);
      await store.edit('legacy', (book) => book.copyWith(category: 'News'));
      await store.remove('example-0');

      final reopened = LibraryStore(
        storage,
        initialDocuments: initialDocuments,
      );
      await reopened.load();
      expect(initialLoads, 1);
      expect(reopened.books.map((book) => book.id), ['existing', 'legacy']);
      expect(reopened.search('news').single.id, 'legacy');
    },
  );

  test('updates the branding of unedited stock examples on upgrade', () async {
    final date = DateTime(2026, 11, 28);
    final stock = welcomeExampleDocument(ReaderEngine.vieneu, date)!;
    final supertonic = welcomeExampleDocument(ReaderEngine.supertonic, date)!;
    final edited = welcomeExampleDocument(
      ReaderEngine.kokoro,
      date,
    )!.copyWith(text: 'My own text about vTTS');
    final storage = FakeLibraryStorage()
      ..value = jsonEncode({
        'documents': [
          stock
              .copyWith(title: 'Chào mừng đến với vTTS', favorite: true)
              .toJson(),
          supertonic
              .copyWith(text: supertonic.text.replaceFirst('Vie', 'Huhi'))
              .toJson(),
          edited.toJson(),
        ],
        'seededExamples': [stock.id, supertonic.id, edited.id],
      });

    final store = LibraryStore(storage);
    await store.load();

    expect(store.books.first.title, 'Chào mừng đến với Vie');
    expect(store.books.first.addedAt, date);
    expect(store.books.first.favorite, isTrue);
    expect(store.books[1].text, supertonic.text);
    expect(store.books.last.text, edited.text);
    expect(storage.value, contains('Chào mừng đến với Vie'));
  });

  test('LibraryBook JSON round-trip preserves all fields', () {
    final b = book(
      'a',
      title: 'Ngọc Huyền',
      favorite: true,
    ).copyWith(updatedAt: DateTime(2026, 11, 26));
    final copy = LibraryBook.fromJson(b.toJson());
    expect(copy.id, 'a');
    expect(copy.title, 'Ngọc Huyền');
    expect(copy.author, 'Tác giả');
    expect(copy.format, 'txt');
    expect(copy.sourcePath, '/tmp/a.txt');
    expect(copy.text, 'Nội dung a');
    expect(copy.addedAt, b.addedAt);
    expect(copy.updatedAt, b.updatedAt);
    expect(copy.favorite, isTrue);
    expect(copy.progress, 0.0);
  });

  test('legacy documents use their recorded activity or creation date', () {
    final original = book('a');
    final json = original.toJson()..remove('updatedAt');
    expect(LibraryBook.fromJson(json).updatedAt, original.addedAt);

    final legacyDate = DateTime(2026, 11, 26);
    json['lastUsedAt'] = legacyDate.toIso8601String();
    expect(LibraryBook.fromJson(json).updatedAt, legacyDate);
  });

  test('load with malformed JSON starts empty', () async {
    final storage = FakeLibraryStorage()..value = '{not json';
    final store = LibraryStore(storage);
    await store.load();
    expect(store.books, isEmpty);
  });

  test('add assigns unique ids and persists', () async {
    final storage = FakeLibraryStorage();
    final store = LibraryStore(storage);
    await store.load();
    final a = await store.add(book(''));
    final b = await store.add(book(''));
    expect(a.id, isNotEmpty);
    expect(a.id, isNot(b.id));
    expect(storage.value, contains(a.id));
    expect(store.books.length, 2);
  });

  test('toggleFavorite and remove mutate and persist', () async {
    final storage = FakeLibraryStorage();
    final store = LibraryStore(storage);
    await store.load();
    final added = await store.add(book('x'));
    await store.toggleFavorite(added.id);
    expect(store.books.single.favorite, isTrue);
    expect(storage.value, contains('"favorite":true'));
    await store.remove(added.id);
    expect(store.books, isEmpty);
    expect(storage.value, isNot(contains(added.id)));
  });

  test('search matches title or author case-insensitively', () async {
    final storage = FakeLibraryStorage();
    final store = LibraryStore(storage);
    await store.load();
    await store.add(book('1', title: 'Ngọc Huyền'));
    await store.add(book('2', title: 'Khác', author: 'NGỌC'));
    await store.add(book('3', title: 'Khác', author: 'Khác'));
    expect(store.search('ngọc').length, 2);
    expect(store.search('NGỌC').length, 2);
  });

  test('filter 2 returns only favorites', () async {
    final storage = FakeLibraryStorage();
    final store = LibraryStore(storage);
    await store.load();
    await store.add(book('1', favorite: true));
    await store.add(book('2'));
    expect(store.filter(2).map((b) => b.id), ['1']);
    expect(store.filter(0).length, 2);
  });
}

class _PendingLibraryStorage extends FakeLibraryStorage {
  final pending = Completer<String?>();
  int reads = 0;

  @override
  Future<String?> read() {
    reads++;
    return pending.future;
  }
}
