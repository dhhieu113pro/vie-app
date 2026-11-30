/// A document in the user's library. `text` is the extracted, read-ready text;
/// `sourcePath` points to the imported file kept under the app data root.
class LibraryBook {
  const LibraryBook({
    required this.id,
    required this.title,
    required this.author,
    required this.format,
    required this.sourcePath,
    required this.text,
    required this.addedAt,
    DateTime? updatedAt,
    this.category = '',
    this.favorite = false,
    this.progress = 0,
  }) : updatedAt = updatedAt ?? addedAt;

  final String id;
  final String title;
  final String author;
  final String format;
  final String sourcePath;
  final String text;
  final DateTime addedAt;
  // An empty category uses the localized General label.
  final String category;
  final DateTime updatedAt;
  final bool favorite;
  final double progress;

  LibraryBook copyWith({
    String? id,
    String? title,
    String? text,
    String? category,
    DateTime? updatedAt,
    bool? favorite,
  }) => LibraryBook(
    id: id ?? this.id,
    title: title ?? this.title,
    author: author,
    format: format,
    sourcePath: sourcePath,
    text: text ?? this.text,
    category: category ?? this.category,
    addedAt: addedAt,
    updatedAt: updatedAt ?? this.updatedAt,
    favorite: favorite ?? this.favorite,
    progress: progress,
  );

  Map<String, dynamic> toJson() => {
    'id': id,
    'title': title,
    'author': author,
    'format': format,
    'sourcePath': sourcePath,
    'text': text,
    'addedAt': addedAt.toIso8601String(),
    'category': category,
    'updatedAt': updatedAt.toIso8601String(),
    'favorite': favorite,
    'progress': progress,
  };

  factory LibraryBook.fromJson(Map<String, dynamic> json) => LibraryBook(
    id: json['id'] as String,
    title: json['title'] as String,
    author: json['author'] as String? ?? '',
    format: json['format'] as String? ?? 'txt',
    sourcePath: json['sourcePath'] as String? ?? '',
    text: json['text'] as String? ?? '',
    addedAt:
        DateTime.tryParse(json['addedAt'] as String? ?? '') ??
        DateTime.fromMillisecondsSinceEpoch(0),
    category: json['category'] as String? ?? '',
    updatedAt: DateTime.tryParse(json['updatedAt'] as String? ?? '') ??
        DateTime.tryParse(json['lastUsedAt'] as String? ?? ''),
    favorite: json['favorite'] as bool? ?? false,
    progress: (json['progress'] as num?)?.toDouble() ?? 0,
  );
}
