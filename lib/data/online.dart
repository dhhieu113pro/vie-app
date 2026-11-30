/// A sentence of an online document, with the URL of its pre-generated audio.
class OnlineSentence {
  const OnlineSentence({required this.text, required this.audio});

  final String text;
  final String audio;

  static OnlineSentence? tryFromJson(Object? value) {
    if (value is! Map) return null;
    final text = value['text'];
    if (text is! String || text.trim().isEmpty) return null;
    return OnlineSentence(
      text: text,
      audio: value['audio'] is String ? value['audio'] as String : '',
    );
  }
}

/// One card of an online document: an optional image and its sentences.
class OnlineSection {
  const OnlineSection({
    required this.image,
    required this.sentences,
  });

  final String image;
  final List<OnlineSentence> sentences;

  static OnlineSection? tryFromJson(Object? value) {
    if (value is! Map) return null;
    final rows = value['sentences'];
    if (rows is! List) return null;
    final sentences = rows
        .map(OnlineSentence.tryFromJson)
        .whereType<OnlineSentence>()
        .toList();
    return OnlineSection(
      image: value['image'] is String ? value['image'] as String : '',
      sentences: List.unmodifiable(sentences),
    );
  }
}

/// A shared document published on termux.io.vn.
class OnlineDocument {
  const OnlineDocument({
    required this.id,
    required this.title,
    required this.author,
    required this.date,
    required this.cover,
    required this.source,
    required this.sections,
  });

  final String id;
  final String title;
  final String author;
  final String date;
  final String cover;
  final String source;
  final List<OnlineSection> sections;

  /// Read-ready text, in the same order as [audioUrls].
  String get text => sections
      .expand((section) => section.sentences.map((sentence) => sentence.text))
      .join('\n\n');

  List<String> get audioUrls => List.unmodifiable(
        sections.expand(
          (section) => section.sentences.map((sentence) => sentence.audio),
        ),
      );

  int get sectionCount => sections.length;

  static OnlineDocument? tryFromJson(Object? value) {
    if (value is! Map) return null;
    final id = value['id'];
    final title = value['title'];
    final rows = value['sections'];
    if (id is! String || id.isEmpty || title is! String || rows is! List) {
      return null;
    }
    final sections = rows
        .map(OnlineSection.tryFromJson)
        .whereType<OnlineSection>()
        .toList();
    String string(String key) =>
        value[key] is String ? value[key] as String : '';
    return OnlineDocument(
      id: id,
      title: title,
      author: string('author'),
      date: string('date'),
      cover: string('cover'),
      source: string('source'),
      sections: List.unmodifiable(sections),
    );
  }
}

/// Parsed `catalog.json`. Malformed rows are skipped; a bad catalog throws.
class OnlineCatalog {
  const OnlineCatalog({
    required this.version,
    required this.documents,
  });

  final int version;
  final List<OnlineDocument> documents;

  factory OnlineCatalog.fromJson(Object? decoded) {
    if (decoded is! Map) throw const FormatException('catalog is not an object');
    final version = decoded['version'];
    if (version is! int || version != 1) {
      throw const FormatException('unsupported catalog version');
    }
    final rows = decoded['documents'];
    if (rows is! List) {
      throw const FormatException('documents is not a list');
    }
    final documents = rows
        .map(OnlineDocument.tryFromJson)
        .whereType<OnlineDocument>()
        .toList();
    return OnlineCatalog(
      version: version,
      documents: List.unmodifiable(documents),
    );
  }
}
