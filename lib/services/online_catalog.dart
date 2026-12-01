import 'dart:convert';
import 'dart:typed_data';

import 'package:http/http.dart';

import '../data/online.dart';

/// A failed catalog fetch or download.
class OnlineCatalogException implements Exception {
  const OnlineCatalogException(this.message, {this.statusCode});

  final String message;
  final int? statusCode;

  @override
  String toString() => 'OnlineCatalogException: $message';
}

/// Fetches the shared-document catalog and the mp3 files it references.
class OnlineCatalogClient {
  OnlineCatalogClient({
    Client? client,
    this.baseUrl = 'https://termux.io.vn/catalog.json',
  }) : _client = client ?? Client();

  final Client _client;
  final String baseUrl;

  Future<Response> _get(Uri url) async {
    try {
      return await _client.get(url);
    } on Object catch (error) {
      throw OnlineCatalogException('$error');
    }
  }

  Future<OnlineCatalog> fetch() async {
    final response = await _get(Uri.parse(baseUrl));
    if (response.statusCode != 200) {
      throw OnlineCatalogException(
        'HTTP ${response.statusCode}',
        statusCode: response.statusCode,
      );
    }
    try {
      return OnlineCatalog.fromJson(jsonDecode(response.body));
    } on FormatException catch (error) {
      throw OnlineCatalogException(error.message);
    }
  }

  /// Raw bytes of one mp3, used when a document is downloaded for offline use.
  Future<Uint8List> download(String url) async {
    final response = await _get(Uri.parse(url));
    if (response.statusCode != 200) {
      throw OnlineCatalogException(
        'HTTP ${response.statusCode}',
        statusCode: response.statusCode,
      );
    }
    return response.bodyBytes;
  }
}
