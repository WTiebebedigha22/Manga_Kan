import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/testing.dart';
import 'package:http/http.dart' as http;
import 'package:manga_kan/data/keiyoushi_store.dart';

void main() {
  group('KeiyoushiStoreClient', () {
    test('downloads and decodes the protobuf extension catalogue', () async {
      final source = _message([
        _varintField(1, 42),
        _stringField(2, 'Example Source'),
        _stringField(3, 'en'),
        _stringField(4, 'https://example.org'),
      ]);
      final extension = _message([
        _stringField(1, 'Example Extension'),
        _stringField(2, 'eu.example.extension'),
        _messageField(3, _message([
          _stringField(1, 'https://example.org/extension.apk'),
          _stringField(2, 'https://example.org/icon.png'),
        ])),
        _stringField(4, '1.6'),
        _varintField(5, 12),
        _stringField(6, '1.2.3'),
        _varintField(7, 1),
        _messageField(8, source),
      ]);
      final extensionList = _message([_messageField(1, extension)]);
      final contact = _message([
        _stringField(1, 'https://keiyoushi.example'),
        _stringField(2, 'https://discord.example'),
      ]);
      final index = _message([
        _stringField(1, 'Keiyoushi'),
        _stringField(2, 'Keiyoushi'),
        _stringField(3, 'fingerprint'),
        _messageField(4, contact),
        _stringField(5, 'https://keiyoushi.example/icon.png'),
        _messageField(101, extensionList),
      ]);

      final client = KeiyoushiStoreClient(
        client: MockClient((request) async {
          expect(request.url.toString(), keiyoushiIndexUrl);
          return http.Response.bytes(index, 200);
        }),
      );
      addTearDown(client.close);

      final store = await client.fetch();

      expect(store.name, 'Keiyoushi');
      expect(store.website, 'https://keiyoushi.example');
      expect(store.extensions, hasLength(1));
      final item = store.extensions.single;
      expect(item.packageName, 'eu.example.extension');
      expect(item.apkUrl, 'https://example.org/extension.apk');
      expect(item.contentWarning, KeiyoushiContentWarning.safe);
      expect(item.sources.single.name, 'Example Source');
      expect(item.sources.single.language, 'en');
    });


    test('falls back to the direct raw GitHub host', () async {
      final source = _message([
        _stringField(1, 'Keiyoushi'),
        _stringField(2, 'Keiyoushi'),
        _stringField(3, 'fingerprint'),
        _messageField(4, _message([_stringField(1, 'https://example.org')])),
        _messageField(101, _message([])),
      ]);
      final requestedHosts = <String>[];
      final client = KeiyoushiStoreClient(
        client: MockClient((request) async {
          requestedHosts.add(request.url.host);
          if (request.url.host == 'github.com') {
            throw StateError('Failed host lookup');
          }
          return http.Response.bytes(source, 200);
        }),
      );
      addTearDown(client.close);

      final store = await client.fetch();

      expect(requestedHosts, ['github.com', 'raw.githubusercontent.com']);
      expect(store.name, 'Keiyoushi');
    });

    test('falls back to jsDelivr when both GitHub hosts fail DNS', () async {
      final index = _message([
        _stringField(1, 'Keiyoushi'),
        _stringField(2, 'Keiyoushi'),
        _stringField(3, 'fingerprint'),
        _messageField(4, _message([_stringField(1, 'https://example.org')])),
        _messageField(101, _message([])),
      ]);
      final requestedHosts = <String>[];
      final client = KeiyoushiStoreClient(
        client: MockClient((request) async {
          requestedHosts.add(request.url.host);
          if (request.url.host != 'cdn.jsdelivr.net') {
            throw StateError('Failed host lookup: ${request.url.host}');
          }
          return http.Response.bytes(index, 200);
        }),
      );
      addTearDown(client.close);

      final store = await client.fetch();

      expect(requestedHosts, [
        'github.com',
        'raw.githubusercontent.com',
        'cdn.jsdelivr.net',
      ]);
      expect(store.name, 'Keiyoushi');
    });

    test('reports a non-success HTTP response', () async {
      final client = KeiyoushiStoreClient(
        client: MockClient((_) async => http.Response('unavailable', 503)),
      );
      addTearDown(client.close);

      await expectLater(client.fetch(), throwsA(isA<KeiyoushiStoreException>()));
    });
  });
}

List<int> _tag(int field, int wireType) => _varint((field << 3) | wireType);

List<int> _varintField(int field, int value) =>
    [..._tag(field, 0), ..._varint(value)];

List<int> _stringField(int field, String value) =>
    _bytesField(field, utf8.encode(value));

List<int> _messageField(int field, List<int> value) =>
    _bytesField(field, value);

List<int> _bytesField(int field, List<int> value) => [
      ..._tag(field, 2),
      ..._varint(value.length),
      ...value,
    ];

List<int> _message(List<List<int>> fields) =>
    fields.expand((field) => field).toList(growable: false);

List<int> _varint(int value) {
  final bytes = <int>[];
  var remaining = value;
  while (remaining > 0x7f) {
    bytes.add((remaining & 0x7f) | 0x80);
    remaining >>= 7;
  }
  bytes.add(remaining);
  return bytes;
}
