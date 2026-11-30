import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart';
import 'package:http/testing.dart';
import 'package:vieneu_app/services/online_catalog.dart';

const body = '{"version":1,"documents":[{"id":"a","title":"A","sections":[]}]}';

void main() {
  test('fetch parses a successful catalog response', () async {
    final client = OnlineCatalogClient(
      baseUrl: 'https://example.test/catalog.json',
      client: MockClient((request) async {
        expect(request.url.toString(), 'https://example.test/catalog.json');
        return Response(body, 200);
      }),
    );
    final catalog = await client.fetch();
    expect(catalog.documents.single.id, 'a');
  });

  test('fetch throws an exception carrying the status code on HTTP failure',
      () async {
    final client = OnlineCatalogClient(
      client: MockClient((_) async => Response('nope', 503)),
    );
    try {
      await client.fetch();
      fail('expected an exception');
    } on OnlineCatalogException catch (error) {
      expect(error.statusCode, 503);
      expect(error.message, contains('503'));
    }
  });

  test('fetch throws an exception on malformed JSON', () async {
    final client = OnlineCatalogClient(
      client: MockClient((_) async => Response('{broken', 200)),
    );
    expect(client.fetch(), throwsA(isA<OnlineCatalogException>()));
  });

  test('fetch wraps transport errors', () async {
    final client = OnlineCatalogClient(
      client: MockClient((_) async => throw StateError('offline')),
    );
    expect(client.fetch(), throwsA(isA<OnlineCatalogException>()));
  });

  test('download returns the mp3 bytes from the URL', () async {
    final bytes = Uint8List.fromList(utf8.encode('mp3-data'));
    final client = OnlineCatalogClient(
      client: MockClient((request) async {
        expect(request.url.toString(),
            'https://termux.io.vn/assets/audio/a/000.mp3');
        return Response.bytes(bytes, 200);
      }),
    );
    final result = await client.download(
        'https://termux.io.vn/assets/audio/a/000.mp3');
    expect(result, bytes);
  });
}
