import 'package:flutter_test/flutter_test.dart';
import 'package:manga_kan/main.dart';
import 'package:manga_kan/theme/app_theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('shows Manga_kan discovery shell', (tester) async {
    SharedPreferences.setMockInitialValues({});
    final preferences = await SharedPreferences.getInstance();
    await tester.pumpWidget(MangaKanApp(
      preferences: preferences,
      themeController: MangaKanThemeController(preferences),
    ));
    await tester.pumpAndSettle();

    expect(find.text('Manga_kan'), findsOneWidget);
    expect(find.text('Every story\nhas a home.'), findsOneWidget);
    expect(find.text('Connect your server'), findsOneWidget);
  });
}
