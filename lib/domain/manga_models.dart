/// Normalized domain objects shared by native source adapters, the library,
/// downloads and reader. These types deliberately contain no source-specific
/// JSON or protobuf details.
class SManga {
  const SManga({
    required this.id,
    required this.sourceId,
    required this.title,
    this.url,
    this.description,
    this.coverUrl,
    this.author,
    this.artist,
    this.status,
    this.tags = const [],
  });

  final String id;
  final int sourceId;
  final String title;
  final String? url;
  final String? description;
  final String? coverUrl;
  final String? author;
  final String? artist;
  final String? status;
  final List<String> tags;

  SManga copyWith({
    String? title,
    String? url,
    String? description,
    String? coverUrl,
    String? author,
    String? artist,
    String? status,
    List<String>? tags,
  }) => SManga(
    id: id,
    sourceId: sourceId,
    title: title ?? this.title,
    url: url ?? this.url,
    description: description ?? this.description,
    coverUrl: coverUrl ?? this.coverUrl,
    author: author ?? this.author,
    artist: artist ?? this.artist,
    status: status ?? this.status,
    tags: tags ?? this.tags,
  );
}

class SChapter {
  const SChapter({
    required this.id,
    required this.mangaId,
    required this.sourceId,
    required this.name,
    this.chapterNumber,
    this.url,
    this.scanlator,
    this.language,
    this.uploadedAt,
    this.read = false,
    this.bookmarked = false,
    this.pageCount,
  });

  final String id;
  final String mangaId;
  final int sourceId;
  final String name;
  final double? chapterNumber;
  final String? url;
  final String? scanlator;
  final String? language;
  final DateTime? uploadedAt;
  final bool read;
  final bool bookmarked;
  final int? pageCount;

  SChapter copyWith({
    String? name,
    double? chapterNumber,
    String? url,
    String? scanlator,
    String? language,
    DateTime? uploadedAt,
    bool? read,
    bool? bookmarked,
    int? pageCount,
  }) => SChapter(
    id: id,
    mangaId: mangaId,
    sourceId: sourceId,
    name: name ?? this.name,
    chapterNumber: chapterNumber ?? this.chapterNumber,
    url: url ?? this.url,
    scanlator: scanlator ?? this.scanlator,
    language: language ?? this.language,
    uploadedAt: uploadedAt ?? this.uploadedAt,
    read: read ?? this.read,
    bookmarked: bookmarked ?? this.bookmarked,
    pageCount: pageCount ?? this.pageCount,
  );
}

class Page {
  const Page({
    required this.index,
    required this.imageUrl,
    this.thumbnailUrl,
    this.width,
    this.height,
    this.isDownloaded = false,
  });

  final int index;
  final String imageUrl;
  final String? thumbnailUrl;
  final int? width;
  final int? height;
  final bool isDownloaded;
}
