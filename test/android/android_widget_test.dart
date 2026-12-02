import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:myt_flutter/core/models.dart';
import 'package:myt_flutter/core/mosque_time.dart';
import 'package:myt_flutter/core/prayer_days.dart';
import 'package:myt_flutter/core/prayer_service.dart';
import 'package:myt_flutter/core/prayer_widget_sync.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Android's home-screen widget (since 1.4.1): the app writes the iOS widget's
/// document through home_widget; the Kotlin side reads it (its logic has JVM
/// tests: android/app/src/test, ./gradlew :app:testDebugUnitTest).
PrayerDay _row(int offset) {
  final now = mosqueNow();
  final day = DateTime(now.year, now.month, now.day + offset);
  return (
    date: mosqueDateKey(day),
    payload: PrayerCachePayload(
      dailyPrayerTimes: const [
        DailyPrayerItem(name: 'Fajr', time: '05:43', iqamah: '06:15'),
        DailyPrayerItem(name: 'Sunrise', time: '07:11'),
        DailyPrayerItem(name: 'Dhuhr', time: '1:11', iqamah: '1:30'),
        DailyPrayerItem(name: 'Asr', time: '4:23', iqamah: '4:40'),
        DailyPrayerItem(name: 'Maghrib', time: '7:02', iqamah: '7:10'),
        DailyPrayerItem(name: 'Isha', time: '8:19', iqamah: '8:45'),
      ],
      hijriDate: '',
      gregorianDate: diyanetDate(day),
    ),
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(initMosqueTime);

  const homeWidget = MethodChannel('home_widget');
  late List<MethodCall> calls;

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    calls = [];
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(homeWidget, (call) async {
      calls.add(call);
      return true;
    });
    PrayerWidgetSync.fetchDays = ({required first, required last}) async =>
        [for (var i = first; i <= last; i++) _row(i)];
  });
  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(homeWidget, null);
    PrayerWidgetSync.fetchDays = PrayerService.fetchDays;
    debugDefaultTargetPlatformOverride = null;
  });

  test('Android: the document goes to home_widget, then both widgets redraw', () async {
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    await PrayerWidgetSync.sync();
    final save = calls.firstWhere((c) => c.method == 'saveWidgetData');
    final args = save.arguments as Map;
    expect(args['id'], PrayerWidgetSync.dataKey);
    final doc = jsonDecode(args['data'] as String) as Map<String, dynamic>;
    expect(doc['version'], 1);
    expect((doc['prayers'] as List), isNotEmpty);
    final redrawn = [
      for (final c in calls)
        if (c.method == 'updateWidget') (c.arguments as Map)['qualifiedAndroidName'],
    ];
    expect(redrawn, PrayerWidgetSync.androidProviders);
    expect(calls.indexOf(save), lessThan(calls.indexWhere((c) => c.method == 'updateWidget')));
  });

  test('elsewhere (not iOS or Android) nothing is written', () async {
    debugDefaultTargetPlatformOverride = TargetPlatform.linux;
    await PrayerWidgetSync.sync();
    expect(calls, isEmpty);
  });

  group('the Kotlin side matches', () {
    final kotlinDir = 'android/app/src/main/kotlin/ca/papemosque/app/widget';
    final provider = File('$kotlinDir/PrayerWidgetProvider.kt').readAsStringSync();
    final kotlinText = File('$kotlinDir/WidgetText.kt').readAsStringSync();
    final swift = File('ios/PrayerWidget/PrayerWidget.swift').readAsStringSync();
    final manifest = File('android/app/src/main/AndroidManifest.xml').readAsStringSync();

    test('the data key', () {
      expect(provider, contains('const val DATA_KEY = "${PrayerWidgetSync.dataKey}"'));
      expect(swift, contains('private let dataKey = "${PrayerWidgetSync.dataKey}"'));
    });

    test('the providers the app redraws exist and are registered', () {
      for (final name in PrayerWidgetSync.androidProviders) {
        final cls = name.split('.').last;
        expect(provider, contains('class $cls : PrayerWidgetProvider()'));
        expect(manifest, contains('android:name=".widget.$cls"'));
      }
      for (final kind in ['small', 'medium']) {
        expect(manifest, contains('@xml/prayer_widget_${kind}_info'));
        expect(File('android/app/src/main/res/xml/prayer_widget_${kind}_info.xml').existsSync(), isTrue);
      }
    });

    test('"open the app" says the same as on iOS, in every language', () {
      final swiftOpen = RegExp(r'openApp: "([^"]+)"').allMatches(swift).map((m) => m[1]).toSet();
      final kotlinOpen = RegExp(r'"(?:fr|tr)" -> "([^"]+)"|else -> "([^"]+)"')
          .allMatches(kotlinText)
          .map((m) => m[1] ?? m[2])
          .toSet();
      expect(swiftOpen, hasLength(3));
      expect(kotlinOpen, swiftOpen);
    });

    test('the widget opens the Prayer tab like the iOS one, with no exported scheme', () {
      expect(provider, contains('"papemosque:///prayer"'));
      expect(swift, contains('"papemosque:///prayer"'));
      expect(manifest, contains('android:name="flutter_deeplinking_enabled"'));
      expect(manifest, isNot(contains('android:scheme="papemosque"')));
    });

    test('picker names and descriptions in TR, EN and FR', () {
      for (final dir in ['values', 'values-tr', 'values-fr']) {
        final s = File('android/app/src/main/res/$dir/widget_strings.xml').readAsStringSync();
        for (final key in [
          'widget_small_label',
          'widget_medium_label',
          'widget_small_description',
          'widget_medium_description',
        ]) {
          expect(s, contains('name="$key"'), reason: '$dir $key');
        }
      }
    });

    test('widget layouts use only view classes Android widgets may inflate', () {
      // RemoteViews refuses anything else ("Can't load widget"), even a plain
      // View or Space spacer.
      const allowed = {
        'FrameLayout', 'LinearLayout', 'RelativeLayout', 'GridLayout', 'TextView', 'ImageView',
        'ImageButton', 'Button', 'Chronometer', 'ProgressBar', 'AnalogClock', 'ViewFlipper',
        'ListView', 'GridView', 'StackView', 'AdapterViewFlipper', 'ViewStub', 'include', 'merge',
      };
      final layouts = Directory('android/app/src/main/res/layout')
          .listSync()
          .whereType<File>()
          .where((f) => f.path.split('/').last.startsWith('prayer_widget'));
      expect(layouts, isNotEmpty);
      for (final f in layouts) {
        final tags = RegExp(r'<([A-Za-z][\w.]*)').allMatches(f.readAsStringSync()).map((m) => m[1]!);
        for (final tag in tags) {
          expect(allowed, contains(tag), reason: '${f.path}: <$tag>');
        }
      }
    });
  });
}
