import 'dart:convert';
import 'dart:io';
import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../sources/models/source_models.dart';

class DownloadedChapter {
  const DownloadedChapter({required this.serverUrl, required this.chapterId, required this.chapterName, required this.mangaTitle, required this.pages, required this.status, required this.updatedAt, this.error, this.sourceId, this.mangaId, this.sourceChapterId});
  final String serverUrl;
  final int chapterId;
  final String chapterName;
  final String mangaTitle;
  final List<String> pages;
  final String status;
  final DateTime updatedAt;
  final String? error;
  final String? sourceId;
  final String? mangaId;
  final String? sourceChapterId;
  bool get isComplete => status == 'complete' && pages.isNotEmpty && pages.every((path) => File(path).existsSync());

  factory DownloadedChapter.fromJson(Map<String, dynamic> json) => DownloadedChapter(
    serverUrl: json['serverUrl'] as String? ?? '',
    chapterId: int.tryParse(json['chapterId'].toString()) ?? 0,
    chapterName: json['chapterName'] as String? ?? 'Chapter',
    mangaTitle: json['mangaTitle'] as String? ?? 'Manga',
    pages: (json['pages'] as List<dynamic>? ?? const []).map((e) => e.toString()).toList(),
    status: json['status'] as String? ?? 'failed',
    updatedAt: DateTime.tryParse(json['updatedAt']?.toString() ?? '') ?? DateTime.fromMillisecondsSinceEpoch(0),
    error: json['error'] as String?,
    sourceId: json['sourceId'] as String?,
    mangaId: json['mangaId'] as String?,
    sourceChapterId: json['sourceChapterId'] as String?,
  );
  Map<String, dynamic> toJson() => {
    'serverUrl': serverUrl, 'chapterId': chapterId, 'chapterName': chapterName,
    'mangaTitle': mangaTitle, 'pages': pages, 'status': status,
    'updatedAt': updatedAt.toIso8601String(), 'error': error,
    'sourceId': sourceId, 'mangaId': mangaId, 'sourceChapterId': sourceChapterId,
  };
}

class ChapterDownloadStore {
  ChapterDownloadStore(this._preferences, {http.Client? client}) : _client = client ?? http.Client();
  static const storageKey = 'manga_kan_downloads_v1';
  final SharedPreferences _preferences;
  final http.Client _client;

  List<DownloadedChapter> loadAll() {
    final raw = _preferences.getString(storageKey);
    if (raw == null || raw.isEmpty) return const [];
    try { return (jsonDecode(raw) as List<dynamic>).map((item) => DownloadedChapter.fromJson(item as Map<String, dynamic>)).toList(); }
    catch (_) { return const []; }
  }

  DownloadedChapter? get(String serverUrl, int chapterId) {
    final key = _legacyKey(serverUrl, chapterId);
    for (final item in loadAll()) {
      if (item.sourceId == null && _legacyKey(item.serverUrl, item.chapterId) == key) return item;
    }
    return null;
  }

  DownloadedChapter? getForSource({required String sourceId, required String mangaId, required String chapterId}) {
    for (final item in loadAll()) {
      if (item.sourceId == sourceId && item.mangaId == mangaId && item.sourceChapterId == chapterId) return item;
    }
    return null;
  }

  Future<void> _write(List<DownloadedChapter> items) => _preferences.setString(storageKey, jsonEncode(items.map((e) => e.toJson()).toList()));

  Future<DownloadedChapter> downloadChapter({
    required String serverUrl, required int chapterId, required String chapterName,
    required String mangaTitle, required List<String> pageUrls,
    List<Map<String, String>> pageHeaders = const [],
    String? sourceId, String? mangaId, String? sourceChapterId,
    void Function(int completed, int total)? onProgress,
  }) async {
    if (pageUrls.isEmpty) throw StateError('The source returned no pages for this chapter.');
    final normalized = _normalize(serverUrl);
    final identity = sourceId == null ? '$normalized|$chapterId' : 'source|' + sourceId + '|' + (mangaId ?? '') + '|' + (sourceChapterId ?? '$chapterId');
    final directory = await getApplicationDocumentsDirectory();
    final folder = Directory(directory.path + '/Manga_kan/downloads/' + _safe(identity));
    if (await folder.exists()) await folder.delete(recursive: true);
    await folder.create(recursive: true);
    final savedPaths = <String>[];
    DownloadedChapter record = DownloadedChapter(serverUrl: normalized, chapterId: chapterId, chapterName: chapterName, mangaTitle: mangaTitle, pages: const [], status: 'downloading', updatedAt: DateTime.now(), sourceId: sourceId, mangaId: mangaId, sourceChapterId: sourceChapterId);
    await _upsert(record);
    try {
      for (var i = 0; i < pageUrls.length; i++) {
        final source = pageUrls[i];
        final uri = Uri.tryParse(source.startsWith('http://') || source.startsWith('https://') ? source : normalized + (source.startsWith('/') ? '' : '/') + source);
        if (uri == null || !uri.hasAuthority || (uri.scheme != 'http' && uri.scheme != 'https')) throw FormatException('Invalid page URL at page ' + (i + 1).toString() + '.');
        final headers = i < pageHeaders.length ? pageHeaders[i] : const <String, String>{};
        final response = await _client.get(uri, headers: headers).timeout(const Duration(seconds: 45));
        if (response.statusCode < 200 || response.statusCode >= 300 || response.bodyBytes.isEmpty) throw HttpException('Page ' + (i + 1).toString() + ' returned HTTP ' + response.statusCode.toString() + '.', uri: uri);
        final extension = _extension(response.headers['content-type']);
        final file = File(folder.path + '/page_' + (i + 1).toString().padLeft(4, '0') + '.' + extension);
        final temporary = File(file.path + '.part');
        await temporary.writeAsBytes(response.bodyBytes, flush: true);
        await temporary.rename(file.path);
        savedPaths.add(file.path);
        record = DownloadedChapter(serverUrl: normalized, chapterId: chapterId, chapterName: chapterName, mangaTitle: mangaTitle, pages: List.unmodifiable(savedPaths), status: 'downloading', updatedAt: DateTime.now(), sourceId: sourceId, mangaId: mangaId, sourceChapterId: sourceChapterId);
        await _upsert(record);
        onProgress?.call(i + 1, pageUrls.length);
      }
      record = DownloadedChapter(serverUrl: normalized, chapterId: chapterId, chapterName: chapterName, mangaTitle: mangaTitle, pages: List.unmodifiable(savedPaths), status: 'complete', updatedAt: DateTime.now(), sourceId: sourceId, mangaId: mangaId, sourceChapterId: sourceChapterId);
      await _upsert(record);
      return record;
    } catch (error) {
      record = DownloadedChapter(serverUrl: normalized, chapterId: chapterId, chapterName: chapterName, mangaTitle: mangaTitle, pages: List.unmodifiable(savedPaths), status: 'failed', updatedAt: DateTime.now(), error: error.toString(), sourceId: sourceId, mangaId: mangaId, sourceChapterId: sourceChapterId);
      await _upsert(record);
      rethrow;
    }
  }

  Future<DownloadedChapter> downloadSourceChapter({
    required String sourceId, required String mangaId, required String chapterId,
    required String chapterName, required String mangaTitle, required List<PageImage> pageImages,
    void Function(int completed, int total)? onProgress,
  }) {
    if (pageImages.isEmpty) throw StateError('The source returned no pages for this chapter.');
    return downloadChapter(
      serverUrl: 'source://' + sourceId, chapterId: 0, chapterName: chapterName, mangaTitle: mangaTitle,
      pageUrls: pageImages.map((page) => page.url.toString()).toList(growable: false),
      pageHeaders: pageImages.map((page) => page.headers).toList(growable: false),
      sourceId: sourceId, mangaId: mangaId, sourceChapterId: chapterId, onProgress: onProgress,
    );
  }

  Future<List<DownloadedChapter>> recoverInterruptedDownloads() async {
    for (final item in loadAll()) {
      if (item.status != 'downloading') continue;
      await _upsert(DownloadedChapter(
        serverUrl: item.serverUrl, chapterId: item.chapterId, chapterName: item.chapterName,
        mangaTitle: item.mangaTitle, pages: item.pages.where((path) => File(path).existsSync()).toList(),
        status: 'failed', updatedAt: DateTime.now(),
        error: 'Download interrupted when Manga_kan was closed. Retry this chapter.',
        sourceId: item.sourceId, mangaId: item.mangaId, sourceChapterId: item.sourceChapterId,
      ));
    }
    return loadAll();
  }

  Future<void> _upsert(DownloadedChapter record) async {
    final key = _recordKey(record);
    final items = loadAll().where((item) => _recordKey(item) != key).toList();
    items.insert(0, record);
    await _write(items);
  }

  Future<void> remove(DownloadedChapter record) async {
    final key = _recordKey(record);
    await _write(loadAll().where((item) => _recordKey(item) != key).toList());
    final directory = await getApplicationDocumentsDirectory();
    final identity = record.sourceId == null ? _legacyKey(record.serverUrl, record.chapterId) : 'source|' + record.sourceId! + '|' + (record.mangaId ?? '') + '|' + (record.sourceChapterId ?? '');
    final folder = Directory(directory.path + '/Manga_kan/downloads/' + _safe(identity));
    if (await folder.exists()) await folder.delete(recursive: true);
    if (record.sourceId == null) {
      final legacyFolder = Directory(directory.path + '/Manga_kan/downloads/' + _safe(_normalize(record.serverUrl)) + '_' + record.chapterId.toString());
      if (await legacyFolder.exists()) await legacyFolder.delete(recursive: true);
    }
  }

  String _recordKey(DownloadedChapter item) => item.sourceId == null ? _legacyKey(item.serverUrl, item.chapterId) : 'source|' + item.sourceId! + '|' + (item.mangaId ?? '') + '|' + (item.sourceChapterId ?? '');
  String _normalize(String value) => value.trim().replaceAll(RegExp(r'/+$'), '');
  String _legacyKey(String server, int id) => _normalize(server) + '|' + id.toString();
  String _safe(String value) => base64Url.encode(utf8.encode(value)).replaceAll('=', '');
  String _extension(String? contentType) {
    if (contentType?.contains('png') == true) return 'png';
    if (contentType?.contains('webp') == true) return 'webp';
    if (contentType?.contains('gif') == true) return 'gif';
    return 'jpg';
  }
  void close() => _client.close();
}
