import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_cache_manager/flutter_cache_manager.dart';
import 'package:vie_app/data/comics.dart';

/// Gives the file at an address: from the web when [fresh] and possible,
/// otherwise as it was loaded before.
typedef ComicFetch = Future<File> Function(String url, {bool fresh});

/// Loads our comics. Everything opened once stays in the cache, so it can be
/// opened again without a connection.
class ComicsClient {
  ComicsClient({
    ComicFetch fetch = _download,
    AssetBundle? assets,
    this.listUrl = const String.fromEnvironment(
      'VIE_COMICS_URL',
      defaultValue: 'https://raw.githubusercontent.com/dhhieu113pro/vie-app/main/assets/comics/index.json',
    ),
  }) : _fetch = fetch,
       _assets = assets ?? rootBundle;

  /// The list that came with the app, for when ours cannot be reached.
  static final bundledList = Uri.parse('asset:///assets/comics/index.json');

  final ComicFetch _fetch;
  final AssetBundle _assets;
  final String listUrl;

  static Future<File> _download(String url, {bool fresh = false}) async {
    final cache = DefaultCacheManager();
    if (fresh) {
      try {
        final file = cache.downloadFile(url);
        return (await file.timeout(const Duration(seconds: 10))).file;
      } on Object {
        // Use what was loaded before.
      }
    }
    return cache.getSingleFile(url);
  }

  Future<File> picture(Uri uri) => _fetch('$uri');

  static String assetKey(Uri uri) => uri.path.substring(1);

  Future<String> _text(Uri uri) async => uri.isScheme('asset')
      ? _assets.loadString(assetKey(uri))
      : (await _fetch('$uri', fresh: true)).readAsString();

  Future<Object?> _json(Uri uri) async => jsonDecode(await _text(uri));

  Future<List<ComicSource>> sources() async {
    try {
      final uri = Uri.parse(listUrl);
      final json = await _json(uri).timeout(const Duration(seconds: 15));
      return parseComicSources(json, uri);
    } on Object {
      return parseComicSources(await _json(bundledList), bundledList);
    }
  }

  Future<List<Comic>> comics(ComicSource source) async {
    final json = await _json(source.uri);
    final page = comicListPage(json, source.uri);
    return page == null
        ? parseComics(json, source.uri)
        : readComics(json, await _text(page), page);
  }

  Future<List<ComicChapter>> chapters(Comic comic) async =>
      switch (comic.site) {
        final site? => readChapters(site, await _text(site.from)),
        null => comic.chapters,
      };

  Future<List<ComicPage>> pages(ComicChapter chapter) async =>
      switch (chapter.pages) {
        final each? => readPages(await _text(chapter.uri), chapter.uri, each),
        null => parseComicPages(await _json(chapter.uri), chapter.uri),
      };
}

/// The last chapter opened of each comic.
class ComicProgress extends ChangeNotifier {
  ComicProgress(this._file);

  final File? _file;
  Map<String, String> _chapters = {};
  Future<void> _writes = Future.value();
  late final Future<void> loaded = _load();

  String? chapterOf(String comic) => _chapters[comic];

  Future<void> _load() async {
    try {
      final json = jsonDecode(await _file!.readAsString()) as Map;
      _chapters = {...json.cast<String, String>(), ..._chapters};
      notifyListeners();
    } on Object {
      // Nothing saved yet, or not readable: start from the first chapter.
    }
  }

  Future<void> opened(String comic, String chapter) {
    _chapters[comic] = chapter;
    notifyListeners();
    return _writes = _writes.then((_) async {
      final file = _file;
      if (file == null) return;
      await loaded;
      try {
        final temporary = File('${file.path}.tmp');
        await temporary.writeAsString(jsonEncode(_chapters), flush: true);
        await temporary.rename(file.path);
      } on FileSystemException {
        // Reading goes on; only the place is not remembered.
      }
    });
  }
}
