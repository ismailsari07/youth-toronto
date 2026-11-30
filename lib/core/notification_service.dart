import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:timezone/timezone.dart' as tz;

import 'android/android_notifications.dart';
import 'mosque_time.dart';
import 'notification_sounds.dart';
import 'reminder_settings.dart';

// Android: one reminders channel with the default sound. There is no sound
// choice and no athan recording on Android (decided for the first Play
// release), so ReminderSync always passes the standard sound there.
const _channelId = AndroidChannels.reminders;

/// Android's small notification icon (res/drawable-*/ic_stat_notify.png):
/// the crescent and star, one colour, made by
/// tool/gen_android_notification_icon.py.
const androidNotificationIcon = '@drawable/ic_stat_notify';

/// One reminder to schedule. [at] is an absolute instant (a Toronto
/// TZDateTime), so it fires at the right moment wherever the device is.
typedef Reminder = ({
  int id,
  String title,
  String body,
  tz.TZDateTime at,
  ReminderSound sound,
});

/// The payload of the "open the app" notice: tapping it opens Prayer.
const openPrayerPayload = 'open_prayer';

/// Android shows a push that arrives while the app is open as a local
/// notification; its payload is the push's data as JSON, so a tap routes
/// like a tap on any push. Null for anything else.
Map<String, dynamic>? pushDataFromPayload(String? payload) {
  if (payload == null || !payload.startsWith('{')) return null;
  try {
    final data = jsonDecode(payload);
    return data is Map<String, dynamic> ? data : null;
  } catch (_) {
    return null;
  }
}

/// The local id of a push shown in the foreground: from the notification's
/// id (`nid`), so the same push shown twice replaces itself, and above every
/// reminder id (`day * 10 + prayer`) and the notice (9999).
int foregroundPushId(Map<String, dynamic> data) {
  final key = data['nid'] is String ? data['nid'] as String : jsonEncode(data);
  var h = 0;
  for (final c in key.codeUnits) {
    h = (h * 31 + c) & 0x3fffffff;
  }
  return 100000 + h % 1000000000;
}

class NotificationService {
  static final _plugin = FlutterLocalNotificationsPlugin();
  static final _pushTaps = StreamController<Map<String, dynamic>>.broadcast();

  /// Taps on foreground pushes shown by [showPush] (Android).
  static Stream<Map<String, dynamic>> get pushTaps => _pushTaps.stream;

  /// [onOpenPrayer] runs when the notice is tapped while the app is running
  /// or in the background. A tap that launches the app needs nothing: the
  /// app starts on Prayer.
  static Future<void> initialize({void Function()? onOpenPrayer}) async {
    initMosqueTime();

    // Permissions are requested later via requestPermissions(), not here:
    // this runs before runApp(), and a permission dialog would block the
    // first frame.
    await _plugin.initialize(
      settings: const InitializationSettings(
        android: AndroidInitializationSettings(androidNotificationIcon),
        iOS: DarwinInitializationSettings(
          requestAlertPermission: false,
          requestSoundPermission: false,
          requestBadgePermission: false,
        ),
      ),
      onDidReceiveNotificationResponse: (response) {
        if (response.payload == openPrayerPayload) onOpenPrayer?.call();
        final push = pushDataFromPayload(response.payload);
        if (push != null) _pushTaps.add(push);
      },
    );
  }

  /// The push data of the foreground push whose tap launched the app
  /// (Android), or null.
  static Future<Map<String, dynamic>?> launchPushData() async {
    try {
      final details = await _plugin.getNotificationAppLaunchDetails();
      if (details?.didNotificationLaunchApp != true) return null;
      return pushDataFromPayload(details?.notificationResponse?.payload);
    } catch (_) {
      return null;
    }
  }

  /// Shows a push that arrived while the app is open (Android only: iOS
  /// shows its own banner), in the channel of its kind.
  static Future<void> showPush({
    required String? title,
    required String? body,
    required Map<String, dynamic> data,
    String? channelId,
  }) async {
    try {
      final channel = channelId ?? AndroidChannels.forPush(data);
      await _plugin.show(
        id: foregroundPushId(data),
        title: title,
        body: body,
        payload: jsonEncode(data),
        notificationDetails: NotificationDetails(
          android: AndroidNotificationDetails(
            channel,
            channel,
            importance: Importance.high,
            priority: Priority.high,
          ),
        ),
      );
    } catch (e) {
      debugPrint('NotificationService: showing a push failed');
    }
  }

  /// Asks for notification permission on first use. The OS shows its dialog
  /// only once; later calls return the stored answer without prompting.
  static Future<bool> requestPermissions() async {
    if (isAndroidApp) {
      // Android: the notification dialog (13+) only. Exact alarms are asked
      // by the reminders sheet after its explanation, never from here.
      final state = await AndroidNotifications.request();
      return state == AndroidNotificationState.allowed &&
          await AndroidNotifications.exactAlarmsAllowed();
    }
    try {
      final ios = _plugin.resolvePlatformSpecificImplementation<
          IOSFlutterLocalNotificationsPlugin>();
      if (ios != null) {
        return await ios.requestPermissions(
              alert: true,
              sound: true,
              badge: true,
            ) ??
            false;
      }
      return false;
    } catch (e) {
      debugPrint('NotificationService: permission request failed: $e');
      return false;
    }
  }

  /// Whether iOS currently lets the app show notifications: false once the
  /// member has said no (or turned them off in Settings), null where it
  /// can't be told (other platforms, or before the plugin is ready).
  static Future<bool?> notificationsAllowed() async {
    if (isAndroidApp) {
      // Android: notifications must show AND alarms must be exact, else
      // nothing is scheduled (never a late reminder).
      return await AndroidNotifications.state() ==
              AndroidNotificationState.allowed &&
          await AndroidNotifications.exactAlarmsAllowed();
    }
    try {
      final ios = _plugin.resolvePlatformSpecificImplementation<
          IOSFlutterLocalNotificationsPlugin>();
      if (ios == null) return null;
      final options = await ios.checkPermissions();
      if (options == null) return null;
      return options.isEnabled || options.isProvisionalEnabled;
    } catch (e) {
      debugPrint('NotificationService: permission check failed: $e');
      return null;
    }
  }

  /// Replaces every pending reminder with [reminders] and the "open the app"
  /// [notice], if any. All date/time logic and the 64-slot budget live in
  /// ReminderSync; this only talks to the plugin.
  ///
  /// [channelName] is what Android shows for these notifications in the
  /// system settings; re-creating the channel with the same id renames it
  /// when the app's language changes.
  static Future<void> scheduleReminders(
    List<Reminder> reminders, {
    required String channelName,
    Reminder? notice,
  }) async {
    await cancelAll();

    final android = _plugin.resolvePlatformSpecificImplementation<
        AndroidFlutterLocalNotificationsPlugin>();
    await android?.createNotificationChannel(
      AndroidNotificationChannel(
        _channelId,
        channelName,
        importance: Importance.high,
      ),
    );

    for (final r in reminders) {
      await _plugin.zonedSchedule(
        id: r.id,
        title: r.title,
        body: r.body,
        scheduledDate: r.at,
        notificationDetails: _details(r.sound, channelName),
        androidScheduleMode: AndroidScheduleMode.exactAllowWhileIdle,
      );
    }
    if (notice != null) {
      await _plugin.zonedSchedule(
        id: notice.id,
        title: notice.title,
        body: notice.body,
        scheduledDate: notice.at,
        notificationDetails: _details(notice.sound, channelName),
        androidScheduleMode: AndroidScheduleMode.exactAllowWhileIdle,
        payload: openPrayerPayload,
      );
    }
  }

  /// iOS: a named sound plays that file from the app bundle (or the
  /// default sound if the file is missing); no sound at all for Silent.
  static NotificationDetails _details(ReminderSound sound, String channelName) {
    return NotificationDetails(
      android: AndroidNotificationDetails(
        _channelId,
        channelName,
        importance: Importance.high,
        priority: Priority.high,
      ),
      iOS: switch (sound) {
        ReminderSound.athan => const DarwinNotificationDetails(
            presentSound: true,
            sound: NotificationSounds.athanFile,
          ),
        ReminderSound.standard =>
          const DarwinNotificationDetails(presentSound: true),
        ReminderSound.silent =>
          const DarwinNotificationDetails(presentSound: false),
      },
    );
  }

  /// Every pending reminder and the notice. iOS also clears delivered ones;
  /// Android only what's pending, because clearing there would also empty
  /// the tray of every push.
  static Future<void> cancelAll() async {
    if (isAndroidApp) return cancelPending();
    await _plugin.cancelAll();
  }

  /// Cancels every scheduled reminder that hasn't fired yet; leaves the ones
  /// already in Notification Center.
  static Future<void> cancelPending() async {
    await _plugin.cancelAllPendingNotifications();
  }
}
