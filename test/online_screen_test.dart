import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_cache_manager/flutter_cache_manager.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart';
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:vie_app/data/library.dart';
import 'package:vie_app/screens/online_screen.dart';
import 'package:vie_app/services/library_store.dart';
import 'package:vie_app/services/online_audio_player.dart';
import 'package:vie_app/services/online_catalog.dart';
import 'package:vie_app/theme/app_theme.dart';

import 'support/fakes.dart';

class FakeBackend implements OnlineAudioBackend {
  final played = <List<String>>[];
  final firstPlayback = Completer<void>();
  final _index = StreamController<int>.broadcast();

  @override
  Future<void> playUrls(List<String> urls, {int startIndex = 0}) async {
    played.add(List.of(urls));
    if (!firstPlayback.isCompleted) firstPlayback.complete();
  }

  @override
  Future<void> pause() async {}

  @override
  Future<void> resume() async {}

  @override
  Future<void> stop() async {}

  @override
  Stream<int> get sectionIndex => _index.stream;

  @override
  void dispose() => _index.close();
}

const catalogBody = '''
{"version":1,"documents":[
 {"id":"one","title":"Truyện một","author":"Tác giả A","date":"21/11/2026",
  "cover":"","source":"","sections":[
   {"image":"","sentences":[
    {"text":"Câu thứ nhất.","audio":"https://termux.io.vn/assets/audio/one/000.mp3"},
    {"text":"Câu thứ hai.","audio":"https://termux.io.vn/assets/audio/one/001.mp3"}]}]},
 {"id":"two","title":"Truyện hai","author":"","date":"","cover":"","source":"",
  "sections":[{"image":"","sentences":[
   {"text":"Không có audio.","audio":""}]}]}
]}
''';

const jsonHeaders = {'content-type': 'application/json; charset=utf-8'};

const coverUrl = 'https://termux.io.vn/assets/img/one/2.webp';
const coverBody = '''
{"version":1,"documents":[{"id":"one","title":"Truyện một","author":"","date":"",
 "cover":"$coverUrl","source":"","sections":[{"image":"$coverUrl","sentences":[
 {"text":"Câu.","audio":"https://termux.io.vn/assets/audio/one/000.mp3"}]}]}]}
''';

OnlineCatalogClient client(String body, {int status = 200}) => OnlineCatalogClient(
      client: MockClient((request) async {
        if (request.url.path.endsWith('.mp3')) {
          return Response.bytes(utf8.encode('mp3'), 200);
        }
        return Response(body, status, headers: jsonHeaders);
      }),
    );

Widget wrap(Widget child) =>
    MaterialApp(theme: AppTheme.dark(), home: Scaffold(body: child));

Future<LibraryStore> emptyStore() async {
  final store = LibraryStore(FakeLibraryStorage());
  await store.load();
  return store;
}

/// Records additions synchronously so widget tests need not drive the
/// library store's queued-write future chain from inside a tap handler.
class RecordingStore extends LibraryStore {
  RecordingStore() : super(FakeLibraryStorage());

  final added = <LibraryBook>[];

  @override
  List<LibraryBook> get books => added;

  @override
  Future<LibraryBook> add(
    LibraryBook book, {
    String Function(int)? automaticTitle,
  }) async {
    added.add(book);
    return book;
  }
}

void main() {
  late Directory dir;
  late FakeBackend backend;
  late OnlineAudioPlayer player;

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('online-screen-');
    backend = FakeBackend();
    player = OnlineAudioPlayer(backend: backend);
  });

  tearDown(() async {
    player.dispose();
    if (await dir.exists()) dir.deleteSync(recursive: true);
  });

  testWidgets('opens a catalog post with section chips in the app theme',
      (tester) async {
    final store = await emptyStore();
    await tester.pumpWidget(wrap(OnlineScreen(
      locale: const Locale('en'),
      client: client(catalogBody),
      store: store,
      player: player,
      downloadDir: dir,
    )));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('online-card-one')), findsOneWidget);
    expect(find.byKey(const Key('online-card-two')), findsOneWidget);
    expect(find.text('Truyện một'), findsOneWidget);

    await tester.tap(find.byKey(const Key('online-card-one')));
    await tester.pumpAndSettle();
    expect(find.text('Câu thứ nhất.'), findsOneWidget);
    expect(find.text('Câu thứ hai.'), findsOneWidget);
    expect(find.byType(ActionChip), findsOneWidget);
    expect(tester.takeException(), isNull);
    expect(find.byKey(const Key('online-play')), findsOneWidget);
  });

  testWidgets('uses the same image cache for the card and post cover', (
    tester,
  ) async {
    final store = await emptyStore();
    final cache = _RecordingImageCache();
    await tester.pumpWidget(wrap(OnlineScreen(
      locale: const Locale('en'),
      client: client(coverBody),
      store: store,
      player: player,
      downloadDir: dir,
      imageCache: cache,
    )));
    await tester.pumpAndSettle();
    expect(cache.requests, [coverUrl]);
    await tester.tap(find.byKey(const Key('online-card-one')));
    await tester.pumpAndSettle();
    expect(cache.requests, [coverUrl, coverUrl]);
  });

  testWidgets('uses a grid by default and can switch to the list', (tester) async {
    tester.view.physicalSize = const Size(320, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final store = await emptyStore();
    await tester.pumpWidget(wrap(OnlineScreen(
      locale: const Locale('en'),
      client: client(catalogBody.replaceFirst(
        'Truyện một',
        'Một tiêu đề dài cho bài đăng trên màn hình hẹp',
      )),
      store: store,
      player: player,
      downloadDir: dir,
    )));
    await tester.pumpAndSettle();
    expect(find.byType(GridView), findsOneWidget);
    expect(find.byTooltip('List view'), findsOneWidget);
    expect(find.byKey(const Key('online-card-one')), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.tap(find.byKey(const Key('online-layout-toggle')));
    await tester.pumpAndSettle();
    expect(find.byType(ListView), findsOneWidget);
    expect(find.byKey(const Key('online-card-one')), findsOneWidget);
  });

  testWidgets('shows an error and retries successfully', (tester) async {
    final store = await emptyStore();
    var attempt = 0;
    final catalogClient = OnlineCatalogClient(
      client: MockClient((_) async {
        attempt++;
        return attempt == 1
            ? Response('fail', 500, headers: jsonHeaders)
            : Response(catalogBody, 200, headers: jsonHeaders);
      }),
    );
    await tester.pumpWidget(wrap(OnlineScreen(
      locale: const Locale('en'),
      client: catalogClient,
      store: store,
      player: player,
      downloadDir: dir,
    )));
    await tester.pumpAndSettle();
    expect(find.text('Failed to load online documents'), findsOneWidget);
    await tester.tap(find.byKey(const Key('online-retry')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('online-card-one')), findsOneWidget);
  });

  testWidgets('plays streamed URLs for a document that is not downloaded',
      (tester) async {
    final store = await emptyStore();
    await tester.pumpWidget(wrap(OnlineScreen(
      locale: const Locale('en'),
      client: client(catalogBody),
      store: store,
      player: player,
      downloadDir: dir,
    )));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('online-card-one')));
    await tester.pumpAndSettle();
    await tester.runAsync(() async {
      await tester.tap(find.byKey(const Key('online-play')));
      await backend.firstPlayback.future.timeout(const Duration(seconds: 10));
    });
    await tester.pumpAndSettle();
    expect(backend.played.single, [
      'https://termux.io.vn/assets/audio/one/000.mp3',
      'https://termux.io.vn/assets/audio/one/001.mp3',
    ]);
  });

  testWidgets('download saves mp3s, imports the text, then plays local files',
      (tester) async {
    final store = RecordingStore();
    late final Completer<String> downloadMessage;
    await tester.pumpWidget(wrap(OnlineScreen(
      locale: const Locale('en'),
      client: client(catalogBody),
      store: store,
      player: player,
      downloadDir: dir,
      onMessage: (message) => downloadMessage.complete(message),
    )));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('online-card-one')));
    await tester.pumpAndSettle();
    await tester.runAsync(() async {
      downloadMessage = Completer<String>();
      await tester.tap(find.byKey(const Key('online-download')));
      expect(
        await downloadMessage.future.timeout(const Duration(seconds: 10)),
        'Truyện một · Downloaded',
      );
    });
    await tester.pumpAndSettle();
    expect(File('${dir.path}/online_audio/one/000.mp3').readAsStringSync(),
        'mp3');
    expect(store.added.length, 1);
    expect(store.added.single.text, 'Câu thứ nhất.\n\nCâu thứ hai.');
    expect(find.text('Downloaded'), findsWidgets);

    await tester.runAsync(() async {
      await tester.tap(find.byKey(const Key('online-play')));
      await backend.firstPlayback.future.timeout(const Duration(seconds: 10));
    });
    await tester.pumpAndSettle();
    expect(backend.played.single, [
      '${dir.path}/online_audio/one/000.mp3',
      '${dir.path}/online_audio/one/001.mp3',
    ]);

    await tester.tap(find.byKey(const Key('online-download')));
    await tester.pumpAndSettle();
    expect(store.added.length, 1);
  });

  testWidgets('a document with no audio hides play and explains why',
      (tester) async {
    final store = await emptyStore();
    await tester.pumpWidget(wrap(OnlineScreen(
      locale: const Locale('en'),
      client: client(catalogBody),
      store: store,
      player: player,
      downloadDir: dir,
    )));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('online-card-two')));
    await tester.pumpAndSettle();
    expect(find.text('No audio for this document'), findsOneWidget);
    expect(find.byKey(const Key('online-play')), findsNothing);
  });
}


class _RecordingImageCache implements BaseCacheManager {
  final requests = <String>[];

  @override
  Stream<FileResponse> getFileStream(
    String url, {
    String? key,
    Map<String, String>? headers,
    bool withProgress = false,
  }) {
    requests.add(url);
    return const Stream.empty();
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}
