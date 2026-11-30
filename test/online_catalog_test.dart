import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:vieneu_app/data/online.dart';

OnlineCatalog parse(String json) => OnlineCatalog.fromJson(jsonDecode(json));

const catalogJson = '''
{
  "version": 1,
  "documents": [
    {
      "id": "first-story",
      "title": "Câu chuyện một",
      "author": "Tác giả A",
      "date": "21/11/2026",
      "cover": "https://termux.io.vn/assets/img/first-story/2.jpeg",
      "source": "https://example.com/a",
      "sections": [
        {
          "image": "https://termux.io.vn/assets/img/first-story/3.jpeg",
          "sentences": [
            {"text": "Câu một.", "audio": "https://termux.io.vn/assets/audio/first-story/000.mp3"},
            {"text": "", "audio": "https://termux.io.vn/assets/audio/first-story/001.mp3"}
          ]
        },
        {
          "image": "",
          "sentences": [
            {"text": "Câu hai.", "audio": "https://termux.io.vn/assets/audio/first-story/002.mp3"}
          ]
        }
      ]
    },
    {
      "id": "second-story",
      "title": "Câu chuyện hai",
      "author": "",
      "date": "",
      "cover": "",
      "source": "",
      "sections": []
    }
  ]
}
''';

void main() {
  test('parses documents, sections and sentences with exact fields', () {
    final catalog = parse(catalogJson);
    expect(catalog.version, 1);
    expect(catalog.documents.length, 2);
    final first = catalog.documents.first;
    expect(first.id, 'first-story');
    expect(first.title, 'Câu chuyện một');
    expect(first.author, 'Tác giả A');
    expect(first.cover, 'https://termux.io.vn/assets/img/first-story/2.jpeg');
    expect(first.sections.length, 2);
    expect(first.sections.first.image,
        'https://termux.io.vn/assets/img/first-story/3.jpeg');
    expect(first.sections.first.sentences.single.text, 'Câu một.');
    expect(first.sections.first.sentences.single.audio,
        'https://termux.io.vn/assets/audio/first-story/000.mp3');
    expect(first.text, 'Câu một.\n\nCâu hai.');
    expect(first.audioUrls, [
      'https://termux.io.vn/assets/audio/first-story/000.mp3',
      'https://termux.io.vn/assets/audio/first-story/002.mp3',
    ]);
  });

  test('rejects an unsupported catalog version', () {
    expect(
      () => parse(catalogJson.replaceFirst('"version": 1', '"version": 9')),
      throwsFormatException,
    );
  });

  test('skips sentences with empty text', () {
    expect(parse(catalogJson).documents.first.sections.first.sentences.length,
        1);
  });

  test('skips malformed documents but keeps valid ones', () {
    final json = catalogJson.replaceFirst('"id": "second-story"', '"id": 42');
    expect(parse(json).documents.length, 1);
  });
}
