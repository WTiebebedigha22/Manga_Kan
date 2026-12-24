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
