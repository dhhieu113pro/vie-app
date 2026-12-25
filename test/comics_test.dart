import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:vie_app/data/comics.dart';
import 'package:vie_app/screens/comics_screen.dart';
import 'package:vie_app/services/comics.dart';
import 'package:vie_app/theme/app_theme.dart';

/// Serves [files] by address; anything else fails, as without a connection.
class _Cache {
  final files = <String, File>{};

  Future<File> call(String url, {bool fresh = false}) async =>
      files[url] ?? (throw const SocketException('offline'));
}

const web = 'https://comics.test/list/index.json';
final base = Uri.parse(web);

Widget app(
  ComicsClient client, {
  ComicProgress? progress,
  ListenToComic? onListen,
}) => MaterialApp(
  theme: AppTheme.light(),
  home: Scaffold(
    body: ComicsScreen(
      locale: const Locale('en'),
      client: client,
      progress: progress ?? ComicProgress(null),
      onListen: onListen,
    ),
  ),
);

/// A new bundle each time: rootBundle would keep results of an earlier test,
/// which never complete in the fake time of the next one.
ComicsClient bundledOnly() =>
    ComicsClient(fetch: _Cache().call, assets: PlatformAssetBundle());

/// Files are read in real time, which pumpAndSettle does not wait for.
Future<void> settle(WidgetTester tester) async {
  for (var i = 0; i < 100; i++) {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 10)),
    );
    await tester.pump(const Duration(milliseconds: 50));
    if (i > 8 && find.byType(CircularProgressIndicator).evaluate().isEmpty) {
      break;
    }
  }
  await tester.pumpAndSettle();
}

void main() {
  test('addresses are relative to their file and must be secure', () {
    String? resolve(Uri base, Object? value) =>
        resolveComicUri(base, value)?.toString();
    expect(resolve(base, 'a/1.png'), 'https://comics.test/list/a/1.png');
    expect(resolve(base, 'https://img.test/1.png'), 'https://img.test/1.png');
    for (final bad in [
      'http://img.test/1.png',
      'file:///etc/hosts',
      'asset:///assets/comics/index.json',
      '',
      null,
      7,
    ]) {
      expect(resolve(base, bad), isNull, reason: '$bad');
    }
    final bundled = ComicsClient.bundledList;
    expect(resolve(bundled, 'vie.json'), 'asset:///assets/comics/vie.json');
    expect(resolve(bundled, '../voices/x'), isNull);
  });

  test('skips bad rows, but not a missing page', () {
    final comics = parseComics({
      'version': 1,
      'comics': [
        {'id': 'no-chapters', 'title': 'A', 'chapters': <Object>[]},
        'bad',
        {
          'id': 'good',
          'title': 'B',
          'chapters': [
            {'id': '1', 'title': 'One', 'url': '1.json'},
            {'id': '2', 'title': 'Two', 'url': 'http://comics.test/2.json'},
          ],
        },
      ],
    }, base);
    expect(comics.single.id, 'good');
    expect(comics.single.chapters.single.id, '1');
    expect(
      () => parseComicPages({
        'version': 1,
        'pages': [
          {'image': '1.png'},
          {'image': 'http://img.test/2.png', 'text': 'not secure'},
        ],
      }, base),
      throwsFormatException,
    );
    expect(
      () => parseComicSources({'version': 2, 'sources': <Object>[]}, base),
      throwsFormatException,
    );
  });

  test('reads the stories, chapters and pages of a website', () {
    final json = {
      'version': 1,
      'comics': {
        'from': 'https://site.test/list',
        'each': 'li.story',
        'credit': 'CC BY',
        'chapters': {'each': '.chapters a', 'newestFirst': true},
        'pages': {'each': '.page img, .page p'},
      },
    };
    final page = comicListPage(json, base)!;
    final story = readComics(json, '''
      <li class="story"><a href="/fox"><img src="fox.png"></a>
        <h3><a href="/fox">Little
          fox</a></h3></li>
      <li class="story"><a href="https://ads.test/x">Buy</a></li>
      <li><a href="/about">About</a></li>''', page).single;
    expect(
      (story.id, story.title, story.credit),
      ('/fox', 'Little fox', 'CC BY'),
    );
    expect('${story.cover}', 'https://site.test/fox.png');

    final chapters = readChapters(
      story.site!,
      '''
      <div class="chapters"><a href="/fox/2">Two</a><a href="/fox/1">One</a>
        <a href="/fox/1">One again</a><a href="javascript:x()">Bad</a></div>''',
    );
    expect(chapters.map((chapter) => chapter.title), ['One', 'Two']);

    final pages = readPages(
      '''
      <p>Menu</p><div class="page"><img src="1.png"><p>Once <b>upon</b></p>
      <p> </p></div>''',
      chapters.first.uri,
      chapters.first.pages!,
    );
    expect(pages.length, 2);
    expect('${pages.first.image}', 'https://site.test/fox/1.png');
    expect((pages.last.image, pages.last.text), (null, 'Once upon'));

    expect(
      () => readChapters(story.site!, '<p>New design</p>'),
      throwsA(isA<ComicSiteChanged>()),
    );
  });

  test('every comic that comes with the app is complete', () async {
    TestWidgetsFlutterBinding.ensureInitialized();
    final client = ComicsClient(fetch: _Cache().call);
    for (final source in await client.sources()) {
      for (final comic in await client.comics(source)) {
        expect(comic.site == null || comic.credit.isNotEmpty, isTrue);
        for (final chapter in comic.chapters) {
          for (final page in await client.pages(chapter)) {
            expect(
              File(ComicsClient.assetKey(page.image!)).existsSync(),
              isTrue,
            );
          }
        }
      }
    }
  });

  test('uses our published list when it can be reached', () async {
    final dir = await Directory.systemTemp.createTemp('comics-');
    addTearDown(() => dir.delete(recursive: true));
    final cache = _Cache();
    cache.files[web] = await File('${dir.path}/list').writeAsString(
      jsonEncode({
        'version': 1,
        'sources': [
          {'id': 'new', 'name': 'New', 'url': 'new.json'},
        ],
      }),
    );
    final sources = await ComicsClient(
      fetch: cache.call,
      listUrl: web,
    ).sources();
    expect(sources.single.uri.toString(), 'https://comics.test/list/new.json');
  });

  test('remembers the chapter after a restart', () async {
    final dir = await Directory.systemTemp.createTemp('comics-');
    addTearDown(() => dir.delete(recursive: true));
    final file = File('${dir.path}/progress.json');
    await ComicProgress(file).opened('vie/a', '2');
    await ComicProgress(file).opened('vie/b', '1');
    final progress = ComicProgress(file);
    await progress.loaded;
    expect(progress.chapterOf('vie/a'), '2');
    expect(progress.chapterOf('vie/b'), '1');

    await file.writeAsString('broken');
    final broken = ComicProgress(file);
    await broken.loaded;
    expect(broken.chapterOf('vie/a'), isNull);
  });

  testWidgets('from the list to reading, listening and the next chapter', (
    tester,
  ) async {
    final heard = <(String, String)>[];
    await tester.pumpWidget(
      app(bundledOnly(), onListen: (title, text) => heard.add((title, text))),
    );
    await settle(tester);
    await tester.tap(find.byKey(const Key('comic-source-vie')));
    await settle(tester);
    await tester.tap(find.byKey(const Key('comic-cao-nho')));
    await settle(tester);
    expect(find.text('Read'), findsOneWidget);

    await tester.tap(find.byKey(const Key('comic-read')));
    await settle(tester);
    expect(find.bySemanticsLabel(RegExp('Page 1 of 2')), findsOneWidget);
    await tester.tap(find.byKey(const Key('comic-listen')));
    expect(heard.single.$1, 'Cáo nhỏ và mặt trăng: Chương 1: Ngọn đồi');
    expect(heard.single.$2, contains('\n\nCáo nhỏ nhảy'));

    await tester.scrollUntilVisible(
      find.byKey(const Key('comic-next')),
      300,
      scrollable: find.byType(Scrollable).last,
    );
    await tester.tap(find.byKey(const Key('comic-next')));
    await settle(tester);
    expect(find.text('Chương 2: Mặt hồ'), findsOneWidget);
    expect(find.bySemanticsLabel(RegExp('Page 1 of 2')), findsOneWidget);

    await tester.pageBack();
    await settle(tester);
    expect(find.text('Continue reading'), findsOneWidget);
    expect(find.text('Last read'), findsOneWidget);
  });

  testWidgets('pages can be zoomed with two fingers', (tester) async {
    await tester.pumpWidget(app(bundledOnly()));
    await settle(tester);
    for (final key in ['comic-source-vie', 'comic-cao-nho', 'comic-read']) {
      await tester.tap(find.byKey(Key(key)));
      await settle(tester);
    }
    final viewer = find.byType(InteractiveViewer);
    final center = tester.getCenter(viewer);
    final one = await tester.startGesture(center - const Offset(30, 0));
    final two = await tester.startGesture(center + const Offset(30, 0));
    for (var i = 0; i < 5; i++) {
      await one.moveBy(const Offset(-20, 0));
      await two.moveBy(const Offset(20, 0));
      await tester.pump();
    }
    await one.up();
    await two.up();
    await settle(tester);
    final transform = tester.widget<Transform>(
      find.descendant(of: viewer, matching: find.byType(Transform)).first,
    );
    expect(transform.transform.getMaxScaleOnAxis(), greaterThan(1.5));
  });

  testWidgets('a source that cannot be reached can be tried again', (
    tester,
  ) async {
    final dir = Directory.systemTemp.createTempSync('comics-');
    addTearDown(() => dir.deleteSync(recursive: true));
    final cache = _Cache();
    cache.files[web] = File('${dir.path}/list')
      ..writeAsStringSync(
        '{"version":1,"sources":[{"id":"far","name":"Far","url":"far.json"}]}',
      );
    await tester.pumpWidget(app(ComicsClient(fetch: cache.call, listUrl: web)));
    await settle(tester);
    await tester.tap(find.byKey(const Key('comic-source-far')));
    await settle(tester);
    expect(find.textContaining('Could not load the comics'), findsOneWidget);

    cache.files['https://comics.test/list/far.json'] = File('${dir.path}/far')
      ..writeAsStringSync(
        '{"version":1,"comics":[{"id":"c","title":"Far comic",'
        '"chapters":[{"id":"1","title":"One","url":"1.json"}]}]}',
      );
    await tester.tap(find.byKey(const Key('comics-retry')));
    await settle(tester);
    expect(find.text('Far comic'), findsOneWidget);
    expect(find.text('1 chapter'), findsOneWidget);
  });
}
