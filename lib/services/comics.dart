import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_cache_manager/flutter_cache_manager.dart';
import 'package:vie_app/data/comics.dart';

/// Loads our comics. Everything opened once stays in the cache, so it can be
/// opened again without a connection.
class ComicsClient {
  ComicsClient({
    Future<File> Function(String url)? fetch,
    AssetBundle? assets,
    this.listUrl = const String.fromEnvironment(
      'VIE_COMICS_URL',
      defaultValue:
          'https://raw.githubusercontent.com/dhhieu113pro/vie-app/main/assets/comics/index.json',
    ),
  }) : _fetch = fetch ?? DefaultCacheManager().getSingleFile,
       _assets = assets ?? rootBundle;

  /// The list that came with the app, for when ours cannot be reached.
  static final bundledList = Uri.parse('asset:///assets/comics/index.json');

  final Future<File> Function(String url) _fetch;
  final AssetBundle _assets;
  final String listUrl;

  /// A cached file is returned at once and refreshed for the next time.
  Future<File> file(Uri uri) => _fetch('$uri');

  static String assetKey(Uri uri) => uri.path.substring(1);

  Future<Object?> _json(Uri uri) async => jsonDecode(
    uri.isScheme('asset')
        ? await _assets.loadString(assetKey(uri))
        : await (await file(uri)).readAsString(),
  );

  Future<List<ComicSource>> sources() async {
    try {
      final uri = Uri.parse(listUrl);
      final json = await _json(uri).timeout(const Duration(seconds: 10));
      return parseComicSources(json, uri);
    } on Object {
      return parseComicSources(await _json(bundledList), bundledList);
    }
  }

  Future<List<Comic>> comics(ComicSource source) async =>
      parseComics(await _json(source.uri), source.uri);

  Future<List<ComicPage>> pages(ComicChapter chapter) async =>
      parseComicPages(await _json(chapter.uri), chapter.uri);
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
