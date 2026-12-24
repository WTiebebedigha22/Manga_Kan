import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:manga_kan/data/manga_source.dart';
import 'package:manga_kan/data/sources/mangadex_source.dart';

void main() {
  group('Manga source registry', () {
    test('registers and resolves adapters by stable id', () {
      final adapter = MangaDexSource(client: MockClient((_) async =>
          throw StateError('No request expected')));
      final registry = MangaSourceRegistry([adapter]);

      expect(registry.all, hasLength(1));
      expect(registry['mangadex'], same(adapter));
      expect(registry['missing'], isNull);
      adapter.close();
    });
  });

  group('MangaDexSource', () {
    test('fetches popular titles and maps manga metadata', () async {
      final client = MockClient((request) async {
        expect(request.url.host, 'api.mangadex.org');
        expect(request.url.path, '/manga');
        expect(request.url.queryParameters['order[followedCount]'], 'desc');
        return httpResponse({
          'result': 'ok',
          'total': 1,
          'limit': 20,
          'offset': 0,
          'data': [
            {
              'id': 'manga-1',
              'attributes': {
                'title': {'en': 'A Test Story'},
                'description': {'en': 'A description'},
                'status': 'ongoing',
                'tags': [
                  {'attributes': {'name': {'en': 'Fantasy'}}}
                ]
              },
              'relationships': [
                {
                  'id': 'cover-1',
                  'type': 'cover_art',
                  'attributes': {'fileName': 'cover.jpg'}
                }
              ]
            }
          ]
        });
      });
      final source = MangaDexSource(client: client);

      final result = await source.popular();

      expect(result.items, hasLength(1));
      expect(result.items.single.title, 'A Test Story');
      expect(result.items.single.description, 'A description');
      expect(result.items.single.coverUrl.toString(),
          'https://uploads.mangadex.org/covers/manga-1/cover.jpg.256.jpg');
      expect(result.items.single.tags, contains('Fantasy'));
      expect(result.hasNextPage, isFalse);
      source.close();
    });

    test('returns no results for an empty search without a request', () async {
      final source = MangaDexSource(
        client: MockClient((_) async => throw StateError('Unexpected request')),
      );
      final result = await source.search('  ');
      expect(result.items, isEmpty);
      expect(result.hasNextPage, isFalse);
      source.close();
    });

    test('rejects invalid page numbers', () {
      final source = MangaDexSource(
        client: MockClient((_) async => throw StateError('Unexpected request')),
      );
      expect(() => source.popular(page: 0), throwsArgumentError);
      source.close();
    });
  });
}

http.Response httpResponse(Map<String, dynamic> body) =>
    http.Response(jsonEncode(body), 200, headers: {
      'content-type': 'application/json',
    });
