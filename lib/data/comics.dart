/// The comics the app offers, from JSON files that we publish:
/// a list of sources, each with its comics, and one file of pages per chapter.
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

class Comic {
  const Comic({
    required this.id,
    required this.title,
    required this.author,
    required this.about,
    required this.cover,
    required this.chapters,
  });

  final String id;
  final String title;
  final String author;
  final String about;
  final Uri? cover;
  final List<ComicChapter> chapters;
}

class ComicChapter {
  const ComicChapter({required this.id, required this.title, required this.uri});

  final String id;
  final String title;
  final Uri uri;
}

/// One picture and the words in it, which Vie shows below it and reads aloud.
class ComicPage {
  const ComicPage({required this.image, required this.text});

  final Uri image;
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
  if (id.isEmpty || title.isEmpty || chapters.isEmpty) return null;
  return Comic(
    id: id,
    title: title,
    author: _string(row, 'author'),
    about: _string(row, 'about'),
    cover: resolveComicUri(base, row['cover']),
    chapters: chapters,
  );
});

List<ComicPage> parseComicPages(Object? json, Uri base) {
  final pages = _rows(json, 'pages', (row) {
    final image = resolveComicUri(base, row['image']);
    if (image == null) return null;
    return ComicPage(image: image, text: _string(row, 'text'));
  });
  // A chapter with a page missing would confuse the reader.
  if (pages.isEmpty || pages.length != (json as Map)['pages'].length) {
    throw const FormatException('a page has no valid image');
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
