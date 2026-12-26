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
    this.sourceId,
    this.mangaId,
    this.sourceChapterId,
  });

  final String serverUrl;
  final int chapterId;
  final String chapterName;
  final String mangaTitle;
  final int pageIndex;
  final int pageCount;
  final DateTime updatedAt;
  final String? sourceId;
  final String? mangaId;
  final String? sourceChapterId;

  factory ReadingProgress.fromJson(Map<String, dynamic> json) => ReadingProgress(
    serverUrl: json['serverUrl'] as String? ?? '',
    chapterId: int.tryParse(json['chapterId'].toString()) ?? 0,
    chapterName: json['chapterName'] as String? ?? 'Chapter',
    mangaTitle: json['mangaTitle'] as String? ?? 'Manga',
    pageIndex: int.tryParse(json['pageIndex'].toString()) ?? 0,
    pageCount: int.tryParse(json['pageCount'].toString()) ?? 0,
    updatedAt: DateTime.tryParse(json['updatedAt']?.toString() ?? '') ?? DateTime.fromMillisecondsSinceEpoch(0),
    sourceId: json['sourceId'] as String?,
    mangaId: json['mangaId'] as String?,
    sourceChapterId: json['sourceChapterId'] as String?,
  );

  Map<String, dynamic> toJson() => {
    'serverUrl': serverUrl, 'chapterId': chapterId, 'chapterName': chapterName,
    'mangaTitle': mangaTitle, 'pageIndex': pageIndex, 'pageCount': pageCount,
    'updatedAt': updatedAt.toIso8601String(), 'sourceId': sourceId,
    'mangaId': mangaId, 'sourceChapterId': sourceChapterId,
  };
}

class ReadingProgressStore {
  ReadingProgressStore(this._preferences);
  static const storageKey = 'manga_kan_reading_progress_v1';
  final SharedPreferences _preferences;

  bool? get pageFlipEnabled => _preferences.getBool('manga_kan_page_flip_enabled');
  Future<void> setPageFlipEnabled(bool enabled) => _preferences.setBool('manga_kan_page_flip_enabled', enabled);
  bool? get twoPageSpreadEnabled => _preferences.getBool('manga_kan_two_page_spread_enabled');
  Future<void> setTwoPageSpreadEnabled(bool enabled) => _preferences.setBool('manga_kan_two_page_spread_enabled', enabled);
  bool? get rightToLeftEnabled => _preferences.getBool('manga_kan_right_to_left_enabled');
  Future<void> setRightToLeftEnabled(bool enabled) => _preferences.setBool('manga_kan_right_to_left_enabled', enabled);

  List<ReadingProgress> loadAll() {
    final raw = _preferences.getString(storageKey);
    if (raw == null || raw.isEmpty) return const [];
    try {
      return (jsonDecode(raw) as List<dynamic>)
          .map((item) => ReadingProgress.fromJson(item as Map<String, dynamic>)).toList();
    } catch (_) { return const []; }
  }

  /// Returns one most-recent chapter record per manga, so the Discover shelf
  /// represents manga history rather than repeating every chapter.
  List<ReadingProgress> loadRecentManga() {
    final latestByManga = <String, ReadingProgress>{};
    for (final item in loadAll()) {
      final identity = item.sourceId != null && item.mangaId != null
          ? '${item.sourceId}|${item.mangaId}'
          : '${_normalize(item.serverUrl)}|${item.mangaTitle.trim().toLowerCase()}';
      final existing = latestByManga[identity];
      if (existing == null || item.updatedAt.isAfter(existing.updatedAt)) {
        latestByManga[identity] = item;
      }
    }
    final recent = latestByManga.values.toList()
      ..sort((a, b) => b.updatedAt.compareTo(a.updatedAt));
    return List.unmodifiable(recent);
  }

  ReadingProgress? get(String serverUrl, int chapterId) {
    for (final item in loadAll()) {
      if (item.sourceId == null && item.serverUrl == _normalize(serverUrl) && item.chapterId == chapterId) return item;
    }
    return null;
  }

  /// Source-aware lookup. IDs remain strings because extension source IDs are
  /// not guaranteed to be numeric.
  ReadingProgress? getForSource({required String sourceId, required String mangaId, required String chapterId}) {
    for (final item in loadAll()) {
      if (item.sourceId == sourceId && item.mangaId == mangaId && item.sourceChapterId == chapterId) return item;
    }
    return null;
  }

  Future<void> save({
    required String serverUrl, required int chapterId, required String chapterName,
    required String mangaTitle, required int pageIndex, required int pageCount,
  }) async {
    final normalized = _normalize(serverUrl);
    final items = loadAll().where((item) => item.sourceId != null || item.serverUrl != normalized || item.chapterId != chapterId).toList();
    items.insert(0, ReadingProgress(
      serverUrl: normalized, chapterId: chapterId, chapterName: chapterName,
      mangaTitle: mangaTitle, pageIndex: _clampPage(pageIndex, pageCount),
      pageCount: pageCount, updatedAt: DateTime.now(),
    ));
    await _persist(items);
  }

  Future<void> saveForSource({
    required String sourceId, required String mangaId, required String chapterId,
    required String chapterName, required String mangaTitle,
    required int pageIndex, required int pageCount,
  }) async {
    final items = loadAll().where((item) =>
      item.sourceId != sourceId || item.mangaId != mangaId || item.sourceChapterId != chapterId).toList();
    items.insert(0, ReadingProgress(
      serverUrl: 'source://$sourceId', chapterId: 0, chapterName: chapterName,
      mangaTitle: mangaTitle, pageIndex: _clampPage(pageIndex, pageCount),
      pageCount: pageCount, updatedAt: DateTime.now(),
      sourceId: sourceId, mangaId: mangaId, sourceChapterId: chapterId,
    ));
    await _persist(items);
  }

  Future<void> remove(String serverUrl, int chapterId) async {
    final normalized = _normalize(serverUrl);
    await _persist(loadAll().where((item) =>
      item.sourceId != null || item.serverUrl != normalized || item.chapterId != chapterId).toList());
  }

  Future<void> removeForSource({required String sourceId, required String mangaId, required String chapterId}) async {
    await _persist(loadAll().where((item) =>
      item.sourceId != sourceId || item.mangaId != mangaId || item.sourceChapterId != chapterId).toList());
  }

  Future<void> _persist(List<ReadingProgress> items) =>
      _preferences.setString(storageKey, jsonEncode(items.map((item) => item.toJson()).toList()));
  int _clampPage(int page, int count) => page.clamp(0, count > 0 ? count - 1 : 0).toInt();
  String _normalize(String value) => value.trim().replaceAll(RegExp(r'/+$'), '');
}
