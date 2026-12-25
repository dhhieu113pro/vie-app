import 'package:html/dom.dart';
import 'package:html/parser.dart' as html;

/// The comics the app offers, from JSON files that we publish: a list of
/// sources, each with its comics, and one file of pages per chapter. Instead of
/// a list, a file can say where it is on a website, with CSS selectors.
/// Addresses in a file are relative to that file.
class ComicSource {
  const ComicSource({
    required this.id,
    required this.name,
    required this.about,
    required this.uri,
  });

  final String id;
  final String name;
  final String about;
  final Uri uri;
}

/// Where the chapters of a comic are listed on a website.
class ComicSite {
  const ComicSite({
    required this.from,
    required this.each,
    required this.newestFirst,
    required this.pages,
  });

  final Uri from;
  final String each;
  final bool newestFirst;

  /// Finds the pictures and paragraphs of a chapter.
  final String pages;
}

/// The page does not look as our file says.
class ComicSiteChanged implements Exception {
  const ComicSiteChanged();
}

class Comic {
  const Comic({
    required this.id,
    required this.title,
    required this.author,
    required this.about,
    required this.cover,
    this.credit = '',
    this.chapters = const [],
    this.site,
  });

  final String id;
  final String title;
  final String author;
  final String about;
  final Uri? cover;

  /// Who made it and its licence.
  final String credit;

  /// Empty when they are listed on [site].
  final List<ComicChapter> chapters;
  final ComicSite? site;
}

class ComicChapter {
  const ComicChapter({
    required this.id,
    required this.title,
    required this.uri,
    this.pages,
  });

  final String id;
  final String title;
  final Uri uri;

  /// Finds the pages when [uri] is a page of a website.
  final String? pages;
}

/// A picture, or words that Vie shows and reads aloud, or both.
class ComicPage {
  const ComicPage({required this.image, required this.text});

  final Uri? image;
  final String text;
}

List<ComicSource> parseComicSources(Object? json, Uri base) =>
    _rows(json, 'sources', (row) {
      final uri = resolveComicUri(base, row['url']);
      final id = _string(row, 'id'), name = _string(row, 'name');
      if (uri == null || id.isEmpty || name.isEmpty) return null;
      return ComicSource(
        id: id,
        name: name,
        about: _string(row, 'about'),
        uri: uri,
      );
    });

List<Comic> parseComics(Object? json, Uri base) => _rows(json, 'comics', (row) {
  final id = _string(row, 'id'), title = _string(row, 'title');
  final chapters = _list(row['chapters'], (chapter) {
    final uri = resolveComicUri(base, chapter['url']);
    final id = _string(chapter, 'id'), title = _string(chapter, 'title');
    if (uri == null || id.isEmpty || title.isEmpty) return null;
    return ComicChapter(id: id, title: title, uri: uri);
  });
  final site = _site(row, base);
  if (id.isEmpty || title.isEmpty || chapters.isEmpty && site == null) {
    return null;
  }
  return Comic(
    id: id,
    title: title,
    author: _string(row, 'author'),
    about: _string(row, 'about'),
    cover: resolveComicUri(base, row['cover']),
    credit: _string(row, 'credit'),
    chapters: chapters,
    site: site,
  );
});

ComicSite? _site(Map<Object?, Object?> row, Uri base, {Uri? from}) {
  final chapters = row['chapters'], pages = row['pages'];
  if (chapters is! Map || pages is! Map) return null;
  final uri = from ?? resolveComicUri(base, chapters['from']);
  final each = _string(chapters, 'each'), page = _string(pages, 'each');
  if (uri == null || each.isEmpty || page.isEmpty) return null;
  return ComicSite(
    from: uri,
    each: each,
    newestFirst: chapters['newestFirst'] == true,
    pages: page,
  );
}

/// The page of a website that lists its comics, when a source has one.
Uri? comicListPage(Object? json, Uri base) => switch (json) {
  {'version': 1, 'comics': {'from': final Object from}} => resolveComicUri(
    base,
    from,
  ),
  _ => null,
};

/// The comics on [body], the page that [comicListPage] gave as [page].
List<Comic> readComics(Object? json, String body, Uri page) {
  final rules = (json! as Map)['comics'] as Map;
  final comics = _links(body, page, _string(rules, 'each'), (item, title, uri) {
    final site = _site(rules, page, from: uri);
    if (site == null) return null;
    final cover = item.querySelector('img')?.attributes['src'];
    return Comic(
      id: uri.path,
      title: title,
      author: '',
      about: '',
      cover: resolveComicUri(page, cover),
      credit: _string(rules, 'credit'),
      site: site,
    );
  });
  return comics;
}

List<ComicChapter> readChapters(ComicSite site, String body) {
  final chapters = _links(
    body,
    site.from,
    site.each,
    (_, title, uri) =>
        ComicChapter(id: uri.path, title: title, uri: uri, pages: site.pages),
  );
  return site.newestFirst ? chapters.reversed.toList() : chapters;
}

List<ComicPage> readPages(String body, Uri page, String each) {
  final pages = <ComicPage>[];
  for (final item in html.parse(body).querySelectorAll(each)) {
    if (item.localName == 'img') {
      final image = resolveComicUri(page, item.attributes['src']);
      if (image == null) throw const ComicSiteChanged();
      pages.add(ComicPage(image: image, text: ''));
    } else if (_words(item.text) case final text when text.isNotEmpty) {
      pages.add(ComicPage(image: null, text: text));
    }
  }
  if (pages.isEmpty) throw const ComicSiteChanged();
  return pages;
}

String _words(String text) => text.replaceAll(RegExp(r'\s+'), ' ').trim();

/// The links that [each] finds, or that are inside what it finds, once each
/// and only to the same website.
List<T> _links<T extends Object>(
  String body,
  Uri page,
  String each,
  T? Function(Element item, String title, Uri uri) read,
) {
  final found = <Uri, T>{};
  for (final item in html.parse(body).querySelectorAll(each)) {
    final links = item.localName == 'a'
        ? [item]
        : item.querySelectorAll('a[href]');
    // The first link is often only a picture.
    final link = links
        .where((link) => _words(link.text).isNotEmpty)
        .firstOrNull;
    final uri = resolveComicUri(page, link?.attributes['href']);
    if (link == null || uri == null || uri.host != page.host) continue;
    if (read(item, _words(link.text), uri) case final value?) {
      found.putIfAbsent(uri, () => value);
    }
  }
  if (found.isEmpty) throw const ComicSiteChanged();
  return found.values.toList();
}

List<ComicPage> parseComicPages(Object? json, Uri base) {
  final pages = _rows(json, 'pages', (row) {
    final image = resolveComicUri(base, row['image']);
    final text = _string(row, 'text');
    final badImage = row['image'] != null && image == null;
    if (badImage || image == null && text.isEmpty) return null;
    return ComicPage(image: image, text: text);
  });
  // A chapter with a page missing would confuse the reader.
  if (pages.isEmpty || pages.length != (json as Map)['pages'].length) {
    throw const FormatException('a page is not valid');
  }
  return pages;
}

/// Only secure web addresses, or files that came with the app when the file
/// that names them did too.
Uri? resolveComicUri(Uri base, Object? value) {
  if (value is! String || value.trim().isEmpty) return null;
  final relative = Uri.tryParse(value.trim());
  if (relative == null) return null;
  final uri = base.resolveUri(relative);
  if (uri.isScheme('https') && uri.host.isNotEmpty) return uri;
  final bundled =
      base.isScheme('asset') &&
      uri.isScheme('asset') &&
      uri.path.startsWith('/assets/comics/');
  return bundled ? uri : null;
}

String _string(Map<Object?, Object?> row, String key) =>
    row[key] is String ? (row[key] as String).trim() : '';

List<T> _list<T extends Object>(
  Object? rows,
  T? Function(Map<Object?, Object?>) read,
) => List.unmodifiable([
  if (rows is List)
    for (final row in rows)
      if (row is Map) ?read(row),
]);

List<T> _rows<T extends Object>(
  Object? json,
  String key,
  T? Function(Map<Object?, Object?>) read,
) {
  if (json is! Map || json['version'] != 1 || json[key] is! List) {
    throw FormatException('not a version 1 list of $key');
  }
  return _list(json[key], read);
}
