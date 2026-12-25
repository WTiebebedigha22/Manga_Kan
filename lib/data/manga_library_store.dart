import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import 'suwayomi_api.dart';

class SavedManga {
  const SavedManga({
    required this.id,
    required this.title,
    required this.serverUrl,
    this.author,
    this.thumbnailUrl,
    this.description,
    this.artist,
    this.status,
    this.genres = const [],
    this.sourceId,
    this.sourceMangaId,
  });

  final int id;
  final String title;
  final String serverUrl;
  final String? author;
  final String? thumbnailUrl;
  final String? description;
  final String? artist;
  final String? status;
  final List<String> genres;
  /// Stable provider identity for native sources; null for legacy server entries.
  final String? sourceId;
  /// Provider-owned manga identifier (may be non-numeric, e.g. a UUID).
  final String? sourceMangaId;

  factory SavedManga.fromManga(SourceManga manga, String serverUrl) => SavedManga(
    id: manga.id,
    title: manga.title,
    serverUrl: serverUrl,
    author: manga.author,
    thumbnailUrl: manga.thumbnailUrl,
    description: manga.description,
    artist: manga.artist,
    status: manga.status,
    genres: manga.genres,
  );

  factory SavedManga.fromJson(Map<String, dynamic> json) => SavedManga(
    id: int.parse(json['id'].toString()),
    title: json['title'] as String? ?? 'Untitled',
    serverUrl: json['serverUrl'] as String? ?? '',
    author: json['author'] as String?,
    thumbnailUrl: json['thumbnailUrl'] as String?,
    description: json['description'] as String?,
    artist: json['artist'] as String?,
    status: json['status']?.toString(),
    genres: (json['genres'] as List<dynamic>? ?? const []).map((e) => e.toString()).toList(),
    sourceId: json['sourceId'] as String?,
    sourceMangaId: json['sourceMangaId'] as String?,
  );

  Map<String, dynamic> toJson() => {
    'id': id,
    'title': title,
    'serverUrl': serverUrl,
    'author': author,
    'thumbnailUrl': thumbnailUrl,
    'description': description,
    'artist': artist,
    'status': status,
    'genres': genres,
    'sourceId': sourceId,
    'sourceMangaId': sourceMangaId,
  };

  SourceManga toSourceManga() => SourceManga(
    id: id,
    title: title,
    author: author,
    thumbnailUrl: thumbnailUrl,
    description: description,
    artist: artist,
    status: status,
    genres: genres,
    inLibrary: true,
  );
}

class MangaLibraryStore {
  MangaLibraryStore(this._preferences);

  static const storageKey = 'manga_kan_library_v1';
  final SharedPreferences _preferences;

  List<SavedManga> load() {
    final raw = _preferences.getString(storageKey);
    if (raw == null || raw.isEmpty) return const [];
    try {
      final decoded = jsonDecode(raw) as List<dynamic>;
      return decoded
          .map((item) => SavedManga.fromJson(item as Map<String, dynamic>))
          .toList();
    } catch (_) {
      return const [];
    }
  }

  Future<List<SavedManga>> save(SavedManga manga) async {
    final items = load().where((item) => !_sameIdentity(item, manga)).toList();
    items.insert(0, manga);
    await _persist(items);
    return items;
  }

  Future<List<SavedManga>> remove(SavedManga manga) async {
    final items = load()
        .where((item) => !_sameIdentity(item, manga))
        .toList();
    await _persist(items);
    return items;
  }

  bool _sameIdentity(SavedManga left, SavedManga right) {
    if (left.sourceId != null && right.sourceId != null &&
        left.sourceMangaId != null && right.sourceMangaId != null) {
      return left.sourceId == right.sourceId &&
          left.sourceMangaId == right.sourceMangaId;
    }
    return left.id == right.id && left.serverUrl == right.serverUrl;
  }

  Future<void> _persist(List<SavedManga> items) =>
      _preferences.setString(storageKey, jsonEncode(items.map((item) => item.toJson()).toList()));
}
