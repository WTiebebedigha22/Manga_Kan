import 'dart:convert';

import 'package:http/http.dart' as http;

/// A source that Manga_kan can execute directly without a separate server.
abstract interface class MangaSourceAdapter {
  String get id;
  String get name;
  String get language;
  Uri get baseUri;

  Future<SourcePage> popular({int page = 1});
  Future<SourcePage> search(String query, {int page = 1});
  Future<DirectMangaDetails> details(String mangaId);
  Future<List<DirectChapter>> chapters(String mangaId, {int page = 1});
  Future<List<Uri>> pages(String chapterId);
}

class DirectManga {
  const DirectManga({
    required this.id,
    required this.title,
    this.description,
    this.coverUrl,
    this.status,
    this.author,
    this.tags = const [],
  });

  final String id;
  final String title;
  final String? description;
  final Uri? coverUrl;
  final String? status;
  final String? author;
  final List<String> tags;
}

class DirectChapter {
  const DirectChapter({
    required this.id,
    required this.name,
    this.number,
    this.language = 'en',
    this.publishedAt,
    this.scanlator,
  });

  final String id;
  final String name;
  final String? number;
  final String language;
  final DateTime? publishedAt;
  final String? scanlator;
}

class SourcePage {
  const SourcePage({required this.items, required this.hasNextPage});
  final List<DirectManga> items;
  final bool hasNextPage;
}

class DirectMangaDetails {
  const DirectMangaDetails({required this.manga, required this.chapters});
  final DirectManga manga;
  final List<DirectChapter> chapters;
}

/// Registry for first-party Dart adapters. No server URL or user-managed port
/// is required; each adapter talks to its source's supported public interface.
class MangaSourceRegistry {
  MangaSourceRegistry(Iterable<MangaSourceAdapter> adapters)
      : _adapters = {for (final adapter in adapters) adapter.id: adapter};

  final Map<String, MangaSourceAdapter> _adapters;

  List<MangaSourceAdapter> get all =>
      List.unmodifiable(_adapters.values);

  MangaSourceAdapter? operator [](String id) => _adapters[id];

  void register(MangaSourceAdapter adapter) {
    _adapters[adapter.id] = adapter;
  }
}

class SourceRequestException implements Exception {
  const SourceRequestException(this.message, {this.statusCode});
  final String message;
  final int? statusCode;

  @override
  String toString() => message;
}

/// Common JSON/HTTP helpers for source adapters.
abstract class JsonMangaSourceAdapter implements MangaSourceAdapter {
  JsonMangaSourceAdapter({http.Client? client})
      : client = client ?? http.Client();

  final http.Client client;

  Future<Map<String, dynamic>> getJson(
    Uri uri, {
    Map<String, String> headers = const {},
  }) async {
    final response = await client.get(
      uri,
      headers: {'accept': 'application/json', ...headers},
    ).timeout(const Duration(seconds: 25));

    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw SourceRequestException(
        '$name returned HTTP ${response.statusCode}.',
        statusCode: response.statusCode,
      );
    }

    final decoded = jsonDecode(response.body);
    if (decoded is! Map<String, dynamic>) {
      throw const SourceRequestException('The source returned invalid JSON.');
    }
    return decoded;
  }

  void close() => client.close();
}
