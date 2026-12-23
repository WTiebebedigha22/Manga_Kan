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
  const SourceManga({required this.id, required this.title, this.author, this.thumbnailUrl, this.description, this.artist, this.status, this.genres = const [], this.inLibrary = false});
  final int id;
  final String title;
  final String? author;
  final String? thumbnailUrl;
  final String? description;
  final String? artist;
  final String? status;
  final List<String> genres;
  final bool inLibrary;

  factory SourceManga.fromJson(Map<String, dynamic> json) => SourceManga(
    id: int.parse(json['id'].toString()),
    title: json['title'] as String? ?? 'Untitled',
    author: json['author'] as String?,
    thumbnailUrl: json['thumbnailUrl'] as String?,
    description: json['description'] as String?,
    artist: json['artist'] as String?,
    status: json['status']?.toString(),
    genres: (json['genre'] as List<dynamic>? ?? const []).map((e) => e.toString()).toList(),
    inLibrary: json['inLibrary'] as bool? ?? false,
  );
}

class MangaChapter {
  const MangaChapter({required this.id, required this.name, required this.chapterNumber, this.scanlator, this.uploadDate, this.pageCount = 0, this.isRead = false, this.isDownloaded = false});
  final int id;
  final String name;
  final double chapterNumber;
  final String? scanlator;
  final String? uploadDate;
  final int pageCount;
  final bool isRead;
  final bool isDownloaded;

  factory MangaChapter.fromJson(Map<String, dynamic> json) => MangaChapter(
    id: int.parse(json['id'].toString()),
    name: json['name'] as String? ?? 'Chapter',
    chapterNumber: double.tryParse(json['chapterNumber'].toString()) ?? 0,
    scanlator: json['scanlator'] as String?,
    uploadDate: json['uploadDate']?.toString(),
    pageCount: int.tryParse(json['pageCount'].toString()) ?? 0,
    isRead: json['isRead'] as bool? ?? false,
    isDownloaded: json['isDownloaded'] as bool? ?? false,
  );
}

class SourceMangaPage {
  const SourceMangaPage({required this.mangas, required this.hasNextPage});
  final List<SourceManga> mangas;
  final bool hasNextPage;
}

class MangaDetails {
  const MangaDetails({required this.manga, required this.chapters});
  final SourceManga manga;
  final List<MangaChapter> chapters;
}

class SuwayomiApi {
  SuwayomiApi({http.Client? client}) : _client = client ?? http.Client();
  final http.Client _client;

  Uri _endpoint(String baseUrl) {
    final base = Uri.parse(baseUrl.trim().replaceAll(RegExp(r'/+$'), ''));
    return base.resolve('/api/graphql');
  }

  Future<Map<String, dynamic>> _query(String baseUrl, String query, [Map<String, dynamic> variables = const {}]) async {
    final response = await _client.post(
      _endpoint(baseUrl),
      headers: const {'content-type': 'application/json', 'accept': 'application/json'},
      body: jsonEncode({'query': query, 'variables': variables}),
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

  Future<void> checkConnection(String baseUrl) async {
    await _query(baseUrl, 'query MangaKanConnectionCheck { __typename }');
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

  Future<List<SourceManga>> fetchPopularManga(String baseUrl, int sourceId) async =>
      (await fetchPopularMangaPage(baseUrl, sourceId)).mangas;

  Future<List<SourceManga>> searchSourceManga(String baseUrl, int sourceId, String search) async =>
      (await searchSourceMangaPage(baseUrl, sourceId, search)).mangas;

  Future<SourceMangaPage> fetchPopularMangaPage(String baseUrl, int sourceId, {int page = 1}) =>
      _fetchSourceMangaPage(baseUrl, sourceId, 'POPULAR', page: page);

  Future<SourceMangaPage> searchSourceMangaPage(String baseUrl, int sourceId, String search, {int page = 1}) =>
      _fetchSourceMangaPage(baseUrl, sourceId, 'SEARCH', search: search, page: page);

  Future<SourceMangaPage> _fetchSourceMangaPage(String baseUrl, int sourceId, String type, {String? search, int page = 1}) async {
    if (page < 1) throw ArgumentError.value(page, 'page', 'Page numbers start at 1.');
    const query = r'''
      mutation MangaKanSourceManga($source: LongString!, $type: FetchSourceMangaType!, $page: Int!, $query: String) {
        fetchSourceManga(input: { source: $source, type: $type, page: $page, query: $query }) {
          mangas { id title author thumbnailUrl description artist status genre inLibrary }
          hasNextPage
        }
      }
    ''';
    final data = await _query(baseUrl, query, {
      'source': sourceId.toString(),
      'type': type,
      'page': page,
      'query': search,
    });
    final payload = data['fetchSourceManga'] as Map<String, dynamic>? ?? const {};
    final mangas = payload['mangas'] as List<dynamic>? ?? const [];
    return SourceMangaPage(
      mangas: mangas.map((item) => SourceManga.fromJson(item as Map<String, dynamic>)).toList(),
      hasNextPage: payload['hasNextPage'] as bool? ?? false,
    );
  }

  Future<MangaDetails> fetchMangaDetails(String baseUrl, int mangaId) async {
    const query = r'''
      mutation MangaKanDetails($id: Int!) {
        fetchMangaAndChapters(input: { id: $id, fetchManga: true, fetchChapters: true }) {
          manga { id title author artist description genre status thumbnailUrl inLibrary }
          chapters { id name chapterNumber scanlator uploadDate pageCount isRead isDownloaded }
        }
      }
    ''';
    final data = await _query(baseUrl, query, {'id': mangaId});
    final payload = data['fetchMangaAndChapters'] as Map<String, dynamic>? ?? const {};
    final manga = payload['manga'] as Map<String, dynamic>?;
    if (manga == null) throw Exception('Suwayomi did not return manga details.');
    final chapters = payload['chapters'] as List<dynamic>? ?? const [];
    return MangaDetails(
      manga: SourceManga.fromJson(manga),
      chapters: chapters.map((item) => MangaChapter.fromJson(item as Map<String, dynamic>)).toList(),
    );
  }

  Future<List<String>> fetchChapterPages(String baseUrl, int chapterId) async {
    const query = r'''
      mutation MangaKanChapterPages($chapterId: Int!) {
        fetchChapterPages(input: { chapterId: $chapterId }) {
          pages
        }
      }
    ''';
    final data = await _query(baseUrl, query, {'chapterId': chapterId});
    final payload = data['fetchChapterPages'] as Map<String, dynamic>? ?? const {};
    return (payload['pages'] as List<dynamic>? ?? const []).map((page) => page.toString()).toList();
  }

  void close() => _client.close();
}
