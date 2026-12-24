import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:vie_app/data/library.dart';
import 'package:vie_app/data/reader_examples.dart';
import 'package:vie_app/l10n/strings.dart';
import 'package:vie_app/services/playback.dart';

/// Storage port so the store can be tested without touching the filesystem.
abstract class LibraryStorage {
  Future<String?> read();
  Future<void> write(String value);

  /// Reading progress is kept apart from the documents: it changes with every
  /// sentence, and the library file holds the full text of every book.
  Future<String?> readProgress();
  Future<void> writeProgress(String value);
}

class FileLibraryStorage implements LibraryStorage {
  FileLibraryStorage(this.root);

  final String root;

  String get _path => '$root/library.json';
  String get _progressPath => '$root/reading-progress.json';

  @override
  Future<String?> read() => _read(_path);

  @override
  Future<void> write(String value) => _write(_path, value);

  @override
  Future<String?> readProgress() => _read(_progressPath);

  @override
  Future<void> writeProgress(String value) => _write(_progressPath, value);

  Future<String?> _read(String path) async {
    final file = File(path);
    if (!await file.exists()) return null;
    return file.readAsString();
  }

  Future<void> _write(String path, String value) async {
    final temporary = File('$path.tmp');
    await temporary.writeAsString(value, flush: true);
    await temporary.rename(path);
  }
}

/// Shared document catalog for Home and Library.
class LibraryStore extends ChangeNotifier {
  LibraryStore(
    this._storage, {
    this.initialDocuments,
    this.exampleDate,
    this.initialExampleEngines = const [],
  });

  final LibraryStorage? _storage;
  final Future<List<LibraryBook>> Function()? initialDocuments;
  final DateTime? exampleDate;
  final Iterable<ReaderEngine> initialExampleEngines;
  int _nextDocumentNumber = 1;
  Set<String> _seededExamples = const {};
  List<LibraryBook> _books = const [];
  Future<void>? _initialLoad;
  Future<void> _pendingWrite = Future<void>.value();

  List<LibraryBook> get books => _books;

  int get nextDocumentNumber {
    var next = _nextDocumentNumber;
    for (final book in _books) {
      final number = AppStrings.documentNumber(book.title);
      if (number != null && number >= next) next = number + 1;
    }
    return next;
  }

  List<LibraryBook> get recent =>
      books
          .where(
            (book) =>
                !_isExample(book.id) ||
                !book.updatedAt.isAtSameMomentAs(book.addedAt),
          )
          .toList()
        ..sort((a, b) => b.updatedAt.compareTo(a.updatedAt));

  bool _isExample(String id) => id.startsWith('example-');

  bool _isEpoch(Object? value) =>
      value is String && DateTime.tryParse(value)?.millisecondsSinceEpoch == 0;

  LibraryBook? findDocument(String title, String text) => books
      .where((book) => book.title == title && book.text == text)
      .firstOrNull;

  Future<void> load() => _initialLoad ??= _load();

  Future<void> _load() async {
    try {
      final raw = await _storage?.read();
      final decoded = raw == null || raw.trim().isEmpty
          ? null
          : jsonDecode(raw);
      final savedNumber = decoded is Map ? decoded['nextDocumentNumber'] : null;
      if (savedNumber is int && savedNumber > 0) {
        _nextDocumentNumber = savedNumber;
      }
      final rows = decoded is Map ? decoded['documents'] : decoded;
      final progress = await _loadProgress();
      var datedExamples = false;
      var rebrandedExamples = false;
      if (rows is List) {
        _books = List.unmodifiable(
          rows.map((entry) {
            var row = entry as Map<String, dynamic>;
            final date = exampleDate;
            if (date != null &&
                _isExample(row['id'] as String) &&
                _isEpoch(row['addedAt'])) {
              datedExamples = true;
              final stamp = date.toIso8601String();
              row = {
                ...row,
                'addedAt': stamp,
                if (_isEpoch(row['updatedAt'])) 'updatedAt': stamp,
              };
            }
            if (progress[row['id']] case final Map<String, dynamic> saved) {
              row = {...row, ...saved};
            }
            final book = LibraryBook.fromJson(row);
            final updated = rebrandWelcomeExample(book);
            rebrandedExamples = rebrandedExamples || !identical(book, updated);
            return updated;
          }),
        );
      }
      final books = [..._books];
      final needsInitialDocuments = decoded is! Map && initialDocuments != null;
      if (needsInitialDocuments) {
        final seen = {for (final book in books) (book.title, book.text.trim())};
        for (final book in await initialDocuments!()) {
          if (seen.add((book.title, book.text.trim()))) books.add(book);
        }
      }

      final date = exampleDate;
      final beforeRemoval = books.length;
      if (date != null) {
        books.removeWhere(
          (book) =>
              const {'example-0', 'example-1', 'example-2'}.contains(book.id),
        );
      }
      final removedExamples = books.length != beforeRemoval;
      final savedExamples = decoded is Map ? decoded['seededExamples'] : null;
      final seeded = savedExamples is List
          ? savedExamples.whereType<String>().toSet()
          : <String>{};
      final migrating = date != null && savedExamples is! List;
      if (migrating) {
        final installed = initialExampleEngines.toSet();
        books.removeWhere((book) {
          final engine = welcomeExampleEngine(book.id);
          if (engine == null || installed.contains(engine)) return false;
          final original = welcomeExampleDocument(engine, date)!;
          return book.title == original.title &&
              book.text == original.text &&
              (book.category == original.category || book.category.isEmpty) &&
              !book.favorite &&
              book.progress == 0 &&
              book.updatedAt.isAtSameMomentAs(book.addedAt);
        });
        if (decoded is Map && decoded['welcomeExamplesAdded'] == true) {
          // An installed engine's missing example may have been deleted.
          seeded.addAll(installed.map(welcomeExampleId));
        }
      }
      var addedExamples = false;
      if (date != null) {
        for (final engine in initialExampleEngines) {
          addedExamples =
              _seedExample(books, seeded, engine, date) || addedExamples;
        }
      }
      if (needsInitialDocuments ||
          removedExamples ||
          migrating ||
          addedExamples ||
          datedExamples ||
          rebrandedExamples) {
        await _write(books, seededExamples: seeded);
      } else {
        _seededExamples = seeded;
      }
    } catch (error) {
      debugPrint('Loading library failed: $error');
    }
    notifyListeners();
  }

  Future<Map<String, dynamic>> _loadProgress() async {
    try {
      final raw = await _storage?.readProgress();
      final decoded = raw == null ? null : jsonDecode(raw);
      return decoded is Map<String, dynamic> ? decoded : const {};
    } catch (error) {
      // Losing a bookmark must not hide the library.
      debugPrint('Loading reading progress failed: $error');
      return const {};
    }
  }

  bool _seedExample(
    List<LibraryBook> books,
    Set<String> seeded,
    ReaderEngine engine,
    DateTime date,
  ) {
    final example = welcomeExampleDocument(engine, date);
    if (example == null || !seeded.add(example.id)) return false;
    if (!books.any((book) => book.id == example.id)) books.add(example);
    return true;
  }

  Future<void> addInstalledExample(ReaderEngine engine) {
    final date = exampleDate;
    if (date == null) return Future<void>.value();
    return _queueWrite(() async {
      final seeded = {..._seededExamples};
      final books = [..._books];
      if (!_seedExample(books, seeded, engine, date)) return;
      await _write(books, seededExamples: seeded);
      notifyListeners();
    });
  }

  Future<void> _write(
    List<LibraryBook> books, {
    Set<String>? seededExamples,
    int? nextDocumentNumber,
  }) async {
    final next = nextDocumentNumber ?? _nextDocumentNumber;
    final seeded = seededExamples ?? _seededExamples;
    await _storage?.write(
      jsonEncode({
        'documents': books.map((book) => book.toJson()).toList(),
        if (next > 1) 'nextDocumentNumber': next,
        if (exampleDate != null) 'seededExamples': seeded.toList(),
      }),
    );
    _books = List.unmodifiable(books);
    _nextDocumentNumber = next;
    _seededExamples = seeded;
  }

  Future<void> _update(List<LibraryBook>? Function() change) =>
      _queueWrite(() async {
        final books = change();
        if (books == null) return;
        await _write(books);
        notifyListeners();
      });

  Future<void> _queueWrite(Future<void> Function() change) {
    final write = _pendingWrite.then((_) async {
      await load();
      await change();
    });
    _pendingWrite = write.then<void>((_) {}, onError: (Object _) {});
    return write;
  }

  Future<LibraryBook> add(
    LibraryBook book, {
    String Function(int)? automaticTitle,
  }) async {
    late LibraryBook stored;
    await _queueWrite(() async {
      final number = automaticTitle == null ? null : nextDocumentNumber;
      stored = book.id.isEmpty
          ? book.copyWith(
              id: '${DateTime.now().microsecondsSinceEpoch}-${_books.length}',
            )
          : book;
      if (number != null) {
        stored = stored.copyWith(title: automaticTitle!(number));
      }
      await _write(
        [..._books, stored],
        nextDocumentNumber: number == null ? null : number + 1,
      );
      notifyListeners();
    });
    return stored;
  }

  Future<void> edit(String id, LibraryBook Function(LibraryBook book) update) =>
      _update(() {
        final index = _books.indexWhere((book) => book.id == id);
        if (index < 0) return null;
        return [..._books]..[index] = update(_books[index]);
      });

  Future<void> remove(String id) =>
      _update(() => _books.where((book) => book.id != id).toList());

  Future<void> setProgress(String id, double progress) =>
      _queueWrite(() async {
        final index = _books.indexWhere((book) => book.id == id);
        if (index < 0) return;
        final books = [..._books];
        books[index] = books[index].copyWith(
          progress: progress,
          readAt: DateTime.now(),
        );
        await _storage?.writeProgress(
          jsonEncode({
            for (final book in books)
              if (book.readAt case final readAt?)
                book.id: {
                  'progress': book.progress,
                  'readAt': readAt.toIso8601String(),
                },
          }),
        );
        _books = List.unmodifiable(books);
        notifyListeners();
      });

  /// The unfinished document that was read last.
  LibraryBook? get continueReading {
    LibraryBook? latest;
    for (final book in filter(1)) {
      final readAt = book.readAt;
      if (readAt == null) continue;
      if (latest == null || readAt.isAfter(latest.readAt!)) latest = book;
    }
    return latest;
  }

  Future<void> toggleFavorite(String id) =>
      edit(id, (book) => book.copyWith(favorite: !book.favorite));

  List<LibraryBook> search(String query, {Iterable<LibraryBook>? candidates}) {
    final q = query.trim().toLowerCase();
    final documents = candidates ?? books;
    if (q.isEmpty)
      return documents is List<LibraryBook> ? documents : documents.toList();
    return documents
        .where(
          (book) =>
              book.title.toLowerCase().contains(q) ||
              book.author.toLowerCase().contains(q) ||
              book.category.toLowerCase().contains(q) ||
              book.text.toLowerCase().contains(q),
        )
        .toList();
  }

  List<LibraryBook> filter(int index) => switch (index) {
    1 =>
      _books.where((book) => book.progress > 0 && book.progress < 1).toList(),
    2 => _books.where((book) => book.favorite).toList(),
    3 => _books.where((book) => book.progress >= 1).toList(),
    4 => _books.where((book) => book.sourcePath.isNotEmpty).toList(),
    _ => books,
  };
}
