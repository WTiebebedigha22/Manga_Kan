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
    final items = load().where((item) => item.id != manga.id || item.serverUrl != manga.serverUrl).toList();
    items.insert(0, manga);
    await _persist(items);
    return items;
  }

  Future<List<SavedManga>> remove(SavedManga manga) async {
    final items = load()
        .where((item) => item.id != manga.id || item.serverUrl != manga.serverUrl)
        .toList();
    await _persist(items);
    return items;
  }

  Future<void> _persist(List<SavedManga> items) =>
      _preferences.setString(storageKey, jsonEncode(items.map((item) => item.toJson()).toList()));
}
