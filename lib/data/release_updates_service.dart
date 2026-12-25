import 'dart:convert';

import 'package:http/http.dart' as http;

class MangaKanRelease {
  const MangaKanRelease({
    required this.tagName,
    required this.title,
    required this.notes,
    required this.url,
    required this.publishedAt,
  });

  final String tagName;
  final String title;
  final String notes;
  final Uri url;
  final DateTime? publishedAt;

  factory MangaKanRelease.fromJson(Map<String, dynamic> json) {
    final rawUrl = json['html_url']?.toString() ?? '';
    final uri = Uri.tryParse(rawUrl);
    if (uri == null || uri.scheme != 'https' || uri.host != 'github.com') {
      throw const FormatException('Release has an invalid GitHub URL.');
    }
    return MangaKanRelease(
      tagName: json['tag_name']?.toString() ?? '',
      title: (json['name']?.toString().trim().isNotEmpty == true)
          ? json['name'].toString()
          : json['tag_name']?.toString() ?? 'Manga_kan update',
      notes: json['body']?.toString() ?? '',
      url: uri,
      publishedAt: DateTime.tryParse(json['published_at']?.toString() ?? ''),
    );
  }
}

/// Reads public release notes from the Manga_kan GitHub repository.
class ReleaseUpdatesService {
  ReleaseUpdatesService({http.Client? client}) : _client = client ?? http.Client();

  static final Uri _releasesUri = Uri.https(
    'api.github.com',
    '/repos/WTiebebedigha22/Manga_Kan/releases',
    {'per_page': '8'},
  );

  final http.Client _client;

  Future<List<MangaKanRelease>> fetchLatest() async {
    final response = await _client.get(_releasesUri, headers: const {
      'accept': 'application/vnd.github+json',
      'x-github-api-version': '2022-11-28',
    }).timeout(const Duration(seconds: 15));
    if (response.statusCode != 200) {
      throw Exception('Release feed returned HTTP ${response.statusCode}.');
    }
    final decoded = jsonDecode(response.body);
    if (decoded is! List) {
      throw const FormatException('Release feed was not a list.');
    }
    return decoded
        .whereType<Map<String, dynamic>>()
        .map(MangaKanRelease.fromJson)
        .where((release) => release.tagName.isNotEmpty)
        .toList(growable: false);
  }

  void close() => _client.close();
}
