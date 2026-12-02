import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:home_widget/home_widget.dart';

import '../l10n/l10n.dart';
import '../shared/formatters.dart';
import 'android/android_notifications.dart';
import 'mosque_time.dart';
import 'prayer_days.dart';
import 'prayer_service.dart';
import 'siri_data_sync.dart';

/// Feeds the iOS home-screen and lock-screen widgets (ios/PrayerWidget) and,
/// since 1.4.1, Android's home-screen widgets (android/app/src/main/kotlin/
/// ca/papemosque/app/widget): the same document, through home_widget's store
/// (SharedPreferences) on Android, the App Group on iOS.
///
/// The widget never touches the network: it reads one JSON document the app
/// writes into the shared App Group, holding up to two weeks of prayer
/// instants with their names and times already localised and formatted. It
/// builds its own timeline from that, so it stays right for days without
/// the app opening, and shows "open the app" once the data runs out.
///
/// Times come from the same rows and day rules as the reminders
/// ([scheduleDays]: real rows only, nothing filled in), on the mosque's
/// clock. Only prayer times are stored.
class PrayerWidgetSync {
  static const _channel = MethodChannel('ca.papemosque.app/prayer_widget');

  /// The key both widgets read (Swift `dataKey`, Kotlin `DATA_KEY`).
  static const dataKey = 'prayer_widget_data';

  /// Android's widget providers, redrawn after every write.
  static const androidProviders = [
    'ca.papemosque.app.widget.SmallPrayerWidget',
    'ca.papemosque.app.widget.MediumPrayerWidget',
  ];

  /// Where the document goes; replaceable in tests.
  @visibleForTesting
  static Future<void> Function(String json) write = _writeToPlatform;

  @visibleForTesting
  static Future<List<PrayerDay>> Function({required int first, required int last})
      fetchDays = PrayerService.fetchDays;

  static Future<void> _writeToPlatform(String json) async {
    if (isAndroidApp) {
      await HomeWidget.saveWidgetData<String>(dataKey, json);
      for (final provider in androidProviders) {
        await HomeWidget.updateWidget(qualifiedAndroidName: provider);
      }
      return;
    }
    await _channel.invokeMethod<void>('update', json);
  }

  /// Yesterday (so the widget knows which window it starts in), today and
  /// the next 13 days: whatever of that prayer_cache really holds.
  static const _firstDay = -1;
  static const _dayCount = 15;

  static Future<void>? _inFlight;
  static bool _rerun = false;

  /// The last rows fetched, so a language change while offline can still
  /// rewrite the widget in the new language.
  static List<PrayerDay>? _lastDays;

  /// Safe to call any time; never throws. A call during a run queues one
  /// fresh run afterwards. Does nothing off iOS and Android.
  static Future<void> sync() {
    if (kIsWeb ||
        (defaultTargetPlatform != TargetPlatform.iOS && !isAndroidApp)) {
      return Future.value();
    }
    if (_inFlight != null) {
      _rerun = true;
      return _inFlight!;
    }
    return _inFlight = _loop();
  }

  static Future<void> _loop() async {
    try {
      do {
        _rerun = false;
        await _run();
      } while (_rerun);
    } finally {
      _inFlight = null;
    }
  }

  static Future<void> _run() async {
    try {
      List<PrayerDay>? days;
      try {
        days = _lastDays = await fetchDays(
          first: _firstDay,
          last: _firstDay + _dayCount - 1,
        );
      } catch (_) {
        // Offline: keep what the widget has, unless we can re-localise it.
        days = _lastDays;
      }
      // Never fetched: keep what the widget has. An empty answer is real
      // and is written: the widget then shows "open the app".
      if (days == null) return;

      final l = await currentAppLocalizations();
      final data = buildPrayerWidgetData(days, l, mosqueNow());
      await write(jsonEncode(data));
      // The same rows feed the Siri shortcuts: no second request.
      await SiriDataSync.writePrayers(
        days,
        mosqueNow(),
        firstDay: _firstDay,
        dayCount: _dayCount,
      );
    } catch (e) {
      debugPrint('PrayerWidgetSync: update failed: $e');
    }
  }
}

/// The document the widget reads. Version 1:
///
/// ```json
/// {
///   "version": 1,
///   "locale": "tr",
///   "strings": {"nextPrayer": "SIRADAKİ NAMAZ"},
///   "prayers": [
///     {"key": "Fajr", "name": "İmsak", "at": 1759570980,
///      "time": "05:43", "athan": "Ezan 05:43",
///      "iqamah": "Cemaat 06:45", "day": "2026-10-04"}
///   ]
/// }
/// ```
///
/// `at` is the athan instant in Unix seconds; `iqamah` is absent when the
/// row has none (Sunrise). Prayers are in time order, Sunrise included (the
/// widget lists it but never counts down to it, like the moon card).
@visibleForTesting
Map<String, Object?> buildPrayerWidgetData(
  List<PrayerDay> days,
  AppLocalizations l,
  DateTime now,
) {
  final prayers = <Map<String, Object?>>[];
  for (final (offset: _, :day, :payload) in scheduleDays(
    days,
    now,
    first: PrayerWidgetSync._firstDay,
    count: PrayerWidgetSync._dayCount,
  )) {
    for (final item in payload.dailyPrayerTimes) {
      final moment = prayerMoment(day, item.name, item.time);
      if (moment == null) continue;
      final time = prayerClockText(l, item.name, item.time);
      final iqamah = item.iqamah;
      prayers.add({
        'key': item.name,
        'name': prayerLabel(l, item.name),
        'at': moment.millisecondsSinceEpoch ~/ 1000,
        'time': time,
        'athan': l.athanAt(time),
        if (iqamah != null)
          'iqamah': l.iqamahAt(prayerClockText(l, item.name, iqamah)),
        'day': mosqueDateKey(day),
      });
    }
  }
  prayers.sort((a, b) => (a['at']! as int).compareTo(b['at']! as int));

  return {
    'version': 1,
    'locale': l.localeName,
    'strings': {'nextPrayer': l.nextPrayer},
    'prayers': prayers,
  };
}
