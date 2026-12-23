import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:manga_kan/data/suwayomi_api.dart';

void main() {
  group('SuwayomiApi', () {
    test('checks server connectivity through the GraphQL endpoint', () async {
      final client = MockClient((request) async {
        expect(request.url.path, '/api/graphql');
        final body = jsonDecode(request.body) as Map<String, dynamic>;
        expect(body['query'], contains('__typename'));
        return http.Response(jsonEncode({'data': {'__typename': 'Query'}}), 200);
      });
      final api = SuwayomiApi(client: client);
      await expectLater(api.checkConnection('http://localhost:4567'), completes);
      api.close();
    });

    test('loads typed source records from GraphQL', () async {
      final client = MockClient((request) async {
        expect(request.url.path, '/api/graphql');
        final body = jsonDecode(request.body) as Map<String, dynamic>;
        expect((body['query'] as String), contains('sources(first: 500)'));
        return http.Response(jsonEncode({
          'data': {'sources': {'totalCount': 1, 'nodes': [
            {'id': '42', 'name': 'Example', 'lang': 'en', 'displayName': 'Example English', 'supportsLatest': true}
          ]}}
        }), 200);
      });
      final api = SuwayomiApi(client: client);
      final sources = await api.getSources('http://localhost:4567');
      expect(sources, hasLength(1));
      expect(sources.single.id, 42);
      expect(sources.single.displayName, 'Example English');
      api.close();
    });

    test('fetches popular manga with LongString source variables', () async {
      final client = MockClient((request) async {
        final body = jsonDecode(request.body) as Map<String, dynamic>;
        expect(body['variables']['source'], '42');
        expect(body['variables']['type'], 'POPULAR');
        return http.Response(jsonEncode({'data': {'fetchSourceManga': {
          'mangas': [{'id': '7', 'title': 'Sample title', 'author': 'A. Writer'}],
          'hasNextPage': false
        }}}), 200);
      });
      final api = SuwayomiApi(client: client);
      final mangas = await api.fetchPopularManga('http://localhost:4567', 42);
      expect(mangas.single.title, 'Sample title');
      expect(mangas.single.id, 7);
      api.close();
    });

    test('searches a source using the SEARCH operation', () async {
      final api = SuwayomiApi(client: MockClient((request) async {
        final body = jsonDecode(request.body) as Map<String, dynamic>;
        expect(body['variables']['type'], 'SEARCH');
        expect(body['variables']['query'], 'witch');
        return http.Response(jsonEncode({'data': {'fetchSourceManga': {
          'mangas': [{'id': 8, 'title': 'Witch Hunter'}], 'hasNextPage': false
        }}}), 200);
      }));
      final results = await api.searchSourceManga('http://localhost:4567', 42, 'witch');
      expect(results.single.title, 'Witch Hunter');
      api.close();
    });

    test('returns source catalogue pagination metadata and requests requested page', () async {
      final api = SuwayomiApi(client: MockClient((request) async {
        final body = jsonDecode(request.body) as Map<String, dynamic>;
        expect(body['variables']['page'], 3);
        expect(body['variables']['source'], '42');
        return http.Response(jsonEncode({'data': {'fetchSourceManga': {
          'mangas': [{'id': 9, 'title': 'Page Three'}],
          'hasNextPage': true
        }}}), 200);
      }));
      final result = await api.fetchPopularMangaPage('http://localhost:4567', 42, page: 3);
      expect(result.mangas.single.title, 'Page Three');
      expect(result.hasNextPage, isTrue);
      api.close();
    });

    test('rejects invalid source catalogue page numbers', () async {
      final api = SuwayomiApi(client: MockClient((_) async {
        fail('No request should be sent for an invalid page.');
      }));
      expect(() => api.fetchPopularMangaPage('http://localhost:4567', 42, page: 0),
          throwsArgumentError);
      api.close();
    });

    test('fetches manga details and chapters together', () async {
      final api = SuwayomiApi(client: MockClient((request) async {
        final body = jsonDecode(request.body) as Map<String, dynamic>;
        expect(body['variables']['id'], 7);
        return http.Response(jsonEncode({'data': {'fetchMangaAndChapters': {
          'manga': {'id': 7, 'title': 'Sample', 'description': 'A story', 'genre': ['Fantasy']},
          'chapters': [{'id': 21, 'name': 'Chapter 1', 'chapterNumber': 1, 'pageCount': 18}]
        }}}), 200);
      }));
      final details = await api.fetchMangaDetails('http://localhost:4567', 7);
      expect(details.manga.description, 'A story');
      expect(details.chapters.single.id, 21);
      expect(details.chapters.single.pageCount, 18);
      api.close();
    });

    test('fetches chapter page paths', () async {
      final api = SuwayomiApi(client: MockClient((request) async {
        final body = jsonDecode(request.body) as Map<String, dynamic>;
        expect(body['variables']['chapterId'], 21);
        return http.Response(jsonEncode({'data': {'fetchChapterPages': {
          'pages': ['/api/v1/manga/7/chapter/21/page/0', '/api/v1/manga/7/chapter/21/page/1']
        }}}), 200);
      }));
      final pages = await api.fetchChapterPages('http://localhost:4567', 21);
      expect(pages, hasLength(2));
      expect(pages.first, contains('/page/0'));
      api.close();
    });

    test('surfaces GraphQL errors', () async {
      final api = SuwayomiApi(client: MockClient((_) async =>
        http.Response(jsonEncode({'errors': [{'message': 'Authentication required'}]}), 200)));
      await expectLater(api.getSources('http://localhost:4567'), throwsException);
      api.close();
    });
  });
}
