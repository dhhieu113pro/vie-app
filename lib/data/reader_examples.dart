import 'package:vieneu_app/app_brand.dart';
import 'package:vieneu_app/data/library.dart';
import 'package:vieneu_app/services/playback.dart';

typedef _WelcomeExample = ({String title, String text});

// Store one shared category name so the samples appear together in Library.
const readerExampleCategory = 'Example';

const _welcomeExamples = <ReaderEngine, _WelcomeExample>{
  ReaderEngine.vieneu: (
    title: 'Chào mừng đến với $appName',
    text: 'Chào bạn! Bạn đang nghe giọng tiếng Việt của VieNeu Turbo. Hãy thử dừng ở đoạn này rồi bấm phát để nghe tiếp.\n\nBạn có thể mở Thư viện để tìm bài đọc, hoặc tạo tài liệu mới để nghe một đoạn văn của mình.',
  ),
  ReaderEngine.kokoro: (
    title: 'A first listen with Kokoro',
    text:
        'Welcome to $appName. This is Kokoro, reading in English. Take a moment to listen to the rhythm of a few short sentences.\n\nWhen you are ready, open the Library for another example or add a passage of your own.',
  ),
  ReaderEngine.supertonic: (
    title: 'A first listen with Supertonic',
    text:
        'Welcome to $appName. You are listening to Supertonic in English. Imagine a quiet morning, an open book, and a cup of tea by the window.\n\nTry moving between the two paragraphs, then open the Library to find something else to read.',
  ),
};

String welcomeExampleId(ReaderEngine engine) =>
    'example-welcome-${engine.modelId}';

LibraryBook? welcomeExampleDocument(ReaderEngine engine, DateTime addedAt) {
  final example = _welcomeExamples[engine];
  if (example == null) return null;
  return LibraryBook(
    id: welcomeExampleId(engine),
    title: example.title,
    author: '',
    format: 'txt',
    sourcePath: '',
    text: example.text,
    category: readerExampleCategory,
    addedAt: addedAt,
  );
}

ReaderEngine? welcomeExampleEngine(String id) => _welcomeExamples.keys
    .where((engine) => welcomeExampleId(engine) == id)
    .firstOrNull;

/// Refresh stock examples while preserving any edits and reading metadata.
LibraryBook rebrandWelcomeExample(LibraryBook book) {
  final engine = welcomeExampleEngine(book.id);
  final example = _welcomeExamples[engine];
  if (example == null) return book;
  final brand = RegExp(r'\b' + RegExp.escape(appName) + r'\b');
  for (final previous in ['Huhi', 'vTTS']) {
    if (book.title == example.title.replaceFirst(brand, previous) &&
        book.text == example.text.replaceFirst(brand, previous)) {
      return book.copyWith(title: example.title, text: example.text);
    }
  }
  return book;
}
