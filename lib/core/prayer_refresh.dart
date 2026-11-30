import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'android/android_notifications.dart';
import 'mosque_time.dart';
import 'notification_service.dart';
import 'prayer_month.dart';
import 'prayer_service.dart';
import 'prayer_widget_sync.dart';
import 'reminder_sync.dart';
import 'siri_data_sync.dart';

/// The silent push pape-admin sends after any change to a prayer_cache row
/// dated today or later (debounced on the server): data
/// `{"type": "prayer_refresh"}`, `content-available: 1`, no alert. The app
/// then reschedules its reminders and rewrites the widget from fresh rows.
///
/// iOS delivers these at its own discretion (not after the app was swiped
/// away, often not in Low Power Mode or with Background App Refresh off), so
/// nothing depends on them: launch, resume and pull-to-refresh sync too, and
/// the "open the app" notice on the last scheduled day (see buildNotice)
/// asks the member to open the app before the reminders run out.
const prayerRefreshType = 'prayer_refresh';

bool isPrayerRefresh(Map<String, dynamic> data) => data['type'] == prayerRefreshType;

/// Reminders, widget and Siri's data, together. Never throws. Completes with whether the
/// reminders were rescheduled from fresh rows.
Future<bool> refreshPrayerSchedules() async {
  initMosqueTime();
  PrayerRows.forget();
  final (rescheduled, _, _) = await (
    ReminderSync.sync(),
    PrayerWidgetSync.sync(),
    SiriDataSync.syncEvents(),
  ).wait;
  return rescheduled;
}

/// What a prayer_refresh message and a pull on Prayer run. A variable only
/// so tests can count calls.
Future<bool> Function() prayerRefresh = refreshPrayerSchedules;

/// Any push data that arrives (foreground or, with [background], at
/// [onBackgroundPush]): acts only on prayer_refresh. Every other type is a
/// visible notification, handled when tapped. A background refresh that
/// rescheduled is written down for Profil → Uygulama hakkında.
Future<void> handlePushData(
  Map<String, dynamic> data, {
  bool background = false,
}) async {
  if (!isPrayerRefresh(data)) return;
  final rescheduled = await prayerRefresh();
  if (background && rescheduled) await BackgroundRefreshLog.record(DateTime.now());
}

/// The last time a prayer_refresh silent push rescheduled the reminders in
/// the background, on this device only: shown in the About sheet so a
/// TestFlight check can tell whether iOS delivered the push.
abstract final class BackgroundRefreshLog {
  static const _key = 'last_background_prayer_refresh';

  static Future<void> record(DateTime at) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_key, at.toUtc().toIso8601String());
    } catch (e) {
      debugPrint('BackgroundRefreshLog: saving failed: $e');
    }
  }

  /// In the device's local time; null if it never happened.
  static Future<DateTime?> load() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_key);
      return raw == null ? null : DateTime.tryParse(raw)?.toLocal();
    } catch (_) {
      return null;
    }
  }
}

/// FirebaseMessaging.onBackgroundMessage's handler. On iOS FlutterFire calls
/// it on the app's own engine, so the widget's platform channel in AppDelegate
/// is there too. iOS gives it about 25 seconds. That engine exists once a scene
/// has connected: a launch with no scene runs no Dart, so this doesn't run. The
/// owner accepted that (see "UIScene lifecycle" in CLAUDE.md).
///
/// On Android it runs in an isolate of its own, every time (app in the
/// background or closed), where main() never ran: [initBackgroundIsolate]
/// first.
@pragma('vm:entry-point')
Future<void> onBackgroundPush(RemoteMessage message) async {
  if (isAndroidApp && isPrayerRefresh(message.data)) {
    await initBackgroundIsolate();
  }
  await handlePushData(message.data, background: true);
}

/// What main() sets up and the reminders need, for Android's background push
/// isolate: the mosque's time zone, a read-only Supabase client and the
/// notifications plugin. Each step is tried on its own; one that fails leaves
/// the sync to fail safely (a failed fetch keeps what's scheduled).
@visibleForTesting
Future<void> Function() initBackgroundIsolate = () async {
  try {
    initMosqueTime();
  } catch (_) {
    /* the sync's own initMosqueTime() tries again */
  }
  try {
    await PrayerService.initializeForBackground();
  } catch (_) {
    /* already set up in this isolate; or the fetch fails and keeps what's scheduled */
  }
  try {
    await NotificationService.initialize();
  } catch (_) {
    /* scheduling then fails and keeps what's scheduled */
  }
};
