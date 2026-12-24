import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:manga_kan/features/keiyoushi_catalog_page.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  testWidgets('starts with an empty user-managed repository list', (tester) async {
    SharedPreferences.setMockInitialValues({});
    await tester.pumpWidget(const MaterialApp(home: Scaffold(body: KeiyoushiCatalogPage())));
    await tester.pumpAndSettle();
    expect(find.text('ADD REPOSITORY'), findsOneWidget);
    expect(find.text('No repositories added yet. Add a repo.json or index.pb URL above.'), findsOneWidget);
    expect(find.text('MHExtensions · MHRepo'), findsNothing);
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
