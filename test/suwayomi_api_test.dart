import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:manga_kan/data/suwayomi_api.dart';

void main() {
  group('SuwayomiApi', () {
    test('loads typed source records from GraphQL', () async {
      final client = MockClient((request) async {
        expect(request.url.path, '/api/graphql');
        final body = jsonDecode(request.body) as Map<String, dynamic>;
        expect((body['query'] as String), contains('sources(first: 500)'));
        return http.Response(jsonEncode({
          'data': {'sources': {'totalCount': 1, 'nodes': [
            {'id': 42, 'name': 'Example', 'lang': 'en', 'displayName': 'Example English', 'supportsLatest': true}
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

    test('surfaces GraphQL errors', () async {
      final api = SuwayomiApi(client: MockClient((_) async =>
        http.Response(jsonEncode({'errors': [{'message': 'Authentication required'}]}), 200)));
      await expectLater(api.getSources('http://localhost:4567'), throwsException);
      api.close();
    });
  });
}
