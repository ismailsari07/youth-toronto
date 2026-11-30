import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:myt_flutter/core/android/android_notifications.dart';

/// What the Android build must declare for push and prayer reminders. A
/// missing receiver is silent: alarms fire and nothing is shown.
void main() {
  final manifest =
      File('android/app/src/main/AndroidManifest.xml').readAsStringSync();
  final gradle = File('android/app/build.gradle.kts').readAsStringSync();

  test('exact alarms: SCHEDULE_EXACT_ALARM on every version, never USE_EXACT_ALARM', () {
    expect(manifest, contains('android.permission.SCHEDULE_EXACT_ALARM"/>'));
    expect(manifest, isNot(contains('android.permission.USE_EXACT_ALARM')));
    expect(
      RegExp(r'SCHEDULE_EXACT_ALARM"\s+android:maxSdkVersion').hasMatch(manifest),
      isFalse,
    );
  });

  test('notifications, boot and the scheduled-notification receivers', () {
    expect(manifest, contains('android.permission.POST_NOTIFICATIONS'));
    expect(manifest, contains('android.permission.RECEIVE_BOOT_COMPLETED'));
    expect(
      manifest,
      contains('com.dexterous.flutterlocalnotifications.ScheduledNotificationReceiver'),
    );
    expect(
      manifest,
      contains('com.dexterous.flutterlocalnotifications.ScheduledNotificationBootReceiver'),
    );
    for (final action in [
      'android.intent.action.BOOT_COMPLETED',
      'android.intent.action.MY_PACKAGE_REPLACED',
      'android.intent.action.QUICKBOOT_POWERON',
    ]) {
      expect(manifest, contains(action));
    }
  });

  test("Firebase's defaults: our icon, our colour, the general channel", () {
    expect(manifest, contains('default_notification_icon'));
    expect(manifest, contains('@drawable/ic_stat_notify'));
    expect(manifest, contains('@color/notification_accent'));
    expect(
      manifest,
      contains('android:value="${AndroidChannels.general}"'),
      reason: 'the manifest default must be a channel the app creates',
    );
  });

  test('no Android backup (secure storage keys stay in the Keystore)', () {
    expect(manifest, contains('android:allowBackup="false"'));
    expect(manifest, contains('@xml/data_extraction_rules'));
    expect(
      File('android/app/src/main/res/xml/data_extraction_rules.xml').existsSync(),
      isTrue,
    );
  });

  test('the notification icon is one colour, in every density', () {
    for (final (density, size) in const [
      ('mdpi', 24),
      ('hdpi', 36),
      ('xhdpi', 48),
      ('xxhdpi', 72),
      ('xxxhdpi', 96),
    ]) {
      final file = File('android/app/src/main/res/drawable-$density/ic_stat_notify.png');
      final icon = img.decodePng(file.readAsBytesSync())!;
      expect((icon.width, icon.height), (size, size), reason: density);
      var marked = 0;
      for (final p in icon) {
        if (p.a == 0) continue;
        marked++;
        // Android draws only the alpha; colour pixels would show as white
        // blocks on some launchers.
        expect((p.r, p.g, p.b), (255, 255, 255), reason: density);
      }
      expect(marked, greaterThan(size * size ~/ 10), reason: '$density is not empty');
    }
  });

  test('package and minSdk as decided', () {
    expect(gradle, contains('applicationId = "ca.papemosque.app"'));
    expect(gradle, contains('minSdk = 24'));
    // Builds without google-services.json (push then stays off).
    expect(gradle, contains('file("google-services.json").exists()'));
  });
}
