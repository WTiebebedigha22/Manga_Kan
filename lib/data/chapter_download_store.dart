import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

class DownloadedChapter {
  const DownloadedChapter({
    required this.serverUrl,
    required this.chapterId,
    required this.chapterName,
    required this.mangaTitle,
    required this.pages,
    required this.status,
    required this.updatedAt,
    this.error,
  });

  final String serverUrl;
  final int chapterId;
  final String chapterName;
  final String mangaTitle;
  final List<String> pages;
  final String status;
  final DateTime updatedAt;
  final String? error;

  bool get isComplete => status == 'complete' && pages.isNotEmpty && pages.every((path) => File(path).existsSync());

  factory DownloadedChapter.fromJson(Map<String, dynamic> json) => DownloadedChapter(
        serverUrl: json['serverUrl'] as String? ?? '',
        chapterId: int.parse(json['chapterId'].toString()),
        chapterName: json['chapterName'] as String? ?? 'Chapter',
        mangaTitle: json['mangaTitle'] as String? ?? 'Manga',
        pages: (json['pages'] as List<dynamic>? ?? const []).map((e) => e.toString()).toList(),
        status: json['status'] as String? ?? 'failed',
        updatedAt: DateTime.tryParse(json['updatedAt']?.toString() ?? '') ?? DateTime.fromMillisecondsSinceEpoch(0),
        error: json['error'] as String?,
      );

  Map<String, dynamic> toJson() => {
        'serverUrl': serverUrl,
        'chapterId': chapterId,
        'chapterName': chapterName,
        'mangaTitle': mangaTitle,
        'pages': pages,
        'status': status,
        'updatedAt': updatedAt.toIso8601String(),
        'error': error,
      };
}

class ChapterDownloadStore {
  ChapterDownloadStore(this._preferences, {http.Client? client})
      : _client = client ?? http.Client();

  static const storageKey = 'manga_kan_downloads_v1';
  final SharedPreferences _preferences;
  final http.Client _client;

  List<DownloadedChapter> loadAll() {
    final raw = _preferences.getString(storageKey);
    if (raw == null || raw.isEmpty) return const [];
    try {
      return (jsonDecode(raw) as List<dynamic>)
          .map((item) => DownloadedChapter.fromJson(item as Map<String, dynamic>))
          .toList();
    } catch (_) {
      return const [];
    }
  }

  DownloadedChapter? get(String serverUrl, int chapterId) {
    final key = _key(serverUrl, chapterId);
    for (final item in loadAll()) {
      if (_key(item.serverUrl, item.chapterId) == key) return item;
    }
    return null;
  }

  Future<void> _write(List<DownloadedChapter> items) async {
    await _preferences.setString(storageKey, jsonEncode(items.map((e) => e.toJson()).toList()));
  }

  Future<DownloadedChapter> downloadChapter({
    required String serverUrl,
    required int chapterId,
    required String chapterName,
    required String mangaTitle,
    required List<String> pageUrls,
    void Function(int completed, int total)? onProgress,
  }) async {
    if (pageUrls.isEmpty) throw StateError('The server returned no pages for this chapter.');
    final normalized = _normalize(serverUrl);
    final directory = await getApplicationDocumentsDirectory();
    final folder = Directory('${directory.path}/Manga_kan/downloads/${_safe(normalized)}_${chapterId}');
    if (await folder.exists()) await folder.delete(recursive: true);
    await folder.create(recursive: true);
    final savedPaths = <String>[];
    var record = DownloadedChapter(
      serverUrl: normalized,
      chapterId: chapterId,
      chapterName: chapterName,
      mangaTitle: mangaTitle,
      pages: const [],
      status: 'downloading',
      updatedAt: DateTime.now(),
    );
    await _upsert(record);
    try {
      for (var i = 0; i < pageUrls.length; i++) {
        final source = pageUrls[i];
        final uri = Uri.tryParse(source.startsWith('http://') || source.startsWith('https://')
            ? source
            : '$normalized${source.startsWith('/') ? '' : '/'}$source');
        if (uri == null || !uri.hasAuthority || (uri.scheme != 'http' && uri.scheme != 'https')) {
          throw FormatException('Invalid page URL at page ${i + 1}.');
        }
        final response = await _client.get(uri).timeout(const Duration(seconds: 45));
        if (response.statusCode < 200 || response.statusCode >= 300 || response.bodyBytes.isEmpty) {
          throw HttpException('Page ${i + 1} returned HTTP ${response.statusCode}.', uri: uri);
        }
        final extension = _extension(response.headers['content-type']);
        final file = File('${folder.path}/page_${(i + 1).toString().padLeft(4, '0')}.$extension');
        final temporary = File('${file.path}.part');
        await temporary.writeAsBytes(response.bodyBytes, flush: true);
        await temporary.rename(file.path);
        savedPaths.add(file.path);
        record = DownloadedChapter(
          serverUrl: normalized,
          chapterId: chapterId,
          chapterName: chapterName,
          mangaTitle: mangaTitle,
          pages: List.unmodifiable(savedPaths),
          status: 'downloading',
          updatedAt: DateTime.now(),
        );
        await _upsert(record);
        onProgress?.call(i + 1, pageUrls.length);
      }
      record = DownloadedChapter(
        serverUrl: normalized,
        chapterId: chapterId,
        chapterName: chapterName,
        mangaTitle: mangaTitle,
        pages: List.unmodifiable(savedPaths),
        status: 'complete',
        updatedAt: DateTime.now(),
      );
      await _upsert(record);
      return record;
    } catch (error) {
      record = DownloadedChapter(
        serverUrl: normalized,
        chapterId: chapterId,
        chapterName: chapterName,
        mangaTitle: mangaTitle,
        pages: List.unmodifiable(savedPaths),
        status: 'failed',
        updatedAt: DateTime.now(),
        error: error.toString(),
      );
      await _upsert(record);
      rethrow;
    }
  }

  Future<List<DownloadedChapter>> recoverInterruptedDownloads() async {
    final recovered = <DownloadedChapter>[];
    for (final item in loadAll()) {
      if (item.status != 'downloading') continue;
      final failed = DownloadedChapter(
        serverUrl: item.serverUrl,
        chapterId: item.chapterId,
        chapterName: item.chapterName,
        mangaTitle: item.mangaTitle,
        pages: item.pages.where((path) => File(path).existsSync()).toList(),
        status: 'failed',
        updatedAt: DateTime.now(),
        error: 'Download interrupted when Manga_kan was closed. Retry to download this chapter again.',
      );
      await _upsert(failed);
      recovered.add(failed);
    }
    return loadAll();
  }

  Future<void> _upsert(DownloadedChapter record) async {
    final key = _key(record.serverUrl, record.chapterId);
    final items = loadAll().where((e) => _key(e.serverUrl, e.chapterId) != key).toList();
    items.insert(0, record);
    await _write(items);
  }

  Future<void> remove(DownloadedChapter record) async {
    final key = _key(record.serverUrl, record.chapterId);
    final items = loadAll().where((e) => _key(e.serverUrl, e.chapterId) != key).toList();
    await _write(items);
    final directory = await getApplicationDocumentsDirectory();
    final folder = Directory('${directory.path}/Manga_kan/downloads/${_safe(record.serverUrl)}_${record.chapterId}');
    if (await folder.exists()) await folder.delete(recursive: true);
  }

  String _normalize(String value) => value.trim().replaceAll(RegExp(r'/+$'), '');
  String _key(String server, int id) => '${_normalize(server)}|$id';
  String _safe(String value) => base64Url.encode(utf8.encode(value)).replaceAll('=', '');
  String _extension(String? contentType) {
    if (contentType?.contains('png') == true) return 'png';
    if (contentType?.contains('webp') == true) return 'webp';
    if (contentType?.contains('gif') == true) return 'gif';
    return 'jpg';
  }

  void close() => _client.close();
}
