import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vieneu_app/data/library.dart';
import 'package:vieneu_app/data/sample.dart';
import 'package:vieneu_app/services/library_store.dart';
import 'package:vieneu_app/screens/history_screen.dart';
import 'package:vieneu_app/screens/library_screen.dart';
import 'package:vieneu_app/services/playback.dart';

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
    expect(find.text('Mọi danh mục'), findsOneWidget);
    expect(find.text('Đọc dở'), findsNothing);
    expect(find.text('Yêu thích'), findsOneWidget);
    expect(find.text('Hoàn thành'), findsNothing);
    expect(find.text('Ngoại tuyến'), findsNothing);
    expect(find.text('Chung'), findsOneWidget);
    expect(find.byType(SliverGrid), findsOneWidget);
    expect(find.text('Văn hóa Việt Nam'), findsOneWidget);
    expect(find.text('Chess Game-v4'), findsOneWidget);
    await tester.tap(find.byKey(const Key('library-layout')));
    await tester.pumpAndSettle();
    expect(find.text('Tin Tức 24/11'), findsOneWidget);
    expect(find.text('Unknown author'), findsOneWidget);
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

  testWidgets('history restores text, can replay older audio and can clear entries',
      (tester) async {
    final store = FakeHistoryStore([
      HistoryItem(
        id: 'h1',
        text: 'Bài đọc thật một',
        timestamp: 1700000000000,
        audioUrl: '/api/history/h1/audio',
        duration: 5,
      ),
      HistoryItem(
        id: 'h2',
        text: 'Bài đọc thật hai',
        timestamp: 1700000001000,
        audioUrl: '/api/history/h2/audio',
        duration: 6,
      ),
    ]);
    final audio = FakeAudioSink();
    final playback = PlaybackController(
      synthesis: FakeSynthesisClient(),
      audio: audio,
      history: store,
      actions: FakeAudioActions(),
    );
    await tester.pumpWidget(_wrap(HistoryScreen(
      locale: const Locale('en'),
      playback: playback,
    )));
    await tester.pumpAndSettle();

    expect(find.text('Reading history'), findsOneWidget);
    expect(find.byKey(const Key('history-done')), findsOneWidget);
    expect(find.byKey(const Key('history-clear')), findsOneWidget);
    expect(find.textContaining('Bài đọc thật một'), findsOneWidget);
    expect(find.textContaining('Bài đọc thật hai'), findsOneWidget);
    expect(find.textContaining(SampleData.history.first.excerpt.substring(0, 20)),
        findsNothing);

    await tester.tap(find.byKey(const Key('history-entry-h1')));
    await tester.pumpAndSettle();
    expect(playback.text, 'Bài đọc thật một');
    expect(audio.played, isEmpty);

    await tester.tap(find.byKey(const Key('history-replay-h1')));
    await tester.pumpAndSettle();
    expect(audio.played, ['/tmp/history.wav']);

    await tester.tap(find.byKey(const Key('history-clear')));
    await tester.pumpAndSettle();
    expect(store.clearCalls, 1);
    expect(find.textContaining('Bài đọc thật một'), findsNothing);
  });

  testWidgets('Search lists matching documents and offers history', (tester) async {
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
      onOpenHistory: () {},
    )));
    expect(find.byKey(const Key('history-open')), findsOneWidget);
    await tester.enterText(find.byType(TextField), 'thổ cẩm');
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('Văn hóa Việt Nam'), findsOneWidget);
    await tester.enterText(find.byType(TextField), 'missing');
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('Văn hóa Việt Nam'), findsNothing);
  });
}
