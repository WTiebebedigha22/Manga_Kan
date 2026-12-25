import 'package:flutter_test/flutter_test.dart';
import 'package:manga_kan/main.dart';
import 'package:manga_kan/theme/app_theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('shows the redesigned Manga_kan discovery home', (tester) async {
    SharedPreferences.setMockInitialValues({});
    final preferences = await SharedPreferences.getInstance();
    await tester.pumpWidget(MangaKanApp(
      preferences: preferences,
      themeController: MangaKanThemeController(preferences),
    ));
    expect(find.textContaining('YOUR STORY SPACE'), findsOneWidget);
    await tester.pump(const Duration(milliseconds: 1800));
    await tester.pumpAndSettle();

    expect(find.text('Manga_kan'), findsOneWidget);
    expect(find.text('MANGA_KAN FEATURED'), findsOneWidget);
    expect(find.text('Stories worth\nstaying up for.'), findsOneWidget);
    expect(find.text('Discover Manga'), findsOneWidget);
    expect(find.text('Explore supported sources'), findsOneWidget);
    expect(find.text('A fresh world of stories awaits'), findsOneWidget);
  });
}
