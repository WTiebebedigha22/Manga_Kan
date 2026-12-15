import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:manga_kan/theme/app_theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('MangaKanThemeController', () {
    late SharedPreferences preferences;

    setUp(() async {
      SharedPreferences.setMockInitialValues({});
      preferences = await SharedPreferences.getInstance();
    });

    test('defaults to Midnight Violet dark appearance', () {
      final controller = MangaKanThemeController(preferences);
      expect(controller.palette, MangaKanPalette.midnight);
      expect(controller.brightness, Brightness.dark);
      expect(controller.theme.brightness, Brightness.dark);
    });

    test('persists palette, brightness and accent choices', () async {
      final controller = MangaKanThemeController(preferences);
      await controller.setPalette(MangaKanPalette.lunora);
      await controller.setBrightness(Brightness.light);
      await controller.setAccent(2);

      final restored = MangaKanThemeController(preferences);
      expect(restored.palette, MangaKanPalette.lunora);
      expect(restored.brightness, Brightness.light);
      expect(restored.accentValue, 2);
      expect(restored.theme.brightness, Brightness.light);
      expect(restored.accent, MangaKanThemeController.accents[2]);
    });

    test('clamps an invalid accent selection', () async {
      final controller = MangaKanThemeController(preferences);
      await controller.setAccent(100);
      expect(controller.accentValue, MangaKanThemeController.accents.length - 1);
    });
  });
}
