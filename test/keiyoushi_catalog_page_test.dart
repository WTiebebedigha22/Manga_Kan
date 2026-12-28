import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:manga_kan/data/keiyoushi_store.dart';
import 'package:manga_kan/features/keiyoushi_catalog_page.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('seeds Keiyoushi as the default repository on first launch', (tester) async {
    SharedPreferences.setMockInitialValues({});
    var requestedUrl = '';
    final client = KeiyoushiStoreClient(client: MockClient((request) async {
      requestedUrl = request.url.toString();
      return http.Response(jsonEncode({
        'name': 'Keiyoushi',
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
            'sources': [{
              'id': '1998944621602463790',
              'name': 'MANGA Plus by SHUEISHA',
              'language': 'en',
              'homeUrl': 'https://mangaplus.shueisha.co.jp',
            }],
          }],
        },
      }), 200);
    }));
    addTearDown(client.close);

    await tester.pumpWidget(MaterialApp(
      home: Scaffold(body: KeiyoushiCatalogPage(client: client)),
    ));
    await tester.pump(const Duration(seconds: 1));
    await tester.pump();

    expect(find.text('ADD REPOSITORY'), findsOneWidget);
    expect(find.text('YOUR REPOSITORIES'), findsOneWidget);
    expect(find.text('Keiyoushi'), findsOneWidget);
    expect(find.text('1 added'), findsOneWidget);
    expect(requestedUrl,
      'https://raw.githubusercontent.com/keiyoushi/extensions/repo/index.json');
    // The repository card is visible inside its bounded list; the aggregate
    // extension count sits farther down the outer scroll view and is lazy-built.
    // Verify the fetched catalogue from the visible repository subtitle instead.
    await tester.pump(const Duration(seconds: 1));
    await tester.pump();
    expect(
      find.textContaining('1 extensions · https://raw.githubusercontent.com/keiyoushi/extensions/repo/index.json'),
      findsOneWidget,
    );
  });

  testWidgets('rejects an insecure repository URL', (tester) async {
    SharedPreferences.setMockInitialValues({});
    final client = KeiyoushiStoreClient(client: MockClient((_) async =>
      http.Response('{"extensions":[]}', 200)));
    addTearDown(client.close);
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(body: KeiyoushiCatalogPage(client: client)),
    ));
    await tester.pump(const Duration(seconds: 1));
    await tester.pump();
    await tester.enterText(find.widgetWithText(TextField, 'Repository URL'), 'http://example.org/repo.json');
    await tester.tap(find.text('Add repository'));
    await tester.pump();
    expect(find.text('Use a valid HTTPS repo.json or index.pb URL.'), findsOneWidget);
  });
}
