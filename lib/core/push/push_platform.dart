import 'dart:async';
import 'dart:io' show Platform;

import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:url_launcher/url_launcher.dart';

import '../android/android_notifications.dart';
import '../notification_service.dart';
import '../prayer_refresh.dart';
import 'push_prompt.dart';

/// The device side of push: iOS permission, the FCM token and taps. Behind
/// an interface so Android, Linux (screenshots) and tests run without
/// Firebase.
abstract class PushPlatform {
  Future<PushPermission> status();

  /// Shows the iOS prompt if iOS hasn't asked yet; returns the answer.
  Future<PushPermission> request();

  /// The FCM token, once iOS has given the app its APNs token; null if
  /// that doesn't happen within a few seconds.
  Future<String?> token();

  Stream<String> get tokenRefresh;

  /// Data of notifications tapped while the app was running or in the
  /// background (the foreground banner included).
  Stream<Map<String, dynamic>> get opened;

  /// Data of the notification that launched the app, if one did.
  Future<Map<String, dynamic>?> initialOpen();

  /// Data of messages that arrive while the app is open, silent ones
  /// (prayer_refresh) included. In the background they go to
  /// [onBackgroundPush] instead.
  Stream<Map<String, dynamic>> get received;

  /// This app's page in the iOS Settings app.
  Future<void> openSystemSettings();

  /// Starts Firebase on iOS and Android; anywhere else (or if it fails, e.g.
  /// an Android build without google-services.json) push is off.
  static Future<PushPlatform> start() async {
    if (kIsWeb || !(Platform.isIOS || Platform.isAndroid)) {
      return const UnsupportedPushPlatform();
    }
    try {
      await Firebase.initializeApp();
      // Silent prayer_refresh pushes while the app is in the background
      // (Android: also while it's closed, in an isolate of its own).
      FirebaseMessaging.onBackgroundMessage(onBackgroundPush);
      if (Platform.isAndroid) return AndroidPushPlatform();
      // The system banner while the app is open; tapping it arrives on
      // [opened] like any other tap. No badge anywhere.
      await FirebaseMessaging.instance
          .setForegroundNotificationPresentationOptions(
        alert: true,
        sound: true,
        badge: false,
      );
      return FirebasePushPlatform();
    } catch (e) {
      debugPrint('Push: Firebase did not start');
      return const UnsupportedPushPlatform();
    }
  }
}

class FirebasePushPlatform implements PushPlatform {
  final _messaging = FirebaseMessaging.instance;

  static PushPermission _map(AuthorizationStatus s) => switch (s) {
        AuthorizationStatus.authorized ||
        AuthorizationStatus.provisional =>
          PushPermission.authorized,
        AuthorizationStatus.denied ||
        AuthorizationStatus.deniedPermanently =>
          PushPermission.denied,
        AuthorizationStatus.notDetermined => PushPermission.notDetermined,
      };

  @override
  Future<PushPermission> status() async =>
      _map((await _messaging.getNotificationSettings()).authorizationStatus);

  @override
  Future<PushPermission> request() async => _map((await _messaging
          .requestPermission(alert: true, badge: false, sound: true))
      .authorizationStatus);

  @override
  Future<String?> token() async {
    // getToken() fails on iOS until the APNs token has arrived.
    for (final seconds in const [0, 1, 2, 4, 8]) {
      if (seconds > 0) await Future<void>.delayed(Duration(seconds: seconds));
      try {
        if (await _messaging.getAPNSToken() != null) {
          return await _messaging.getToken();
        }
      } catch (_) {
        /* not yet */
      }
    }
    debugPrint('Push: no APNs token yet');
    return null;
  }

  @override
  Stream<String> get tokenRefresh => _messaging.onTokenRefresh;

  @override
  Stream<Map<String, dynamic>> get opened =>
      FirebaseMessaging.onMessageOpenedApp.map((m) => m.data);

  @override
  Future<Map<String, dynamic>?> initialOpen() async =>
      (await _messaging.getInitialMessage())?.data;

  @override
  Stream<Map<String, dynamic>> get received =>
      FirebaseMessaging.onMessage.map((m) => m.data);

  @override
  Future<void> openSystemSettings() async {
    try {
      await launchUrl(Uri.parse('app-settings:'));
    } catch (_) {
      /* Settings didn't open; nothing else to do */
    }
  }
}

/// Android (since the first Play release). What differs from iOS:
/// - Permission: Android 13+'s dialog, shared with the reminders
///   ([AndroidNotifications]); "not determined" is "never asked by us".
/// - Token: no APNs step, getToken() works at once (retried briefly offline).
/// - While the app is open Android shows nothing for a push, so the app
///   shows it ([NotificationService.showPush]) in its kind's channel; taps on
///   those arrive on [opened] too, and one that launched the app on
///   [initialOpen].
/// - Settings: the app's notification page in Android's settings.
class AndroidPushPlatform extends FirebasePushPlatform {
  AndroidPushPlatform() {
    FirebaseMessaging.onMessage.listen(_showInForeground);
  }

  static PushPermission _map(AndroidNotificationState s) => switch (s) {
    AndroidNotificationState.allowed => PushPermission.authorized,
    AndroidNotificationState.notAsked => PushPermission.notDetermined,
    AndroidNotificationState.blocked => PushPermission.denied,
  };

  static void _showInForeground(RemoteMessage m) {
    final n = m.notification;
    if (n == null) return; // data only (prayer_refresh): nothing to show
    NotificationService.showPush(
      title: n.title,
      body: n.body,
      data: m.data,
      channelId: n.android?.channelId,
    );
  }

  @override
  Future<PushPermission> status() async =>
      _map(await AndroidNotifications.state());

  @override
  Future<PushPermission> request() async =>
      _map(await AndroidNotifications.request());

  @override
  Future<String?> token() async {
    for (final seconds in const [0, 2, 4]) {
      if (seconds > 0) await Future<void>.delayed(Duration(seconds: seconds));
      try {
        final token = await _messaging.getToken();
        if (token != null) return token;
      } catch (_) {
        /* offline or Play services busy: try again */
      }
    }
    debugPrint('Push: no FCM token yet');
    return null;
  }

  @override
  Stream<Map<String, dynamic>> get opened => _merge(
    FirebaseMessaging.onMessageOpenedApp.map((m) => m.data),
    NotificationService.pushTaps,
  );

  @override
  Future<Map<String, dynamic>?> initialOpen() async =>
      (await _messaging.getInitialMessage())?.data ??
      await NotificationService.launchPushData();

  @override
  Future<void> openSystemSettings() =>
      AndroidNotifications.openNotificationSettings();

  static Stream<T> _merge<T>(Stream<T> a, Stream<T> b) {
    late final StreamController<T> controller;
    final subs = <StreamSubscription<T>>[];
    controller = StreamController<T>.broadcast(
      onListen: () {
        subs
          ..add(a.listen(controller.add))
          ..add(b.listen(controller.add));
      },
      onCancel: () {
        for (final s in subs) {
          s.cancel();
        }
        subs.clear();
      },
    );
    return controller.stream;
  }
}

class UnsupportedPushPlatform implements PushPlatform {
  const UnsupportedPushPlatform();

  @override
  Future<PushPermission> status() async => PushPermission.unsupported;

  @override
  Future<PushPermission> request() async => PushPermission.unsupported;

  @override
  Future<String?> token() async => null;

  @override
  Stream<String> get tokenRefresh => const Stream.empty();

  @override
  Stream<Map<String, dynamic>> get opened => const Stream.empty();

  @override
  Future<Map<String, dynamic>?> initialOpen() async => null;

  @override
  Stream<Map<String, dynamic>> get received => const Stream.empty();

  @override
  Future<void> openSystemSettings() async {}
}
