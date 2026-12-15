import 'dart:convert';

import 'package:http/http.dart' as http;

class MangaSource {
  const MangaSource({required this.id, required this.name, required this.lang, required this.displayName, required this.supportsLatest});
  final int id;
  final String name;
  final String lang;
  final String displayName;
  final bool supportsLatest;

  factory MangaSource.fromJson(Map<String, dynamic> json) => MangaSource(
    id: int.parse(json['id'].toString()),
    name: json['name'] as String? ?? 'Unknown source',
    lang: json['lang'] as String? ?? 'unknown',
    displayName: json['displayName'] as String? ?? json['name'] as String? ?? 'Unknown source',
    supportsLatest: json['supportsLatest'] as bool? ?? false,
  );
}

class SourceManga {
  const SourceManga({required this.id, required this.title, this.author});
  final int id;
  final String title;
  final String? author;

  factory SourceManga.fromJson(Map<String, dynamic> json) => SourceManga(
    id: (json['id'] as num).toInt(),
    title: json['title'] as String? ?? 'Untitled',
    author: json['author'] as String?,
  );
}

class SuwayomiApi {
  SuwayomiApi({http.Client? client}) : _client = client ?? http.Client();
  final http.Client _client;

  Uri _endpoint(String baseUrl) {
    final base = Uri.parse(baseUrl.trim().replaceAll(RegExp(r'/+$'), ''));
    return base.resolve('/api/graphql');
  }

  Future<Map<String, dynamic>> _query(String baseUrl, String query) async {
    final response = await _client.post(
      _endpoint(baseUrl),
      headers: const {'content-type': 'application/json', 'accept': 'application/json'},
      body: jsonEncode({'query': query}),
    ).timeout(const Duration(seconds: 20));
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw Exception('Suwayomi returned HTTP ${response.statusCode}.');
    }
    final decoded = jsonDecode(response.body) as Map<String, dynamic>;
    final errors = decoded['errors'] as List<dynamic>?;
    if (errors != null && errors.isNotEmpty) {
      final message = (errors.first as Map<String, dynamic>)['message'] ?? 'Unknown GraphQL error';
      throw Exception(message);
    }
    return decoded['data'] as Map<String, dynamic>? ?? const {};
  }

  Future<List<MangaSource>> getSources(String baseUrl) async {
    const query = r'''
      query MangaKanSources {
        sources(first: 500) {
          totalCount
          nodes { id name lang displayName supportsLatest }
        }
      }
    ''';
    final data = await _query(baseUrl, query);
    final nodes = (data['sources'] as Map<String, dynamic>?)?['nodes'] as List<dynamic>? ?? const [];
    return nodes.map((item) => MangaSource.fromJson(item as Map<String, dynamic>)).toList();
  }

  Future<List<SourceManga>> fetchPopularManga(String baseUrl, int sourceId) async {
    final query = '''
      mutation MangaKanPopular {
        fetchSourceManga(input: { source: "$sourceId", type: POPULAR, page: 1 }) {
          mangas { id title author }
          hasNextPage
        }
      }
    ''';
    final data = await _query(baseUrl, query);
    final payload = data['fetchSourceManga'] as Map<String, dynamic>? ?? const {};
    final mangas = payload['mangas'] as List<dynamic>? ?? const [];
    return mangas.map((item) => SourceManga.fromJson(item as Map<String, dynamic>)).toList();
  }

  void close() => _client.close();
}
