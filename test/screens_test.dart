import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vie_app/data/library.dart';
import 'package:vie_app/services/library_store.dart';
import 'package:vie_app/screens/library_screen.dart';

import 'support/fakes.dart';

Widget _wrap(Widget child) => MaterialApp(
      theme: ThemeData(scaffoldBackgroundColor: const Color(0xFFF8F9FA)),
      home: Scaffold(body: child),
    );

void main() {
  testWidgets('library shows filters and books from the store', (tester) async {
    final store = LibraryStore(FakeLibraryStorage());
    await store.load();
    await store.add(LibraryBook(
      id: 'b1',
      title: 'Văn hóa Việt Nam',
      author: 'Tin Tức 24/11',
      format: 'epub',
      sourcePath: '/data/b1.epub',
      text: 'Nội dung dài',
      addedAt: DateTime(2026),
      favorite: true,
    ));
    await store.add(LibraryBook(
      id: 'b2',
      title: 'Chess Game-v4',
      author: 'Unknown author',
      format: 'pdf',
      sourcePath: '/data/b2.pdf',
      text: 'abc',
      addedAt: DateTime(2026),
    ));
    await tester.pumpWidget(_wrap(LibraryScreen(locale: const Locale('vi'), store: store)));
    expect(find.text('Mọi danh mục'), findsNothing);
    expect(find.text('Tất cả'), findsOneWidget);
    expect(find.text('Đang đọc'), findsOneWidget);
    expect(find.text('Yêu thích'), findsOneWidget);
    expect(find.text('Đã xong'), findsOneWidget);
    expect(find.text('Ngoại tuyến'), findsNothing);
    expect(find.text('Chung'), findsNothing);
    expect(find.byType(SliverGrid), findsNothing);
    expect(find.text('Tin Tức 24/11'), findsOneWidget);
    expect(find.text('Unknown author'), findsOneWidget);
    expect(find.text('Văn hóa Việt Nam'), findsOneWidget);
    expect(find.text('Chess Game-v4'), findsOneWidget);
    await tester.tap(find.byKey(const Key('library-layout')));
    await tester.pumpAndSettle();
    expect(find.byType(SliverGrid), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('library fits a 320px screen without overflow', (tester) async {
    tester.view.physicalSize = const Size(320, 640);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() => tester.view.resetPhysicalSize());
    final store = LibraryStore(FakeLibraryStorage());
    await store.load();
    await store.add(LibraryBook(
      id: 'b1',
      title: 'Văn hóa Việt Nam',
      author: 'Tin Tức 24/11',
      format: 'epub',
      sourcePath: '/data/b1.epub',
      text: 'Nội dung dài',
      addedAt: DateTime(2026),
    ));
    await tester.pumpWidget(_wrap(LibraryScreen(locale: const Locale('vi'), store: store)));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('library-card-b1')), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Library search lists matching documents', (tester) async {
    final store = LibraryStore(null);
    await store.add(LibraryBook(
      id: 'b1',
      title: 'Văn hóa Việt Nam',
      author: '',
      format: 'txt',
      sourcePath: '',
      text: 'Dệt thổ cẩm',
      category: 'Văn hóa',
      addedAt: DateTime(2026),
    ));
    await tester.pumpWidget(_wrap(LibraryScreen(
      locale: const Locale('vi'),
      store: store,
    )));
    await tester.enterText(find.byType(TextField), 'thổ cẩm');
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('Văn hóa Việt Nam'), findsOneWidget);
    await tester.enterText(find.byType(TextField), 'missing');
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('Văn hóa Việt Nam'), findsNothing);
  });
}
