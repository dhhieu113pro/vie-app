import 'dart:convert';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:vie_app/app.dart';
import 'package:vie_app/data/library.dart';
import 'package:vie_app/l10n/strings.dart';
import 'package:vie_app/screens/library_screen.dart';
import 'package:vie_app/screens/reader_screen.dart';
import 'package:vie_app/services/library_store.dart';

import 'support/fakes.dart';

Widget _wrap(LibraryScreen screen) => MaterialApp(
      theme: ThemeData(scaffoldBackgroundColor: const Color(0xFFF8F9FA)),
      home: Scaffold(body: screen),
    );

LibraryBook _book(String id, String title, {String format = 'txt'}) =>
    LibraryBook(
      id: id,
      title: title,
      author: 'Tác giả $id',
      format: format,
      sourcePath: '/data/$id.${format.toLowerCase()}',
      text: 'Nội dung $id',
      addedAt: DateTime(2026),
    );

Future<LibraryStore> _storeWith(List<LibraryBook> books) async {
  final store = LibraryStore(FakeLibraryStorage());
  await store.load();
  for (final book in books) {
    await store.add(book);
  }
  return store;
}

void main() {
  testWidgets('cards come from the store, not sample data', (tester) async {
    final store = await _storeWith([_book('b1', 'Sách của tôi')]);
    await tester.pumpWidget(_wrap(LibraryScreen(locale: const Locale('vi'), store: store)));
    expect(find.text('Sách của tôi'), findsOneWidget);
    expect(find.text('Chess Game-v4'), findsNothing);
  });

  testWidgets('document placeholders show format icons in both library layouts', (
    tester,
  ) async {
    final store = await _storeWith([
      _book('pdf', 'Report', format: 'PDF'),
      _book('txt', 'Notes'),
      _book('epub', 'Novel', format: 'epub'),
    ]);
    await tester.pumpWidget(
      _wrap(LibraryScreen(locale: const Locale('en'), store: store)),
    );

    void expectFormats() {
      expect(find.byKey(const Key('document-thumbnail-placeholder')), findsNWidgets(3));
      expect(find.byTooltip('PDF'), findsOneWidget);
      expect(find.byTooltip('TXT'), findsOneWidget);
      expect(find.byTooltip('EPUB'), findsOneWidget);
      expect(find.byIcon(Icons.picture_as_pdf_outlined), findsOneWidget);
      expect(find.byIcon(Icons.text_snippet_outlined), findsOneWidget);
      expect(find.byIcon(Icons.menu_book_outlined), findsOneWidget);
    }

    expectFormats();
    await tester.tap(find.byKey(const Key('library-layout')));
    await tester.pumpAndSettle();
    expectFormats();
  });

  testWidgets('search waits for the final keystroke and clears immediately', (
    tester,
  ) async {
    final store = await _storeWith([
      _book('b1', 'Sách của tôi'),
      _book('b2', 'Khác'),
    ]);
    await tester.pumpWidget(
      _wrap(LibraryScreen(locale: const Locale('vi'), store: store)),
    );
    final search = find.byType(TextField);
    final other = find.byKey(const Key('library-card-b2'));
    final book = find.byKey(const Key('library-card-b1'));

    await tester.enterText(search, 'Sách');
    await tester.pump(const Duration(milliseconds: 200));
    expect(other, findsOneWidget);

    await tester.enterText(search, 'Khác');
    await tester.pump(const Duration(milliseconds: 299));
    expect(book, findsOneWidget);
    expect(other, findsOneWidget);
    await tester.pump(const Duration(milliseconds: 1));
    expect(book, findsNothing);
    expect(other, findsOneWidget);

    await tester.tap(find.byKey(const Key('library-clear-search')));
    await tester.pump();
    expect(book, findsOneWidget);

    await tester.enterText(search, 'Khác');
    await tester.testTextInput.receiveAction(TextInputAction.search);
    await tester.pump();
    expect(book, findsNothing);
    expect(other, findsOneWidget);
  });

  testWidgets('category, Favorites and search can apply together', (
    tester,
  ) async {
    final store = await _storeWith([
      _book(
        'example-favorite',
        'First example',
      ).copyWith(category: 'Example', favorite: true),
      _book('example-other', 'Second example').copyWith(category: 'Example'),
      _book('general-favorite', 'A saved note').copyWith(favorite: true),
    ]);
    await tester.pumpWidget(
      _wrap(LibraryScreen(locale: const Locale('en'), store: store)),
    );
    final category = find.byKey(const Key('library-category-filter'));
    final favorites = find.byKey(const Key('library-favorites-filter'));
    Finder card(String id) => find.byKey(Key('library-card-$id'));

    await tester.tap(category);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('library-category-option-Example')));
    await tester.pumpAndSettle();
    expect(card('example-favorite'), findsOneWidget);
    expect(card('example-other'), findsOneWidget);
    expect(card('general-favorite'), findsNothing);

    await tester.tap(favorites);
    await tester.pumpAndSettle();
    expect(card('example-favorite'), findsOneWidget);
    expect(card('example-other'), findsNothing);
    expect(card('general-favorite'), findsNothing);

    await tester.enterText(find.byType(TextField), 'saved');
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.byKey(const Key('library-empty')), findsOneWidget);

    await tester.tap(category);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('library-category-all')));
    await tester.pumpAndSettle();
    expect(card('general-favorite'), findsOneWidget);
    expect(card('example-favorite'), findsNothing);

    await store.toggleFavorite('general-favorite');
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('library-empty')), findsOneWidget);
  });

  testWidgets('add menu imports and opens a picked file', (tester) async {
    final store = await _storeWith([]);
    await _importFromAddMenu(
      tester,
      store,
      file: _TestDocument('note.txt', 'Nội dung nhập vào'),
    );
    expect(store.books.single.title, 'note');
    expect(store.books.single.text, 'Nội dung nhập vào');
    expect(find.byType(ReaderScreen), findsOneWidget);
  });

  testWidgets('cancelling the picker leaves the store unchanged', (tester) async {
    final store = await _storeWith([_book('b1', 'Có sẵn')]);
    await _importFromAddMenu(tester, store);
    expect(store.books.length, 1);
    expect(find.byType(SnackBar), findsNothing);
  });

  testWidgets('a file with no text shows the no-text message', (tester) async {
    final store = await _storeWith([]);
    await _importFromAddMenu(
      tester,
      store,
      file: _TestDocument('scan.pdf', '1 0 obj << /Type /Catalog >> endobj'),
    );
    expect(store.books, isEmpty);
    expect(find.text(AppStrings(const Locale('vi')).libraryNoText), findsOneWidget);
  });

  testWidgets('tapping a card opens the document', (tester) async {
    final store = await _storeWith([_book('b1', 'Sách của tôi')]);
    LibraryBook? opened;
    await tester.pumpWidget(_wrap(LibraryScreen(
      locale: const Locale('vi'),
      store: store,
      onOpenDocument: (book) => opened = book,
    )));
    await tester.tap(find.byKey(const Key('library-card-b1')));
    await tester.pumpAndSettle();
    expect(opened?.id, 'b1');
  });

  testWidgets('favorite and delete update the store', (tester) async {
    final store = await _storeWith([_book('b1', 'Sách của tôi')]);
    await tester.pumpWidget(_wrap(LibraryScreen(locale: const Locale('vi'), store: store)));
    await tester.tap(find.byKey(const Key('library-actions-b1')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('library-favorite-b1')));
    await tester.pumpAndSettle();
    expect(store.books.single.favorite, isTrue);
    await tester.tap(find.byKey(const Key('library-actions-b1')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('library-delete-b1')));
    await tester.pumpAndSettle();
    expect(store.books, isEmpty);
    expect(find.byKey(const Key('library-empty')), findsOneWidget);
  });
}


Future<void> _importFromAddMenu(
  WidgetTester tester,
  LibraryStore store, {
  PlatformFile? file,
}) async {
  final original = FilePickerPlatform.instance;
  final picker = _TestDocumentPicker(file);
  FilePickerPlatform.instance = picker;
  addTearDown(() => FilePickerPlatform.instance = original);
  await tester.pumpWidget(App(libraryStore: store));
  await tester.tap(find.byKey(const Key('nav-add-document')));
  await tester.pumpAndSettle();
  await tester.tap(find.byKey(const Key('add-import-file')));
  await tester.pumpAndSettle();
  expect(picker.requests, 1);
}

class _TestDocumentPicker extends FilePickerPlatform {
  _TestDocumentPicker(this.file);

  final PlatformFile? file;
  int requests = 0;

  @override
  Future<List<PlatformFile>> pickFiles({
    String? dialogTitle,
    String? initialDirectory,
    FileType type = FileType.any,
    List<String>? allowedExtensions,
    Function(FilePickerStatus)? onFileLoading,
    int compressionQuality = 0,
    AndroidOptions androidOptions = const AndroidOptions(),
    DarwinOptions darwinOptions = const DarwinOptions(),
    WindowsOptions windowsOptions = const WindowsOptions(),
    LinuxOptions linuxOptions = const LinuxOptions(),
    WebOptions webOptions = const WebOptions(),
  }) async {
    expect(type, FileType.custom);
    expect(allowedExtensions, ['pdf', 'epub', 'txt']);
    requests++;
    return [?file];
  }
}

final class _TestDocument extends PlatformFile {
  _TestDocument(this.name, this.text);

  @override
  final String name;
  final String text;

  @override
  Uri get uri => Uri.file('/tmp/$name');

  @override
  Future<Uint8List> readAsBytes() async => utf8.encode(text);

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}
