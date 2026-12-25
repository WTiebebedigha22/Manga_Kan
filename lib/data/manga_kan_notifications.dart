import 'dart:ui';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:workmanager/workmanager.dart';

import 'app_updates_service.dart';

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

    // Seed the current feed so enabling notifications does not flood the
    // notification shade with old commits and historical releases.
    final service = AppUpdatesService();
    try {
      final current = await service.fetch();
      final ids = current.map((item) => item.id).whereType<String>().take(100);
      final preferences = await SharedPreferences.getInstance();
      await preferences.setStringList(_seenKey, ids.toList());
      await preferences.setBool(_enabledKey, true);
      await _schedule();
      return true;
    } catch (_) {
      return false;
    } finally {
      service.close();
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

    final updates = AppUpdatesService();
    try {
      final items = await updates.fetch();
      final seen = preferences.getStringList(_seenKey)?.toSet() ?? <String>{};
      final fresh = items.where((item) =>
          item.id != null && item.id!.isNotEmpty && !seen.contains(item.id));
      for (final item in fresh.take(5)) {
        await _notifications.show(
          id: _stableId(item.id!),
          title: item.kind == 'Release'
              ? 'Manga_kan release available'
              : 'Manga_kan development update',
          body: item.title,
          notificationDetails: const NotificationDetails(
            android: AndroidNotificationDetails(
              _channelId,
              'Manga_kan updates',
              channelDescription:
                  'New Manga_kan releases and development announcements.',
              importance: Importance.high,
              priority: Priority.high,
            ),
          ),
          payload: item.url.toString(),
        );
        seen.add(item.id!);
      }
      await preferences.setStringList(_seenKey, seen.take(100).toList());
    } finally {
      updates.close();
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
