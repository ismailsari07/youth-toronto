import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../l10n/l10n.dart';

/// Android's notification permissions, channels and settings screens, in one
/// place for push and the prayer reminders (since the first Play release).
///
/// Permissions:
/// - POST_NOTIFICATIONS (Android 13+). Android never says "not asked yet",
///   so the app remembers whether it asked ([AndroidNotificationState]).
///   Below 13 notifications are on unless the member switched them off.
/// - SCHEDULE_EXACT_ALARM (Android 12+), for reminders only. Asked from the
///   reminders sheet after its explanation, never on its own. Refused means
///   nothing is scheduled at all: an inexact alarm can be minutes late, and a
///   prayer notification must never fire at a wrong time.
bool get isAndroidApp =>
    !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

/// The notification channels (Android 8+), all created by the app with
/// names in its language. Ids never change: Android keeps each channel's
/// settings by id, and the sender names them (`android.notification.channel_id`).
abstract final class AndroidChannels {
  static const reminders = 'prayer_reminders';
  static const events = 'events';
  static const announcements = 'announcements';

  /// Broadcasts, test sends, anything the sender doesn't name; also the
  /// manifest's default channel for Firebase.
  static const general = 'general';

  /// The channel of a push, from its data's `type` (the notification kind).
  static String forPush(Map<String, dynamic> data) => switch (data['type']) {
    'event' => events,
    'announcement' || 'news' => announcements,
    _ => general,
  };
}

/// What Android allows for this app's notifications right now.
enum AndroidNotificationState {
  /// Notifications can show.
  allowed,

  /// Android 13+ and the app never asked: the system dialog can appear.
  notAsked,

  /// Refused, or switched off in Android's settings: only the settings
  /// screen can change it.
  blocked,
}

/// The plugin calls, replaceable in tests.
class AndroidNotificationBackend {
  const AndroidNotificationBackend();

  static const _settings = MethodChannel('ca.papemosque.app/android');

  AndroidFlutterLocalNotificationsPlugin? get _plugin =>
      FlutterLocalNotificationsPlugin()
          .resolvePlatformSpecificImplementation<
            AndroidFlutterLocalNotificationsPlugin
          >();

  Future<bool> notificationsEnabled() async =>
      await _plugin?.areNotificationsEnabled() ?? false;

  /// The Android 13 dialog (nothing below 13); whether notifications are on.
  Future<bool> requestNotifications() async =>
      await _plugin?.requestNotificationsPermission() ?? false;

  Future<bool> exactAlarmsAllowed() async =>
      await _plugin?.canScheduleExactNotifications() ?? false;

  /// Opens Android's "Alarms & reminders" page for this app (Android 12+).
  Future<void> requestExactAlarms() async {
    await _plugin?.requestExactAlarmsPermission();
  }

  Future<void> createChannel(AndroidNotificationChannel channel) async {
    await _plugin?.createNotificationChannel(channel);
  }

  Future<bool> openNotificationSettings() async =>
      await _settings.invokeMethod<bool>('openNotificationSettings') ?? false;
}

abstract final class AndroidNotifications {
  @visibleForTesting
  static AndroidNotificationBackend backend =
      const AndroidNotificationBackend();

  static const _askedKey = 'android_notifications_asked';

  static Future<AndroidNotificationState> state() async {
    try {
      if (await backend.notificationsEnabled()) {
        return AndroidNotificationState.allowed;
      }
      final prefs = await SharedPreferences.getInstance();
      return prefs.getBool(_askedKey) ?? false
          ? AndroidNotificationState.blocked
          : AndroidNotificationState.notAsked;
    } catch (e) {
      debugPrint('AndroidNotifications: state failed');
      return AndroidNotificationState.blocked;
    }
  }

  /// Shows Android's dialog when it still can; returns the state after.
  /// Push and the reminders share it, so a refusal in one is seen by both.
  static Future<AndroidNotificationState> request() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(_askedKey, true);
      await backend.requestNotifications();
    } catch (e) {
      debugPrint('AndroidNotifications: request failed');
    }
    return state();
  }

  static Future<bool> exactAlarmsAllowed() async {
    try {
      return await backend.exactAlarmsAllowed();
    } catch (_) {
      return false;
    }
  }

  /// Opens Android's "Alarms & reminders" switch for the app. The answer
  /// arrives when the member comes back (the sheet checks on resume).
  static Future<void> requestExactAlarms() async {
    try {
      await backend.requestExactAlarms();
    } catch (_) {
      /* nothing opened; the sheet keeps its note */
    }
  }

  static Future<void> openNotificationSettings() async {
    try {
      await backend.openNotificationSettings();
    } catch (_) {
      /* the button simply doesn't navigate */
    }
  }

  /// Creates (or renames, in the app's language) every channel. Safe to call
  /// often: Android keeps each channel's importance and sound as the member
  /// left them and only updates the name.
  static Future<void> ensureChannels(AppLocalizations l) async {
    if (!isAndroidApp) return;
    try {
      for (final (id, name) in [
        (AndroidChannels.reminders, l.prayerReminders),
        (AndroidChannels.events, l.events),
        (AndroidChannels.announcements, l.announcements),
        (AndroidChannels.general, l.androidChannelGeneral),
      ]) {
        // Default sound for all (no athan or sound choice on Android).
        await backend.createChannel(
          AndroidNotificationChannel(id, name, importance: Importance.high),
        );
      }
    } catch (e) {
      debugPrint('AndroidNotifications: channels failed');
    }
  }
}

/// [AndroidNotifications.ensureChannels] in the language the app shows now:
/// at launch and after a language change. Does nothing off Android.
Future<void> refreshAndroidChannels() async {
  if (!isAndroidApp) return;
  await AndroidNotifications.ensureChannels(await currentAppLocalizations());
}
