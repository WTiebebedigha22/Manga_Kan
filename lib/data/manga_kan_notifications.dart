import 'dart:convert';
import 'dart:ui';

import 'package:http/http.dart' as http;
import 'manga_library_store.dart';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:workmanager/workmanager.dart';

const _taskName = 'mangaKanCheckExternalUpdates';
const _seenKey = 'manga_kan_notified_update_ids_v1';
const _enabledKey = 'manga_kan_external_notifications_enabled_v1';
const _channelId = 'manga_kan_updates';

class MangaKanNotifications {
  MangaKanNotifications._();

  static final FlutterLocalNotificationsPlugin _notifications =
      FlutterLocalNotificationsPlugin();
  static bool _initialized = false;
  static bool _workmanagerInitialized = false;

  static Future<void> initialize({bool scheduleIfEnabled = true}) async {
    if (defaultTargetPlatform != TargetPlatform.android) return;
    if (!_initialized) {
      await _notifications.initialize(
        settings: const InitializationSettings(
          android: AndroidInitializationSettings('@mipmap/ic_launcher'),
        ),
      );
      _initialized = true;
    }
    final preferences = await SharedPreferences.getInstance();
    if (scheduleIfEnabled && preferences.getBool(_enabledKey) == true) {
      await _schedule();
    }
  }

  static Future<bool> enable() async {
    await initialize();
    final android = _notifications.resolvePlatformSpecificImplementation<
        AndroidFlutterLocalNotificationsPlugin>();
    final granted = await android?.requestNotificationsPermission() ?? false;
    if (!granted) return false;

    // Seed the current chapter IDs for followed MangaDex titles so enabling
    // alerts does not notify users about chapters that were already available.
    final preferences = await SharedPreferences.getInstance();
    try {
      final current = await _fetchLatestFollowedChapters(preferences);
      await preferences.setStringList(_seenKey, current.keys.toList());
      await preferences.setBool(_enabledKey, true);
      await _schedule();
      return true;
    } catch (_) {
      return false;
    }
  }

  static Future<void> disable() async {
    final preferences = await SharedPreferences.getInstance();
    await preferences.setBool(_enabledKey, false);
    await Workmanager().cancelByUniqueName('manga-kan-external-updates');
  }

  static Future<void> _schedule() async {
    if (defaultTargetPlatform != TargetPlatform.android) return;
    if (!_workmanagerInitialized) {
      await Workmanager().initialize(mangaKanBackgroundDispatcher);
      _workmanagerInitialized = true;
    }
    await Workmanager().registerPeriodicTask(
      'manga-kan-external-updates',
      _taskName,
      frequency: const Duration(hours: 6),
      constraints: Constraints(networkType: NetworkType.connected),
      existingWorkPolicy: ExistingPeriodicWorkPolicy.keep,
    );
  }

  static Future<void> checkInBackground() async {
    final preferences = await SharedPreferences.getInstance();
    if (preferences.getBool(_enabledKey) != true) return;

    final latest = await _fetchLatestFollowedChapters(preferences);
    final seen = preferences.getStringList(_seenKey)?.toSet() ?? <String>{};
    final fresh = latest.entries.where((entry) => !seen.contains(entry.key));
    for (final entry in fresh.take(10)) {
      final update = entry.value;
      await _notifications.show(
        id: _stableId(entry.key),
        title: '${update.title} has a new chapter',
        body: update.chapterLabel,
        notificationDetails: const NotificationDetails(
          android: AndroidNotificationDetails(
            _channelId,
            'Manga chapter updates',
            channelDescription:
                'New chapters for manga saved in your library.',
            importance: Importance.high,
            priority: Priority.high,
          ),
        ),
        payload: update.url,
      );
      seen.add(entry.key);
    }
    await preferences.setStringList(_seenKey, seen.take(500).toList());
  }

  static Future<Map<String, _FollowedChapterUpdate>> _fetchLatestFollowedChapters(
      SharedPreferences preferences) async {
    final library = MangaLibraryStore(preferences).load();
    final followed = library.where((manga) =>
        manga.sourceId == 'mangadex' &&
        (manga.sourceMangaId ?? '').isNotEmpty).toList(growable: false);
    final client = http.Client();
    try {
      final results = await Future.wait(followed.map((manga) async {
        final uri = Uri.https('api.mangadex.org',
            '/manga/${Uri.encodeComponent(manga.sourceMangaId!)}/feed', {
          'limit': '1',
          'offset': '0',
          'order[publishAt]': 'desc',
          'translatedLanguage[]': 'en',
        });
        final response = await client.get(uri, headers: const {
          'accept': 'application/json',
          'user-agent': 'Manga_kan/1.0 (chapter notifications)',
        }).timeout(const Duration(seconds: 20));
        if (response.statusCode != 200) return null;
        final decoded = jsonDecode(response.body);
        if (decoded is! Map<String, dynamic>) return null;
        final data = decoded['data'];
        if (data is! List || data.isEmpty || data.first is! Map) return null;
        final chapter = Map<String, dynamic>.from(data.first as Map);
        final attributes = chapter['attributes'] is Map
            ? Map<String, dynamic>.from(chapter['attributes'] as Map)
            : <String, dynamic>{};
        final chapterId = chapter['id']?.toString() ?? '';
        if (chapterId.isEmpty) return null;
        final number = attributes['chapter']?.toString();
        final chapterTitle = attributes['title']?.toString();
        final label = [
          if (number != null && number.isNotEmpty) 'Chapter $number',
          if (chapterTitle != null && chapterTitle.isNotEmpty) chapterTitle,
        ].join(' · ');
        final key = 'mangadex:${manga.sourceMangaId}:$chapterId';
        return MapEntry(key, _FollowedChapterUpdate(
          title: manga.title,
          chapterLabel: label.isEmpty ? 'A new chapter is available.' : label,
          url: 'https://mangadex.org/title/${manga.sourceMangaId}',
        ));
      }));
      return Map.fromEntries(results.whereType<MapEntry<String, _FollowedChapterUpdate>>());
    } finally {
      client.close();
    }
  }

  static int _stableId(String value) {
    var hash = 0x811c9dc5;
    for (final unit in value.codeUnits) {
      hash = ((hash ^ unit) * 0x01000193) & 0xffffffff;
    }
    return hash & 0x7fffffff;
  }
}

@pragma('vm:entry-point')
void mangaKanBackgroundDispatcher() {
  WidgetsFlutterBinding.ensureInitialized();
  DartPluginRegistrant.ensureInitialized();
  Workmanager().executeTask((task, inputData) async {
    if (task != _taskName) return true;
    try {
      await MangaKanNotifications.initialize(scheduleIfEnabled: false);
      await MangaKanNotifications.checkInBackground();
      return true;
    } catch (_) {
      return false;
    }
  });
}

class _FollowedChapterUpdate {
  const _FollowedChapterUpdate({required this.title, required this.chapterLabel, required this.url});
  final String title, chapterLabel, url;
}
