import 'dart:convert';

import 'package:http/http.dart' as http;

class AppUpdateItem {
  const AppUpdateItem({
    required this.title,
    required this.summary,
    required this.url,
    required this.publishedAt,
    required this.kind,
    this.id,
  });

  final String title;
  final String summary;
  final Uri url;
  final DateTime? publishedAt;
  final String kind;
  final String? id;
}

class AppUpdatesService {
  AppUpdatesService({http.Client? client}) : _client = client ?? http.Client();

  final http.Client _client;
  static const _headers = {
    'accept': 'application/vnd.github+json',
    'user-agent': 'Manga-kan-app',
    'x-github-api-version': '2022-11-28',
  };

  Future<List<AppUpdateItem>> fetch() async {
    final results = await Future.wait([
      _fetchReleases(),
      _fetchNews(),
    ]);
    final items = [...results[0], ...results[1]];
    items.sort((a, b) =>
        (b.publishedAt ?? DateTime.fromMillisecondsSinceEpoch(0))
            .compareTo(a.publishedAt ?? DateTime.fromMillisecondsSinceEpoch(0)));
    return items;
  }

  Future<List<AppUpdateItem>> _fetchReleases() async {
    final response = await _client.get(
      Uri.https('api.github.com', '/repos/WTiebebedigha22/Manga_Kan/releases',
          {'per_page': '5'}),
      headers: _headers,
    ).timeout(const Duration(seconds: 15));
    if (response.statusCode != 200) return const [];
    final decoded = jsonDecode(response.body);
    if (decoded is! List) return const [];
    return decoded.whereType<Map<String, dynamic>>().map((item) {
      final htmlUrl = Uri.tryParse(item['html_url']?.toString() ?? '');
      if (htmlUrl == null || htmlUrl.host != 'github.com') return null;
      return AppUpdateItem(
        title: item['name']?.toString().trim().isNotEmpty == true
            ? item['name'].toString()
            : item['tag_name']?.toString() ?? 'Manga_kan release',
        summary: item['body']?.toString() ?? '',
        url: htmlUrl,
        publishedAt: DateTime.tryParse(item['published_at']?.toString() ?? ''),
        kind: 'Release',
        id: item['id']?.toString(),
      );
    }).whereType<AppUpdateItem>().toList();
  }

  Future<List<AppUpdateItem>> _fetchNews() async {
    final response = await _client.get(
      Uri.https('api.github.com', '/repos/WTiebebedigha22/Manga_Kan/commits',
          {'per_page': '5'}),
      headers: _headers,
    ).timeout(const Duration(seconds: 15));
    if (response.statusCode != 200) return const [];
    final decoded = jsonDecode(response.body);
    if (decoded is! List) return const [];
    return decoded.whereType<Map<String, dynamic>>().map((item) {
      final commit = item['commit'] as Map<String, dynamic>? ?? {};
      final details = commit['author'] as Map<String, dynamic>? ?? {};
      final message = commit['message']?.toString().split('\n').first.trim() ?? '';
      final htmlUrl = Uri.tryParse(item['html_url']?.toString() ?? '');
      if (htmlUrl == null || htmlUrl.host != 'github.com' || message.isEmpty) {
        return null;
      }
      return AppUpdateItem(
        title: message,
        summary: 'Development update for Manga_kan.',
        url: htmlUrl,
        publishedAt: DateTime.tryParse(details['date']?.toString() ?? ''),
        kind: 'News',
        id: item['sha']?.toString(),
      );
    }).whereType<AppUpdateItem>().toList();
  }

  void close() => _client.close();
}
