import 'dart:convert';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import 'models/source_models.dart';
import 'source_adapter.dart';

/// Portable data-only source definition. It never executes downloaded code.
class DeclarativeSourceAdapter implements SourceAdapter {
  DeclarativeSourceAdapter._(this.manifest, {http.Client? client}) : _client = client ?? http.Client();
  static const format = 'mangakan-source-v1';
  static const storageKey = 'manga_kan.installed_source_packs';
  final Map<String, dynamic> manifest;
  final http.Client _client;

  factory DeclarativeSourceAdapter.fromJson(String raw) {
    final value = jsonDecode(raw);
    if (value is! Map<String, dynamic> || value['format'] != format) throw const FormatException('Unsupported source package format.');
    final base = Uri.tryParse(value['baseUrl']?.toString() ?? '');
    final endpoints = value['endpoints'];
    if ((value['id']?.toString().trim().isEmpty ?? true) || (value['name']?.toString().trim().isEmpty ?? true) ||
        base == null || base.scheme != 'https' || endpoints is! Map<String, dynamic>) {
      throw const FormatException('Source package requires id, name, HTTPS baseUrl and endpoints.');
    }
    for (final key in ['popular', 'search', 'details', 'chapters', 'pages']) {
      if (endpoints[key] is! Map<String, dynamic> || (endpoints[key]['path']?.toString().isEmpty ?? true)) {
        throw FormatException('Missing $key endpoint.');
      }
    }
    return DeclarativeSourceAdapter._(value);
  }

  static Future<void> installFromUrl(String url, {http.Client? client}) async {
    final uri = Uri.tryParse(url);
    if (uri == null || uri.scheme != 'https' || uri.host.isEmpty) throw const FormatException('Package URL must use HTTPS.');
    final c = client ?? http.Client();
    try {
      final response = await c.get(uri).timeout(const Duration(seconds: 25));
      if (response.statusCode != 200) throw StateError('Download failed (HTTP ' + response.statusCode.toString() + ').');
      final adapter = DeclarativeSourceAdapter.fromJson(response.body);
      final prefs = await SharedPreferences.getInstance();
      final packs = prefs.getStringList(storageKey) ?? <String>[];
      final encoded = jsonEncode(adapter.manifest);
      final index = packs.indexWhere((raw) { try { return jsonDecode(raw)['id'] == adapter.id; } catch (_) { return false; } });
      if (index < 0) { packs.add(encoded); } else { packs[index] = encoded; }
      await prefs.setStringList(storageKey, packs);
    } finally { if (client == null) c.close(); }
  }

  static Future<List<DeclarativeSourceAdapter>> loadInstalled() async {
    final prefs = await SharedPreferences.getInstance();
    final adapters = <DeclarativeSourceAdapter>[];
    for (final raw in prefs.getStringList(storageKey) ?? const <String>[]) {
      try { adapters.add(DeclarativeSourceAdapter.fromJson(raw)); } catch (_) {}
    }
    return adapters;
  }

  static Future<void> removeInstalled(String sourceId) async {
    final prefs = await SharedPreferences.getInstance();
    final packs = prefs.getStringList(storageKey) ?? <String>[];
    packs.removeWhere((raw) { try { return jsonDecode(raw)['id'] == sourceId; } catch (_) { return false; } });
    await prefs.setStringList(storageKey, packs);
  }

  @override String get id => manifest['id'].toString();
  @override String get name => manifest['name'].toString();
  @override String get language => manifest['language']?.toString() ?? 'Unknown';
  @override bool get supportsLatest => manifest['endpoints']['latest'] is Map;
  Map<String, dynamic> get _endpoints => manifest['endpoints'] as Map<String, dynamic>;
  Map<String, dynamic> get _fields => (manifest['fields'] as Map?)?.cast<String, dynamic>() ?? const {};

  Future<dynamic> _request(String key, Map<String, String> values) async {
    final endpoint = _endpoints[key] as Map<String, dynamic>;
    var path = endpoint['path'].toString();
    for (final e in values.entries) { path = path.replaceAll('{' + e.key + '}', Uri.encodeComponent(e.value)); }
    if (RegExp(r'\{[^}]+\}').hasMatch(path)) throw StateError('Unresolved path parameter in ' + key + '.');
    final uri = Uri.parse(manifest['baseUrl'].toString()).resolve(path);
    final response = await _client.get(uri, headers: {'Accept': 'application/json', 'User-Agent': 'Manga_Kan/1.0',
      if (endpoint['referer'] != null) 'Referer': endpoint['referer'].toString()}).timeout(const Duration(seconds: 25));
    if (response.statusCode < 200 || response.statusCode >= 300) throw StateError(name + ' returned HTTP ' + response.statusCode.toString() + '.');
    return jsonDecode(response.body);
  }

  dynamic _at(dynamic value, String? path) {
    if (path == null || path.isEmpty || path == r'$') return value;
    var current = value;
    for (final part in path.replaceFirst(r'$.', '').split('.')) {
      if (part.isEmpty) continue;
      final match = RegExp(r'^(.*)\[(\d+)\]$').firstMatch(part);
      final key = match?.group(1) ?? part;
      if (current is Map) current = current[key];
      if (match != null && current is List) { final i = int.parse(match.group(2)!); current = i < current.length ? current[i] : null; }
    }
    return current;
  }
  dynamic _field(dynamic value, String key) => _at(value, _fields[key]?.toString());
  List<dynamic> _items(dynamic value) { final rows = _field(value, 'items'); return rows is List ? rows : const []; }

  MangaCard _card(dynamic row) => MangaCard(sourceId: id, id: _field(row, 'id')?.toString() ?? '',
    title: _field(row, 'title')?.toString() ?? 'Untitled', coverUrl: Uri.tryParse(_field(row, 'cover')?.toString() ?? ''),
    author: _field(row, 'author')?.toString(), description: _field(row, 'description')?.toString(),
    status: _field(row, 'status')?.toString(), tags: (_field(row, 'tags') is List ? _field(row, 'tags') as List : const []).map((e) => e.toString()).toList(), language: language);
  SourcePage _page(dynamic json) => SourcePage(items: _items(json).map(_card).where((m) => m.id.isNotEmpty).toList(), hasNextPage: _field(json, 'hasNextPage') == true);

  @override Future<SourcePage> getPopular({int page = 1}) async => _page(await _request('popular', {'page': '$page'}));
  @override Future<SourcePage> getLatest({int page = 1}) async {
    if (!supportsLatest) throw UnsupportedError(name + ' has no latest endpoint.');
    return _page(await _request('latest', {'page': '$page'}));
  }
  @override Future<SourcePage> search(String query, {int page = 1}) async => _page(await _request('search', {'query': query, 'page': '$page'}));
  @override Future<MangaDetails> getDetails(String mangaId) async {
    final json = await _request('details', {'id': mangaId});
    final card = _card(_field(json, 'item') ?? json);
    return MangaDetails(manga: card, synopsis: card.description, tags: card.tags, status: card.status, author: card.author);
  }
  @override Future<List<ChapterInfo>> getChapters(String mangaId, {String? language, int page = 1}) async {
    final json = await _request('chapters', {'id': mangaId, 'page': '$page'});
    return _items(json).map((row) => ChapterInfo(sourceId: id, mangaId: mangaId,
      id: _field(row, 'id')?.toString() ?? '', name: _field(row, 'title')?.toString() ?? 'Chapter',
      number: _field(row, 'number')?.toString(), language: _field(row, 'language')?.toString() ?? this.language))
      .where((c) => c.id.isNotEmpty && (language == null || c.language == language)).toList();
  }
  @override Future<List<PageImage>> getPages(String chapterId) async {
    final json = await _request('pages', {'id': chapterId});
    return _items(json).asMap().entries.map((e) {
      final raw = e.value is String ? e.value : _field(e.value, 'url')?.toString();
      return PageImage(url: Uri.parse(raw.toString()), index: e.key);
    }).where((p) => p.url.scheme == 'https').toList();
  }
  void close() => _client.close();
}
