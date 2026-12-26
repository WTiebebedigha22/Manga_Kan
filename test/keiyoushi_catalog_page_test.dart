import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:manga_kan/features/keiyoushi_catalog_page.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  testWidgets('seeds Keiyoushi as the default repository on first launch', (tester) async {
    SharedPreferences.setMockInitialValues({});
    await tester.pumpWidget(const MaterialApp(home: Scaffold(body: KeiyoushiCatalogPage())));
    await tester.pumpAndSettle();
    expect(find.text('ADD REPOSITORY'), findsOneWidget);
    expect(find.text('YOUR REPOSITORIES'), findsOneWidget);
    expect(find.text('Keiyoushi'), findsOneWidget);
    expect(find.text('1 added'), findsOneWidget);
    expect(find.textContaining('raw.githubusercontent.com/keiyoushi/extensions/repo/index.json'), findsOneWidget);
  });

  testWidgets('rejects an insecure repository URL', (tester) async {
    SharedPreferences.setMockInitialValues({});
    await tester.pumpWidget(const MaterialApp(home: Scaffold(body: KeiyoushiCatalogPage())));
    await tester.pumpAndSettle();
    await tester.enterText(find.widgetWithText(TextField, 'Repository URL'), 'http://example.org/repo.json');
    await tester.tap(find.text('Add repository'));
    await tester.pump();
    expect(find.text('Use a valid HTTPS repo.json or index.pb URL.'), findsOneWidget);
  });
}
