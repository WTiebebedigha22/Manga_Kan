import '../manga_source.dart';

/// MangaDex adapter using its public REST API. This is the first native
/// source; additional adapters can be registered without a Suwayomi server.
class MangaDexSource extends JsonMangaSourceAdapter {
  MangaDexSource({super.client, this.languageCode = 'en'});

  final String languageCode;

  @override
  String get id => 'mangadex';

  @override
  String get name => 'MangaDex';

  @override
  String get language => languageCode == 'ja' ? 'Japanese' : 'English';

  @override
  Uri get baseUri => Uri.https('api.mangadex.org', '/');

  Uri _mangaUri(Map<String, dynamic> query) =>
      Uri.https('api.mangadex.org', '/manga', query);

  @override
  Future<SourcePage> popular({int page = 1}) async {
    _validatePage(page);
    final offset = (page - 1) * 20;
    final json = await getJson(_mangaUri({
      'limit': '20',
      'offset': '$offset',
      'order[followedCount]': 'desc',
      'includes[]': 'cover_art',
      'availableTranslatedLanguage[]': languageCode,
      'contentRating[]': 'safe',
    }));
    return _parsePage(json);
  }

  /// Recently uploaded manga, ordered by latest upload activity.
  Future<SourcePage> latest({int page = 1}) async {
    _validatePage(page);
    final json = await getJson(_mangaUri({
      'limit': '20',
      'offset': '${(page - 1) * 20}',
      'order[latestUploadedAt]': 'desc',
      'includes[]': 'cover_art',
      'availableTranslatedLanguage[]': languageCode,
      'contentRating[]': ['safe', 'suggestive'],
    }));
    return _parsePage(json);
  }

  @override
  Future<SourcePage> search(String query, {int page = 1}) async {
    _validatePage(page);
    final trimmed = query.trim();
    if (trimmed.isEmpty) {
      return const SourcePage(items: [], hasNextPage: false);
    }
    final json = await getJson(_mangaUri({
      'title': trimmed,
      'limit': '20',
      'offset': '${(page - 1) * 20}',
      'order[relevance]': 'desc',
      'includes[]': 'cover_art',
      'availableTranslatedLanguage[]': languageCode,
      'contentRating[]': ['safe', 'suggestive'],
    }));
    return _parsePage(json);
  }

  @override
  Future<DirectMangaDetails> details(String mangaId) async {
    final json = await getJson(
      Uri.https('api.mangadex.org', '/manga/$mangaId', {
        'includes[]': 'cover_art',
      }),
    );
    final item = json['data'] as Map<String, dynamic>?;
    if (item == null) {
      throw const SourceRequestException('MangaDex returned no manga details.');
    }
    final manga = _parseManga(item);
    final chapterList = await chapters(mangaId);
    return DirectMangaDetails(manga: manga, chapters: chapterList);
  }

  @override
  Future<List<DirectChapter>> chapters(String mangaId, {int page = 1}) async {
    _validatePage(page);
    final json = await getJson(
      Uri.https('api.mangadex.org', '/manga/$mangaId/feed', {
        'limit': '100',
        'offset': '${(page - 1) * 100}',
        'order[chapter]': 'desc',
        'translatedLanguage[]': languageCode,
        'includes[]': 'scanlation_group',
        'includeEmptyPages': '0',
      }),
    );
    final data = json['data'] as List<dynamic>? ?? const [];
    return data
        .whereType<Map<String, dynamic>>()
        .map(_parseChapter)
        .toList(growable: false);
  }

  @override
  Future<List<Uri>> pages(String chapterId) async {
    final json = await getJson(
      Uri.https('api.mangadex.org', '/at-home/server/$chapterId'),
    );
    final chapter = json['chapter'] as Map<String, dynamic>?;
    if (chapter == null) {
      throw const SourceRequestException('MangaDex returned no chapter pages.');
    }
    final hash = chapter['hash']?.toString() ?? '';
    final files = chapter['data'] as List<dynamic>? ?? const [];
    if (hash.isEmpty || files.isEmpty) return const [];
    return files
        .map((file) => Uri.https(
              'uploads.mangadex.org',
              '/data/$hash/${Uri.encodeComponent(file.toString())}',
            ))
        .toList(growable: false);
  }

  SourcePage _parsePage(Map<String, dynamic> json) {
    final data = json['data'] as List<dynamic>? ?? const [];
    final total = (json['total'] as num?)?.toInt() ?? data.length;
    final offset = (json['offset'] as num?)?.toInt() ?? 0;
    final limit = (json['limit'] as num?)?.toInt() ?? 20;
    return SourcePage(
      items: data
          .whereType<Map<String, dynamic>>()
          .map(_parseManga)
          .toList(growable: false),
      hasNextPage: offset + data.length < total && data.length >= limit,
    );
  }

  DirectManga _parseManga(Map<String, dynamic> item) {
    final id = item['id']?.toString() ?? '';
    final attributes = item['attributes'] as Map<String, dynamic>? ?? {};
    final titleMap = attributes['title'] as Map<String, dynamic>? ?? {};
    final altTitles = attributes['altTitles'] as List<dynamic>? ?? const [];
    final title = titleMap['en']?.toString() ??
        (altTitles.isNotEmpty
            ? (altTitles.first as Map<String, dynamic>).values.first.toString()
            : 'Untitled');

    String? coverFile;
    final relationships = item['relationships'] as List<dynamic>? ?? const [];
    for (final relation in relationships.whereType<Map<String, dynamic>>()) {
      if (relation['type'] == 'cover_art') {
        coverFile = (relation['attributes'] as Map<String, dynamic>?)?['fileName']?.toString();
        break;
      }
    }

    final descriptionMap =
        attributes['description'] as Map<String, dynamic>? ?? {};
    final tags = (attributes['tags'] as List<dynamic>? ?? const [])
        .whereType<Map<String, dynamic>>()
        .map((tag) => (tag['attributes'] as Map<String, dynamic>?)?['name'])
        .whereType<Map<String, dynamic>>()
        .map((name) => name['en']?.toString() ?? '')
        .where((name) => name.isNotEmpty)
        .toList(growable: false);

    return DirectManga(
      id: id,
      title: title,
      description: descriptionMap['en']?.toString(),
      coverUrl: coverFile == null
          ? null
          : Uri.https(
              'uploads.mangadex.org',
              '/covers/$id/${Uri.encodeComponent(coverFile)}.256.jpg',
            ),
      status: attributes['status']?.toString(),
      tags: tags,
    );
  }

  DirectChapter _parseChapter(Map<String, dynamic> item) {
    final attributes = item['attributes'] as Map<String, dynamic>? ?? {};
    final relationships = item['relationships'] as List<dynamic>? ?? const [];
    String? group;
    for (final relation in relationships.whereType<Map<String, dynamic>>()) {
      if (relation['type'] == 'scanlation_group') {
        group = (relation['attributes'] as Map<String, dynamic>?)?['name']?.toString();
        if (group == null || group.isEmpty) {
          group = relation['id']?.toString();
        }
        break;
      }
    }
    return DirectChapter(
      id: item['id']?.toString() ?? '',
      name: attributes['title']?.toString() ?? 'Chapter',
      number: attributes['chapter']?.toString(),
      language: attributes['translatedLanguage']?.toString() ?? 'en',
      publishedAt: DateTime.tryParse(attributes['publishAt']?.toString() ?? ''),
      scanlator: group,
    );
  }

  void _validatePage(int page) {
    if (page < 1) throw ArgumentError.value(page, 'page', 'Page numbers start at 1.');
  }
}
