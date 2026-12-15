import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

class ReadingProgress {
  const ReadingProgress({
    required this.serverUrl,
    required this.chapterId,
    required this.chapterName,
    required this.mangaTitle,
    required this.pageIndex,
    required this.pageCount,
    required this.updatedAt,
  });

  final String serverUrl;
  final int chapterId;
  final String chapterName;
  final String mangaTitle;
  final int pageIndex;
  final int pageCount;
  final DateTime updatedAt;

  factory ReadingProgress.fromJson(Map<String, dynamic> json) => ReadingProgress(
        serverUrl: json['serverUrl'] as String? ?? '',
        chapterId: int.parse(json['chapterId'].toString()),
        chapterName: json['chapterName'] as String? ?? 'Chapter',
        mangaTitle: json['mangaTitle'] as String? ?? 'Manga',
        pageIndex: int.tryParse(json['pageIndex'].toString()) ?? 0,
        pageCount: int.tryParse(json['pageCount'].toString()) ?? 0,
        updatedAt: DateTime.tryParse(json['updatedAt']?.toString() ?? '') ?? DateTime.fromMillisecondsSinceEpoch(0),
      );

  Map<String, dynamic> toJson() => {
        'serverUrl': serverUrl,
        'chapterId': chapterId,
        'chapterName': chapterName,
        'mangaTitle': mangaTitle,
        'pageIndex': pageIndex,
        'pageCount': pageCount,
        'updatedAt': updatedAt.toIso8601String(),
      };
}

class ReadingProgressStore {
  ReadingProgressStore(this._preferences);

  static const storageKey = 'manga_kan_reading_progress_v1';
  final SharedPreferences _preferences;

  bool? get pageFlipEnabled => _preferences.getBool('manga_kan_page_flip_enabled');

  Future<void> setPageFlipEnabled(bool enabled) =>
      _preferences.setBool('manga_kan_page_flip_enabled', enabled);

  bool? get twoPageSpreadEnabled =>
      _preferences.getBool('manga_kan_two_page_spread_enabled');

  Future<void> setTwoPageSpreadEnabled(bool enabled) =>
      _preferences.setBool('manga_kan_two_page_spread_enabled', enabled);

  bool? get rightToLeftEnabled =>
      _preferences.getBool('manga_kan_right_to_left_enabled');

  Future<void> setRightToLeftEnabled(bool enabled) =>
      _preferences.setBool('manga_kan_right_to_left_enabled', enabled);

  List<ReadingProgress> loadAll() {
    final raw = _preferences.getString(storageKey);
    if (raw == null || raw.isEmpty) return const [];
    try {
      return (jsonDecode(raw) as List<dynamic>)
          .map((item) => ReadingProgress.fromJson(item as Map<String, dynamic>))
          .toList();
    } catch (_) {
      return const [];
    }
  }

  ReadingProgress? get(String serverUrl, int chapterId) {
    for (final item in loadAll()) {
      if (item.serverUrl == _normalize(serverUrl) && item.chapterId == chapterId) return item;
    }
    return null;
  }

  Future<void> save({
    required String serverUrl,
    required int chapterId,
    required String chapterName,
    required String mangaTitle,
    required int pageIndex,
    required int pageCount,
  }) async {
    final normalized = _normalize(serverUrl);
    final items = loadAll()
        .where((item) => item.serverUrl != normalized || item.chapterId != chapterId)
        .toList();
    items.insert(
      0,
      ReadingProgress(
        serverUrl: normalized,
        chapterId: chapterId,
        chapterName: chapterName,
        mangaTitle: mangaTitle,
        pageIndex: pageIndex.clamp(0, pageCount > 0 ? pageCount - 1 : 0).toInt(),
        pageCount: pageCount,
        updatedAt: DateTime.now(),
      ),
    );
    await _preferences.setString(storageKey, jsonEncode(items.map((item) => item.toJson()).toList()));
  }

  Future<void> remove(String serverUrl, int chapterId) async {
    final normalized = _normalize(serverUrl);
    final items = loadAll()
        .where((item) => item.serverUrl != normalized || item.chapterId != chapterId)
        .toList();
    await _preferences.setString(storageKey, jsonEncode(items.map((item) => item.toJson()).toList()));
  }

  String _normalize(String value) => value.trim().replaceAll(RegExp(r'/+$'), '');
}
