import 'dart:convert';
import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:manga_kan/data/keiyoushi_store.dart';

void main() {
  test('loads a Mihon repo.json and its index_v2 catalogue', () async {
    final index = _message([
      _stringField(1, 'Demo Store'), _stringField(2, 'Demo'),
      _stringField(3, 'fingerprint'),
      _messageField(4, _message([_stringField(1, 'https://example.org')])),
      _messageField(101, _message([])),
    ]);
    final client = KeiyoushiStoreClient(client: MockClient((request) async {
      if (request.url.path.endsWith('repo.json')) {
        return http.Response(jsonEncode({
          'index_v2': 'https://example.org/index.pb',
          'meta': {'name': 'My Repo', 'website': 'https://example.org', 'signingKeyFingerprint': 'abc'}
        }), 200);
      }
      expect(request.url.toString(), 'https://example.org/index.pb');
      return http.Response.bytes(index, 200);
    }));
    addTearDown(client.close);
    final store = await client.fetchRepository('https://example.org/repo.json');
    expect(store.name, 'My Repo');
    expect(store.signingKey, 'abc');
    expect(store.extensions, isEmpty);
  });

  test('accepts a direct index.pb URL', () async {
    final index = _message([
      _stringField(1, 'Direct'), _stringField(3, 'fingerprint'),
      _messageField(4, _message([])), _messageField(101, _message([])),
    ]);
    final client = KeiyoushiStoreClient(client: MockClient((_) async => http.Response.bytes(index, 200)));
    addTearDown(client.close);
    final store = await client.fetchRepository('https://example.org/index.pb');
    expect(store.name, 'Direct');
  });


  test('uses GitHub API when raw.githubusercontent.com DNS fails', () async {
    final client = KeiyoushiStoreClient(client: MockClient((request) async {
      if (request.url.host == 'raw.githubusercontent.com') {
        throw const SocketException('Failed host lookup');
      }
      expect(request.url.host, 'api.github.com');
      expect(request.url.path,
          '/repos/ProjectNox-org/manga-extensoes/contents/index.pb');
      expect(request.url.queryParameters['ref'], 'repo');
      return http.Response.bytes(_message([
        _stringField(1, 'Fallback Store'),
        _messageField(4, _message([])),
        _messageField(101, _message([])),
      ]), 200);
    }));
    addTearDown(client.close);
    final store = await client.fetchRepository(
      'https://raw.githubusercontent.com/ProjectNox-org/manga-extensoes/repo/index.pb',
    );
    expect(store.name, 'Fallback Store');
  });


  test('uses GitHub API for the github.com/raw URL saved in the app', () async {
    final client = KeiyoushiStoreClient(client: MockClient((request) async {
      if (request.url.host == 'github.com') {
        throw const SocketException('raw host unavailable');
      }
      expect(request.url.host, 'api.github.com');
      expect(request.url.path,
          '/repos/keiyoushi/extensions/contents/index.pb');
      expect(request.url.queryParameters['ref'], 'repo');
      return http.Response.bytes(_message([
        _stringField(1, 'Keiyoushi API Store'),
        _messageField(4, _message([])),
        _messageField(101, _message([])),
      ]), 200);
    }));
    addTearDown(client.close);

    final store = await client.fetchRepository(
      'https://github.com/keiyoushi/extensions/raw/repo/index.pb',
    );
    expect(store.name, 'Keiyoushi API Store');
  });

  test('uses GitHub API when the configured GitHub URL returns HTTP error', () async {
    final attemptedHosts = <String>[];
    final client = KeiyoushiStoreClient(client: MockClient((request) async {
      attemptedHosts.add(request.url.host);
      if (request.url.host == 'github.com') {
        return http.Response('Not found', 404);
      }
      expect(request.url.host, 'api.github.com');
      return http.Response.bytes(_message([
        _stringField(1, 'HTTP Fallback Store'),
        _messageField(4, _message([])),
        _messageField(101, _message([])),
      ]), 200);
    }));
    addTearDown(client.close);

    final store = await client.fetchRepository(
      'https://github.com/keiyoushi/extensions/raw/repo/index.pb',
    );
    expect(store.name, 'HTTP Fallback Store');
    expect(attemptedHosts, ['github.com', 'api.github.com']);
  });

  test('reports both HTTP failures when GitHub API also rejects the request', () async {
    final client = KeiyoushiStoreClient(client: MockClient((request) async {
      if (request.url.host == 'github.com') return http.Response('Not found', 404);
      return http.Response('Forbidden', 403);
    }));
    addTearDown(client.close);

    await expectLater(
      client.fetchRepository(
        'https://github.com/keiyoushi/extensions/raw/repo/index.pb',
      ),
      throwsA(isA<KeiyoushiStoreException>().having(
        (error) => error.message,
        'message',
        allOf(contains('HTTP 404'), contains('HTTP 403'), contains('api.github.com')),
      )),
    );
  });

  test('reports original and API errors without trying jsDelivr', () async {
    final attemptedHosts = <String>[];
    final client = KeiyoushiStoreClient(client: MockClient((request) async {
      attemptedHosts.add(request.url.host);
      throw SocketException('DNS failed for ${request.url.host}');
    }));
    addTearDown(client.close);

    await expectLater(
      client.fetchRepository(
        'https://github.com/keiyoushi/extensions/raw/repo/index.pb',
      ),
      throwsA(
        isA<KeiyoushiStoreException>()
            .having((error) => error.message, 'message',
                allOf(contains('github.com'), contains('api.github.com'),
                    isNot(contains('cdn.jsdelivr.net')))),
      ),
    );
    expect(attemptedHosts, ['github.com', 'api.github.com', 'github.com', 'api.github.com']);
  });

  test('loads a direct Mihon index.json catalogue', () async {
    final client = KeiyoushiStoreClient(client: MockClient((request) async {
      expect(request.url.path, '/repo/index.json');
      return http.Response(jsonEncode([
        {
          'name': 'MangaDex',
          'pkg': 'eu.kanade.tachiyomi.extension.en.mangadex',
          'apk': 'tachiyomi-en.mangadex-v1.2.3.apk',
          'lang': 'en',
          'code': 123,
          'version': '1.2.3',
          'nsfw': 0,
          'sources': [
            {'name': 'MangaDex', 'lang': 'en', 'id': '123456789',
             'baseUrl': 'https://mangadex.org'}
          ]
        }
      ]), 200);
    }));
    addTearDown(client.close);
    final store = await client.fetchRepository(
      'https://example.org/repo/index.json',
    );
    expect(store.extensions, hasLength(1));
    final extension = store.extensions.single;
    expect(extension.name, 'MangaDex');
    expect(extension.packageName, 'eu.kanade.tachiyomi.extension.en.mangadex');
    expect(extension.apkUrl,
      'https://example.org/repo/apk/tachiyomi-en.mangadex-v1.2.3.apk');
    expect(extension.versionCode, 123);
    expect(extension.sources.single.id, 123456789);
    expect(extension.sources.single.homeUrl, 'https://mangadex.org');
    expect(extension.contentWarning, KeiyoushiContentWarning.safe);
  });

  test('loads a wrapped JSON extension catalogue and NSFW flag', () async {
    final client = KeiyoushiStoreClient(client: MockClient((_) async =>
      http.Response(jsonEncode({
        'name': 'Mirror',
        'extensions': [{
          'name': 'Adult Source', 'pkg': 'example.adult', 'apk': 'apk/a.apk',
          'lang': 'en', 'code': 7, 'version': '7.0', 'nsfw': 1,
          'sources': []
        }]
      }), 200)));
    addTearDown(client.close);
    final store = await client.fetchRepository('https://example.org/index.json');
    expect(store.name, 'Mirror');
    expect(store.extensions.single.contentWarning, KeiyoushiContentWarning.nsfw);
    expect(store.extensions.single.apkUrl, 'https://example.org/apk/a.apk');
  });


  test('loads the real Mihon extensionList JSON structure', () async {
    final client = KeiyoushiStoreClient(client: MockClient((request) async =>
      http.Response(jsonEncode({
        'name': 'Keiyoushi',
        'badgeLabel': 'KEI',
        'signingKey': 'fingerprint',
        'contact': {'website': 'https://keiyoushi.github.io'},
        'extensionList': {'extensions': [{
          'name': 'AchyManga',
          'packageName': 'eu.kanade.tachiyomi.extension.all.achymanga',
          'resources': {
            'apkUrl': 'https://github.com/example/releases/download/app.apk',
            'iconUrl': 'https://example.org/icon.png'
          },
          'extensionLib': '1.6',
          'versionCode': '106001',
          'versionName': '1.6.1',
          'contentWarning': 'CONTENT_WARNING_MIXED',
          'sources': [{
            'id': '9124545289113350724',
            'name': 'AchyManga',
            'language': 'en',
            'homeUrl': 'https://achymanga.online'
          }]
        }]}
      }), 200)));
    addTearDown(client.close);
    final store = await client.fetchRepository(
      'https://raw.githubusercontent.com/keiyoushi/extensions/repo/index.json',
    );
    expect(store.name, 'Keiyoushi');
    expect(store.extensions, hasLength(1));
    final extension = store.extensions.single;
    expect(extension.packageName, 'eu.kanade.tachiyomi.extension.all.achymanga');
    expect(extension.apkUrl, 'https://github.com/example/releases/download/app.apk');
    expect(extension.iconUrl, 'https://example.org/icon.png');
    expect(extension.versionCode, 106001);
    expect(extension.contentWarning, KeiyoushiContentWarning.mixed);
    expect(extension.sources.single.id, 9124545289113350724);
    expect(extension.sources.single.homeUrl, 'https://achymanga.online');
  });


  test('decompresses the gzip-compressed Keiyoushi index.pb catalogue', () async {
    final index = gzip.encode(_message([
      _stringField(1, 'Compressed Keiyoushi'),
      _stringField(2, 'KEI'),
      _messageField(4, _message([])),
      _messageField(101, _message([])),
    ]));
    expect(index.take(2).toList(), [0x1f, 0x8b]);
    final client = KeiyoushiStoreClient(client: MockClient((_) async =>
      http.Response.bytes(index, 200)));
    addTearDown(client.close);

    final store = await client.fetchRepository(
      'https://example.org/index.pb',
    );
    expect(store.name, 'Compressed Keiyoushi');
    expect(store.badgeLabel, 'KEI');
  });

  test('falls back to index.min.json when protobuf catalogue returns 404', () async {
    final client = KeiyoushiStoreClient(client: MockClient((request) async {
      if (request.url.path.endsWith('index.pb')) {
        return http.Response('not found', 404);
      }
      if (request.url.path.endsWith('index.min.json')) {
        return http.Response(jsonEncode({
          'name': 'JSON fallback repo',
          'extensionList': {'extensions': [{
            'name': 'Fallback Manga',
            'packageName': 'eu.example.fallback',
            'resources': {
              'apkUrl': 'https://example.org/apk/fallback.apk',
              'iconUrl': 'https://example.org/icon/fallback.png'
            },
            'versionCode': 12,
            'versionName': '1.2',
            'sources': [{
              'id': '1234567890123',
              'name': 'Fallback Source',
              'language': 'en',
              'homeUrl': 'https://example.org'
            }]
          }]}
        }), 200);
      }
      return http.Response('unexpected URL: ${request.url}', 500);
    }));
    addTearDown(client.close);

    final store = await client.fetchRepository(
      'https://example.org/repo/index.pb',
    );
    expect(store.name, 'JSON fallback repo');
    expect(store.extensions.single.name, 'Fallback Manga');
    expect(store.extensions.single.iconUrl, 'https://example.org/icon/fallback.png');
    expect(store.extensions.single.sources.single.id, 1234567890123);
  });

  test('rejects non-HTTPS repository URLs', () async {
    final client = KeiyoushiStoreClient(client: MockClient((_) async => http.Response('', 200)));
    addTearDown(client.close);
    await expectLater(client.fetchRepository('http://example.org/repo.json'), throwsA(isA<KeiyoushiStoreException>()));
  });
}
List<int> _tag(int field, int wire) => _varint((field << 3) | wire);
List<int> _stringField(int field, String value) => _bytesField(field, utf8.encode(value));
List<int> _messageField(int field, List<int> value) => _bytesField(field, value);
List<int> _bytesField(int field, List<int> value) => [..._tag(field, 2), ..._varint(value.length), ...value];
List<int> _message(List<List<int>> fields) => fields.expand((e) => e).toList();
List<int> _varint(int value) {
  final out = <int>[]; var n = value;
  while (n > 0x7f) { out.add((n & 0x7f) | 0x80); n >>= 7; }
  out.add(n); return out;
}
