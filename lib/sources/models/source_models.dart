/// Typed, platform-neutral models shared by every Manga_kan source.
class MangaCard {
  const MangaCard({required this.sourceId, required this.id, required this.title, this.coverUrl, this.author, this.description, this.status, this.tags = const [], this.language});
  final String sourceId;
  final String id;
  final String title;
  final Uri? coverUrl;
  final String? author;
  final String? description;
  final String? status;
  final List<String> tags;
  final String? language;

  factory MangaCard.fromMap(Map<Object?, Object?> map) => MangaCard(
    sourceId: map['sourceId']?.toString() ?? '',
    id: map['id']?.toString() ?? '',
    title: map['title']?.toString() ?? 'Untitled',
    coverUrl: Uri.tryParse(map['coverUrl']?.toString() ?? ''),
    author: map['author']?.toString(),
    description: map['description']?.toString(),
    status: map['status']?.toString(),
    tags: (map['tags'] as List<Object?>? ?? const []).map((v) => v.toString()).toList(growable: false),
    language: map['language']?.toString(),
  );
  Map<String, Object?> toMap() => {'sourceId': sourceId, 'id': id, 'title': title, 'coverUrl': coverUrl?.toString(), 'author': author, 'description': description, 'status': status, 'tags': tags, 'language': language};
}

class MangaDetails {
  const MangaDetails({required this.manga, this.alternativeTitles = const [], this.synopsis, this.tags = const [], this.status, this.author, this.artist, this.chapters = const []});
  final MangaCard manga;
  final List<String> alternativeTitles;
  final String? synopsis;
  final List<String> tags;
  final String? status;
  final String? author;
  final String? artist;
  final List<ChapterInfo> chapters;
}

class ChapterInfo {
  const ChapterInfo({required this.sourceId, required this.mangaId, required this.id, required this.name, this.number, this.language, this.scanlator, this.publishedAt, this.pageCount});
  final String sourceId;
  final String mangaId;
  final String id;
  final String name;
  final String? number;
  final String? language;
  final String? scanlator;
  final DateTime? publishedAt;
  final int? pageCount;

  factory ChapterInfo.fromMap(Map<Object?, Object?> map) => ChapterInfo(
    sourceId: map['sourceId']?.toString() ?? '',
    mangaId: map['mangaId']?.toString() ?? '',
    id: map['id']?.toString() ?? '',
    name: map['name']?.toString() ?? 'Chapter',
    number: map['number']?.toString(),
    language: map['language']?.toString(),
    scanlator: map['scanlator']?.toString(),
    publishedAt: DateTime.tryParse(map['publishedAt']?.toString() ?? ''),
    pageCount: (map['pageCount'] as num?)?.toInt(),
  );
  Map<String, Object?> toMap() => {'sourceId': sourceId, 'mangaId': mangaId, 'id': id, 'name': name, 'number': number, 'language': language, 'scanlator': scanlator, 'publishedAt': publishedAt?.toIso8601String(), 'pageCount': pageCount};
}

/// Page request headers are preserved end-to-end to support Referer, User-Agent
/// and source-scoped cookies required by some image hosts.
class PageImage {
  const PageImage({required this.url, this.headers = const {}, this.index});
  final Uri url;
  final Map<String, String> headers;
  final int? index;

  factory PageImage.fromMap(Map<Object?, Object?> map) {
    final raw = map['headers'];
    final headers = raw is Map ? raw.map((k, v) => MapEntry(k.toString(), v.toString())) : const <String, String>{};
    return PageImage(url: Uri.parse(map['url'] as String), headers: Map.unmodifiable(headers), index: (map['index'] as num?)?.toInt());
  }
  Map<String, Object?> toMap() => {'url': url.toString(), 'headers': headers, 'index': index};
}

class SourcePage {
  const SourcePage({required this.items, required this.hasNextPage});
  final List<MangaCard> items;
  final bool hasNextPage;
}

class ExtensionSourceDescriptor {
  const ExtensionSourceDescriptor({required this.id, required this.name, required this.language, this.supportsLatest = true});
  final String id;
  final String name;
  final String language;
  final bool supportsLatest;

  factory ExtensionSourceDescriptor.fromMap(Map<Object?, Object?> map) => ExtensionSourceDescriptor(
    id: map['id']?.toString() ?? '',
    name: map['name']?.toString() ?? 'Unknown source',
    language: map['language']?.toString() ?? '',
    supportsLatest: map['supportsLatest'] != false,
  );
}

class ExtensionDescriptor {
  const ExtensionDescriptor({required this.packageName, required this.name, required this.version, required this.status, this.language = '', this.signingFingerprint, this.reason, this.sourceIds = const [], this.sources = const [], this.extensionLibVersion, this.sourceClass, this.runtimeSupported = false});
  final String packageName;
  final String name;
  final String version;
  /// catalogue, installed, enabled, trusted, untrusted, incompatible, or failed.
  final String status;
  final String language;
  final String? signingFingerprint;
  final String? reason;
  final List<String> sourceIds;
  final List<ExtensionSourceDescriptor> sources;
  final String? extensionLibVersion;
  final String? sourceClass;
  final bool runtimeSupported;

  factory ExtensionDescriptor.fromMap(Map<Object?, Object?> map) => ExtensionDescriptor(
    packageName: map['packageName']?.toString() ?? '',
    name: map['name']?.toString() ?? 'Unknown extension',
    version: map['version']?.toString() ?? '',
    status: map['status']?.toString() ?? 'installed',
    language: map['language']?.toString() ?? '',
    signingFingerprint: map['signingFingerprint']?.toString(),
    reason: map['reason']?.toString(),
    sourceIds: (map['sourceIds'] as List<Object?>? ?? const []).map((v) => v.toString()).toList(growable: false),
    sources: (map['sources'] as List<Object?>? ?? const []).whereType<Map>().map((v) => ExtensionSourceDescriptor.fromMap(v.cast<Object?, Object?>())).toList(growable: false),
    extensionLibVersion: map['extensionLibVersion']?.toString(),
    sourceClass: map['sourceClass']?.toString(),
    runtimeSupported: map['runtimeSupported'] == true,
  );
}

class SourceFailure {
  const SourceFailure({required this.sourceId, required this.error});
  final String sourceId;
  final Object error;
}

class AggregatedSourceResult<T> {
  const AggregatedSourceResult({required this.items, required this.failures});
  final List<T> items;
  final List<SourceFailure> failures;
}
