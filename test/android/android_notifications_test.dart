import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:myt_flutter/core/android/android_notifications.dart';
import 'package:myt_flutter/core/auth_service.dart';
import 'package:myt_flutter/core/models.dart';
import 'package:myt_flutter/core/mosque_time.dart';
import 'package:myt_flutter/core/notification_service.dart';
import 'package:myt_flutter/core/prayer_days.dart';
import 'package:myt_flutter/core/prayer_service.dart';
import 'package:myt_flutter/core/push/push_api.dart';
import 'package:myt_flutter/core/reminder_settings.dart';
import 'package:myt_flutter/core/reminder_sync.dart';
import 'package:myt_flutter/features/prayer/widgets/exact_alarm_sheet.dart';
import 'package:myt_flutter/features/prayer/widgets/reminders_sheet.dart';
import 'package:myt_flutter/l10n/l10n.dart';
import 'package:myt_flutter/shared/providers/reminders_provider.dart';
import 'package:myt_flutter/theme/app_theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Android's two permissions, as a test sets them.
class FakeAndroidBackend extends AndroidNotificationBackend {
  bool enabled = false;
  bool grantOnRequest = false;
  bool exact = false;
  int notificationRequests = 0;
  int exactRequests = 0;
  int settingsOpened = 0;
  final channels = <String, String>{};

  @override
  Future<bool> notificationsEnabled() async => enabled;

  @override
  Future<bool> requestNotifications() async {
    notificationRequests++;
    if (grantOnRequest) enabled = true;
    return enabled;
  }

  @override
  Future<bool> exactAlarmsAllowed() async => exact;

  @override
  Future<void> requestExactAlarms() async => exactRequests++;

  @override
  Future<void> createChannel(AndroidNotificationChannel channel) async =>
      channels[channel.id] = channel.name;

  @override
  Future<bool> openNotificationSettings() async {
    settingsOpened++;
    return true;
  }
}

PrayerDay _tomorrow() {
  final now = mosqueNow();
  final day = DateTime(now.year, now.month, now.day + 1);
  return (
    date: mosqueDateKey(day),
    payload: PrayerCachePayload(
      dailyPrayerTimes: const [
        DailyPrayerItem(name: 'Fajr', time: '05:01', iqamah: '05:30'),
        DailyPrayerItem(name: 'Dhuhr', time: '1:01', iqamah: '1:30'),
        DailyPrayerItem(name: 'Asr', time: '3:01', iqamah: '3:30'),
        DailyPrayerItem(name: 'Maghrib', time: '6:01', iqamah: '6:10'),
        DailyPrayerItem(name: 'Isha', time: '8:01', iqamah: '8:30'),
      ],
      hijriDate: '',
      gregorianDate: diyanetDate(day),
    ),
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(initMosqueTime);

  late FakeAndroidBackend backend;
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    backend = FakeAndroidBackend();
    AndroidNotifications.backend = backend;
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
  });
  tearDown(() {
    AndroidNotifications.backend = const AndroidNotificationBackend();
    debugDefaultTargetPlatformOverride = null;
  });

  group('notification permission', () {
    test('never asked and off: the dialog can still appear', () async {
      expect(await AndroidNotifications.state(), AndroidNotificationState.notAsked);
    });

    test('on (Android 12 and below by default, or granted)', () async {
      backend.enabled = true;
      expect(await AndroidNotifications.state(), AndroidNotificationState.allowed);
    });

    test('asked and refused: only settings can change it', () async {
      expect(await AndroidNotifications.request(), AndroidNotificationState.blocked);
      expect(backend.notificationRequests, 1);
      // The refusal is remembered for push and reminders alike.
      expect(await AndroidNotifications.state(), AndroidNotificationState.blocked);
    });

    test('asked and granted', () async {
      backend.grantOnRequest = true;
      expect(await AndroidNotifications.request(), AndroidNotificationState.allowed);
    });
  });

  group('reminders need notifications AND exact alarms', () {
    test('notifications on, alarms not exact: not allowed', () async {
      backend.enabled = true;
      expect(await NotificationService.notificationsAllowed(), isFalse);
    });

    test('both on: allowed', () async {
      backend
        ..enabled = true
        ..exact = true;
      expect(await NotificationService.notificationsAllowed(), isTrue);
    });

    test('turning reminders on asks for notifications, never for exact alarms', () async {
      backend.grantOnRequest = true;
      expect(await NotificationService.requestPermissions(), isFalse);
      expect(backend.notificationRequests, 1);
      expect(backend.exactRequests, 0);
    });

    test('no saved choice: off on Android, even with both permissions', () async {
      backend
        ..enabled = true
        ..exact = true;
      expect((await ReminderSync.loadSettings()).enabled, isFalse);
    });

    test('a saved "on" still wins', () async {
      SharedPreferences.setMockInitialValues({'prayer_reminders_enabled': true});
      expect((await ReminderSync.loadSettings()).enabled, isTrue);
    });
  });

  group('sync on Android', () {
    late List<List<Reminder>> scheduled;
    late int fetches;
    setUp(() {
      SharedPreferences.setMockInitialValues({'prayer_reminders_enabled': true});
      scheduled = [];
      fetches = 0;
      ReminderSync.fetchDays = ({required first, required last}) async {
        fetches++;
        return [_tomorrow()];
      };
      ReminderSync.schedule = (reminders, {required channelName, notice}) async {
        scheduled.add(reminders);
      };
    });
    tearDown(() {
      ReminderSync.fetchDays = PrayerService.fetchDays;
      ReminderSync.schedule = NotificationService.scheduleReminders;
    });

    test('exact alarms refused: nothing fetched, nothing scheduled (never late ones)', () async {
      backend.enabled = true;
      expect(await ReminderSync.sync(), isFalse);
      expect(fetches, 0);
      expect(scheduled, isEmpty);
    });

    test('notifications refused: nothing scheduled', () async {
      backend.exact = true;
      expect(await ReminderSync.sync(), isFalse);
      expect(scheduled, isEmpty);
    });

    test('both allowed: real rows only, default sound, on the athan', () async {
      backend
        ..enabled = true
        ..exact = true;
      expect(await ReminderSync.sync(), isTrue);
      final reminders = scheduled.single;
      expect(reminders, hasLength(5));
      expect(reminders.map((r) => r.sound).toSet(), {ReminderSound.standard});
      // An absolute instant on Toronto's clock: a time-zone or clock change
      // on the phone doesn't move it.
      expect(reminders.first.at.location.name, 'America/Toronto');
      expect(reminders.first.at.hour, 5);
      expect(reminders.first.at.minute, 1);
    });

    test('a saved athan choice from iOS habits is ignored on Android', () async {
      SharedPreferences.setMockInitialValues({
        'prayer_reminders_enabled': true,
        'prayer_reminders_sound': 'silent',
      });
      backend
        ..enabled = true
        ..exact = true;
      await ReminderSync.sync();
      expect(scheduled.single.map((r) => r.sound).toSet(), {ReminderSound.standard});
    });
  });

  group('pushes', () {
    test('channel per kind', () {
      expect(AndroidChannels.forPush({'type': 'event'}), 'events');
      expect(AndroidChannels.forPush({'type': 'announcement'}), 'announcements');
      expect(AndroidChannels.forPush({'type': 'news'}), 'announcements');
      expect(AndroidChannels.forPush({'type': 'broadcast'}), 'general');
      expect(AndroidChannels.forPush({'type': 'test'}), 'general');
      expect(AndroidChannels.forPush({}), 'general');
    });

    test('a foreground push keeps its data for the tap, and only push payloads parse', () {
      const data = {'nid': 'n1', 'type': 'event', 'event_id': 'x'};
      expect(pushDataFromPayload('{"nid":"n1","type":"event","event_id":"x"}'), data);
      expect(pushDataFromPayload(openPrayerPayload), isNull);
      expect(pushDataFromPayload(null), isNull);
      expect(pushDataFromPayload('{broken'), isNull);
    });

    test('foreground ids: stable per notification, clear of reminders and the notice', () {
      final a = foregroundPushId({'nid': 'abc'});
      expect(a, foregroundPushId({'nid': 'abc', 'type': 'event'}));
      expect(a, isNot(foregroundPushId({'nid': 'abd'})));
      for (final nid in ['a', 'zzzzzzzzzzzzzzzzzzzz', '00000000-0000']) {
        final id = foregroundPushId({'nid': nid});
        expect(id, greaterThan(9999 + 63 * 10));
        expect(id, lessThan(1 << 31));
      }
    });

    test('the device registers as android', () {
      expect(DevicePayload.platform, 'android');
      debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
      expect(DevicePayload.platform, 'ios');
    });

    test('every channel is created, named in the app language', () async {
      final l = lookupAppLocalizations(const Locale('tr'));
      await AndroidNotifications.ensureChannels(l);
      expect(backend.channels, {
        'prayer_reminders': l.prayerReminders,
        'events': l.events,
        'announcements': l.announcements,
        'general': l.androidChannelGeneral,
      });
    });
  });

  group('reminders sheet on Android', () {
    // Widget tests set the platform through their variant.
    setUp(() => debugDefaultTargetPlatformOverride = null);
    final android = TargetPlatformVariant.only(TargetPlatform.android);

    Future<void> open(WidgetTester tester, {required bool enabled, String lang = 'en'}) async {
      tester.view.physicalSize = const Size(360, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      SharedPreferences.setMockInitialValues({'prayer_reminders_enabled': enabled});
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            athanBundledProvider.overrideWith((ref) async => false),
          ],
          child: MaterialApp(
            theme: appLightTheme,
            locale: Locale(lang),
            supportedLocales: AppLocalizations.supportedLocales,
            localizationsDelegates: const [
              AppLocalizations.delegate,
              GlobalMaterialLocalizations.delegate,
              GlobalWidgetsLocalizations.delegate,
              GlobalCupertinoLocalizations.delegate,
            ],
            home: Builder(
              builder: (context) => Scaffold(
                body: Center(
                  child: TextButton(
                    onPressed: () => showRemindersSheet(context),
                    child: const Text('open'),
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
    }

    testWidgets('no sound choice', (tester) async {
      backend
        ..enabled = true
        ..exact = true;
      await open(tester, enabled: true);
      final l = lookupAppLocalizations(const Locale('en'));
      expect(find.text(l.prayerNotifications), findsWidgets);
      expect(find.text(l.notificationSound), findsNothing);
      expect(find.text(l.soundSilent), findsNothing);
      expect(find.text(l.androidExactAlarmOffNote), findsNothing);
    }, variant: android);

    testWidgets('on but not exact: the note, and Allow explains first', (tester) async {
      backend.enabled = true;
      await open(tester, enabled: true);
      final l = lookupAppLocalizations(const Locale('en'));
      expect(find.text(l.androidExactAlarmOffNote), findsOneWidget);
      await tester.tap(find.text(l.androidExactAlarmAllow));
      await tester.pumpAndSettle();
      expect(find.byType(ExactAlarmSheet), findsOneWidget);
      expect(backend.exactRequests, 0, reason: 'nothing opens before Continue');
      await tester.tap(find.text(l.continueButton));
      await tester.pumpAndSettle();
      expect(backend.exactRequests, 1);
    }, variant: android);

    testWidgets('"Not now" opens nothing', (tester) async {
      backend.enabled = true;
      await open(tester, enabled: true);
      final l = lookupAppLocalizations(const Locale('en'));
      await tester.tap(find.text(l.androidExactAlarmAllow));
      await tester.pumpAndSettle();
      await tester.tap(find.text(l.pushPromptLater));
      await tester.pumpAndSettle();
      expect(backend.exactRequests, 0);
    }, variant: android);

    testWidgets('notifications refused: Android settings, not the iOS text', (tester) async {
      SharedPreferences.setMockInitialValues({'android_notifications_asked': true});
      await AndroidNotifications.request();
      await open(tester, enabled: true);
      final l = lookupAppLocalizations(const Locale('en'));
      expect(find.text(l.androidRemindersDeniedNote), findsOneWidget);
      expect(find.text(l.remindersDeniedNote), findsNothing);
      await tester.tap(find.text(l.androidOpenSettings));
      await tester.pumpAndSettle();
      expect(backend.settingsOpened, 1);
    }, variant: android);

    for (final lang in ['tr', 'en', 'fr']) {
      testWidgets('$lang: the explanation fits a 360 dp phone', (tester) async {
        backend.enabled = true;
        await open(tester, enabled: true, lang: lang);
        final l = lookupAppLocalizations(Locale(lang));
        await tester.tap(find.text(l.androidExactAlarmAllow));
        await tester.pumpAndSettle();
        expect(find.text(l.androidExactAlarmTitle), findsOneWidget);
        expect(find.text(l.androidExactAlarmSteps), findsOneWidget);
        expect(tester.takeException(), isNull);
      }, variant: android);
    }
  });

  test('deleting an Apple-made account on Android says why it needs an iPhone', () {
    final l = lookupAppLocalizations(const Locale('en'));
    expect(
      authErrorText(l, (kind: AuthFailure.appleOnlyOnIphone, serverMessage: null)),
      l.androidErrorDeleteAppleAccount,
    );
  });
}
