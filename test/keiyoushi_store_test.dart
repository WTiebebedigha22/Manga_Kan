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


  test('retries raw.githubusercontent.com through jsDelivr on DNS failure', () async {
    final index = _message([
      _stringField(1, 'Fallback Store'),
      _messageField(4, _message([])),
      _messageField(101, _message([])),
    ]);
    final client = KeiyoushiStoreClient(client: MockClient((request) async {
      if (request.url.host == 'raw.githubusercontent.com') {
        throw const SocketException('Failed host lookup');
      }
      expect(request.url.host, 'cdn.jsdelivr.net');
      expect(request.url.path,
          '/gh/ProjectNox-org/manga-extensoes@repo/index.pb');
      return http.Response.bytes(index, 200);
    }));
    addTearDown(client.close);
    final store = await client.fetchRepository(
      'https://raw.githubusercontent.com/ProjectNox-org/manga-extensoes/repo/index.pb',
    );
    expect(store.name, 'Fallback Store');
  });


  test('retries GitHub repository mirror when raw host returns HTTP error', () async {
    final index = _message([
      _stringField(1, 'HTTP Fallback Store'),
      _messageField(4, _message([])),
      _messageField(101, _message([])),
    ]);
    final client = KeiyoushiStoreClient(client: MockClient((request) async {
      if (request.url.host == 'raw.githubusercontent.com') {
        return http.Response('Not found', 404);
      }
      expect(request.url.host, 'cdn.jsdelivr.net');
      return http.Response.bytes(index, 200);
    }));
    addTearDown(client.close);
    final store = await client.fetchRepository(
      'https://raw.githubusercontent.com/ProjectNox-org/manga-extensoes/repo/index.pb',
    );
    expect(store.name, 'HTTP Fallback Store');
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

  test('loads the published Keiyoushi index.json extensionList schema', () async {
    final client = KeiyoushiStoreClient(client: MockClient((_) async =>
      http.Response(jsonEncode({
        'name': 'Keiyoushi',
        'badgeLabel': 'KEI',
        'signingKey': 'trusted-key',
        'contact': {'website': 'https://keiyoushi.github.io'},
        'extensionList': {
          'extensions': [{
            'name': 'MANGA Plus by SHUEISHA',
            'packageName': 'eu.kanade.tachiyomi.extension.all.mangaplus',
            'resources': {
              'apkUrl': 'https://example.org/mangaplus.apk',
              'iconUrl': 'https://example.org/mangaplus.png',
            },
            'extensionLib': '1.6',
            'versionCode': '106070',
            'versionName': '1.6.70',
            'contentWarning': 'CONTENT_WARNING_SAFE',
            'sources': [{
              'id': '1998944621602463790',
              'name': 'MANGA Plus by SHUEISHA',
              'language': 'en',
              'homeUrl': 'https://mangaplus.shueisha.co.jp',
            }],
          }],
        },
      }), 200)));
    addTearDown(client.close);
    final store = await client.fetchRepository(
      'https://raw.githubusercontent.com/keiyoushi/extensions/repo/index.json',
    );
    expect(store.name, 'Keiyoushi');
    expect(store.extensions, hasLength(1));
    expect(store.extensions.single.name, 'MANGA Plus by SHUEISHA');
    expect(store.extensions.single.packageName,
      'eu.kanade.tachiyomi.extension.all.mangaplus');
    expect(store.extensions.single.apkUrl, 'https://example.org/mangaplus.apk');
    expect(store.extensions.single.sources.single.name, 'MANGA Plus by SHUEISHA');
    expect(store.extensions.single.sources.single.id, 1998944621602463790);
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

  test('accepts JSON extension lists served from an index.pb URL', () async {
    final client = KeiyoushiStoreClient(client: MockClient((_) async =>
      http.Response(jsonEncode([
        {'name': 'Demo', 'pkg': 'example.demo', 'version': '1.0', 'sources': []}
      ]), 200)));
    addTearDown(client.close);
    final store = await client.fetch(indexUrl: 'https://example.org/index.pb');
    expect(store.extensions.single.packageName, 'example.demo');
  });

  test('reports an HTML page instead of a misleading protobuf wire error', () async {
    final client = KeiyoushiStoreClient(client: MockClient((_) async =>
      http.Response('<!doctype html><html><body>Not found</body></html>', 200)));
    addTearDown(client.close);
    await expectLater(
      client.fetch(indexUrl: 'https://example.org/index.pb'),
      throwsA(isA<KeiyoushiStoreException>().having(
        (error) => error.message, 'message', contains('web page'))),
    );
  });


  test('normalizes GitHub blob repository URLs and loads JSON fallback when protobuf is invalid', () async {
    final client = KeiyoushiStoreClient(client: MockClient((request) async {
      expect(request.url.host, 'raw.githubusercontent.com');
      if (request.url.path.endsWith('/repo.json')) {
        return http.Response(jsonEncode({'index_v2': 'index.pb', 'meta': {'name': 'GitHub Mirror'}}), 200);
      }
      if (request.url.path.endsWith('/index.pb')) {
        return http.Response.bytes([0x0f], 200);
      }
      expect(request.url.path, '/owner/extensions/repo/index.min.json');
      return http.Response(jsonEncode([
        {'name': 'MangaDex', 'pkg': 'example.mangadex', 'sources': []}
      ]), 200);
    }));
    addTearDown(client.close);
    final store = await client.fetchRepository(
      'https://github.com/owner/extensions/blob/repo/repo.json',
    );
    expect(store.name, 'GitHub Mirror');
    expect(store.extensions.single.name, 'MangaDex');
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
