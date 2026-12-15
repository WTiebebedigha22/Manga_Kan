import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

enum MangaKanPalette { midnight, lunora, crunchyroll, amoled }

class MangaKanThemeController extends ChangeNotifier {
  MangaKanThemeController(this.preferences)
      : palette = MangaKanPalette.values.firstWhere(
          (value) => value.name == preferences.getString('theme_palette'),
          orElse: () => MangaKanPalette.midnight,
        ),
        brightness = preferences.getString('theme_brightness') == 'light'
            ? Brightness.light
            : Brightness.dark,
        accentValue = preferences.getInt('theme_accent') ?? 0;

  final SharedPreferences preferences;
  MangaKanPalette palette;
  Brightness brightness;
  int accentValue;

  static const accents = <Color>[
    Color(0xFF9B75E8),
    Color(0xFFFF7A18),
    Color(0xFFE78DB8),
    Color(0xFF58B7D5),
    Color(0xFF65C99A),
    Color(0xFFE6B85C),
    Color(0xFFEF668A),
    Color(0xFF8B9BFF),
  ];

  Color get accent => accents[accentValue.clamp(0, accents.length - 1).toInt()];

  Future<void> setPalette(MangaKanPalette value) async {
    palette = value;
    if (value == MangaKanPalette.crunchyroll && accentValue == 0) {
      accentValue = 1;
      await preferences.setInt('theme_accent', accentValue);
    }
    await preferences.setString('theme_palette', value.name);
    notifyListeners();
  }

  Future<void> setBrightness(Brightness value) async {
    brightness = value;
    await preferences.setString(
      'theme_brightness',
      value == Brightness.light ? 'light' : 'dark',
    );
    notifyListeners();
  }

  Future<void> setAccent(int value) async {
    accentValue = value.clamp(0, accents.length - 1).toInt();
    await preferences.setInt('theme_accent', accentValue);
    notifyListeners();
  }

  ThemeData get theme {
    final light = brightness == Brightness.light;
    final base = switch (palette) {
      MangaKanPalette.midnight => light ? const Color(0xFFF5F1FA) : const Color(0xFF100D18),
      MangaKanPalette.lunora => light ? const Color(0xFFFFF5FA) : const Color(0xFF17121D),
      MangaKanPalette.crunchyroll => light ? const Color(0xFFFFF7F0) : const Color(0xFF15110F),
      MangaKanPalette.amoled => light ? const Color(0xFFF4F4F4) : Colors.black,
    };
    final surface = switch (palette) {
      MangaKanPalette.midnight => light ? const Color(0xFFFFFFFF) : const Color(0xFF191522),
      MangaKanPalette.lunora => light ? const Color(0xFFFFFBFE) : const Color(0xFF211925),
      MangaKanPalette.crunchyroll => light ? const Color(0xFFFFFFFF) : const Color(0xFF211915),
      MangaKanPalette.amoled => light ? Colors.white : const Color(0xFF080808),
    };
    final secondarySurface = switch (palette) {
      MangaKanPalette.midnight => light ? const Color(0xFFECE5F5) : const Color(0xFF211B2D),
      MangaKanPalette.lunora => light ? const Color(0xFFF7E7F0) : const Color(0xFF2A1D2A),
      MangaKanPalette.crunchyroll => light ? const Color(0xFFFFE9D8) : const Color(0xFF302016),
      MangaKanPalette.amoled => light ? const Color(0xFFEAEAEA) : const Color(0xFF141414),
    };
    final foreground = light ? const Color(0xFF241F2B) : const Color(0xFFF7F3FC);
    final muted = light ? const Color(0xFF716979) : const Color(0xFFAAA1B9);
    final selectedAccent = accent;
    final scheme = ColorScheme.fromSeed(
      seedColor: selectedAccent,
      brightness: brightness,
      primary: selectedAccent,
      secondary: selectedAccent.withOpacity(.72),
      surface: surface,
    );
    return ThemeData(
      useMaterial3: true,
      brightness: brightness,
      colorScheme: scheme,
      scaffoldBackgroundColor: base,
      cardColor: surface,
      dividerColor: foreground.withOpacity(.09),
      textTheme: ThemeData(brightness: brightness).textTheme.apply(
        bodyColor: foreground,
        displayColor: foreground,
      ),
      appBarTheme: AppBarTheme(
        backgroundColor: base,
        foregroundColor: foreground,
        surfaceTintColor: Colors.transparent,
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: surface,
        indicatorColor: selectedAccent.withOpacity(.18),
        labelTextStyle: WidgetStatePropertyAll(
          TextStyle(color: muted, fontSize: 11),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: secondarySurface,
        hintStyle: TextStyle(color: muted),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide.none,
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide(color: foreground.withOpacity(.08)),
        ),
      ),
    );
  }
}
