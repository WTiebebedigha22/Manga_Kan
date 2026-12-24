import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:manga_kan/data/keiyoushi_store.dart';
import 'package:manga_kan/features/keiyoushi_catalog_page.dart';

void main() {
  testWidgets('loads the Keiyoushi catalogue and displays extensions',
      (tester) async {
    final source = _message([
      _varintField(1, 9),
      _stringField(2, 'Manga Example'),
      _stringField(3, 'en'),
      _stringField(4, 'https://example.org'),
    ]);
    final extension = _message([
      _stringField(1, 'Example Extension'),
      _stringField(2, 'org.example.extension'),
      _messageField(3, _message([
        _stringField(1, 'https://example.org/example.apk'),
        _stringField(2, 'https://example.org/icon.png'),
      ])),
      _stringField(4, '1.6'),
      _varintField(5, 7),
      _stringField(6, '1.0.7'),
      _varintField(7, 1),
      _messageField(8, source),
    ]);
    final index = _message([
      _stringField(1, 'Keiyoushi'),
      _stringField(2, 'Keiyoushi'),
      _stringField(3, 'trusted-key'),
      _messageField(4, _message([_stringField(1, 'https://keiyoushi.org')])),
      _messageField(101, _message([_messageField(1, extension)])),
    ]);
    final client = KeiyoushiStoreClient(
      client: MockClient((_) async => http.Response.bytes(index, 200)),
    );

    await tester.pumpWidget(MaterialApp(
      theme: ThemeData.dark(),
      home: Scaffold(body: KeiyoushiCatalogPage(client: client)),
    ));
    await tester.pumpAndSettle();

    expect(find.text('Manga sources'), findsOneWidget);
    expect(find.text('MHExtensions · MHRepo'), findsOneWidget);
    expect(find.text('Project Nox'), findsOneWidget);
    expect(find.text('Source code ↗'), findsNWidgets(3));
    expect(find.text('1 of 1 extensions'), findsOneWidget);
    expect(find.text('Example Extension'), findsOneWidget);
    expect(
      find.textContaining("The links above open each project's source code"),
      findsOneWidget,
    );
    await tester.tap(find.byType(ExpansionTile));
    await tester.pumpAndSettle();
    expect(find.text('Manga Example'), findsOneWidget);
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
