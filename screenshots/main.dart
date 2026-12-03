import 'dart:async';
import 'dart:io';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:myt_flutter/core/android/android_notifications.dart';
import 'package:myt_flutter/core/news/mosque_news.dart';
import 'package:myt_flutter/core/prayer_widget_sync.dart';
import 'package:myt_flutter/core/push/device_identity.dart';
import 'package:myt_flutter/core/push/push_api.dart';
import 'package:myt_flutter/core/reminder_sync.dart';
import 'package:myt_flutter/core/router.dart';
import 'package:myt_flutter/features/donations/donate_sheet.dart';
import 'package:myt_flutter/features/marriage/marriage_routes.dart';
import 'package:myt_flutter/features/profile/widgets/language_sheet.dart';
import 'package:myt_flutter/features/prayer/screens/prayer_home_screen.dart';
import 'package:myt_flutter/features/prayer/widgets/reminders_sheet.dart';
import 'package:myt_flutter/l10n/l10n.dart';
import 'package:myt_flutter/main.dart';
import 'package:myt_flutter/shared/providers/donations_provider.dart';
import 'package:myt_flutter/shared/providers/events_news_provider.dart';
import 'package:myt_flutter/shared/providers/mosque_news_provider.dart';
import 'package:myt_flutter/shared/providers/prayer_provider.dart';
import 'package:myt_flutter/shared/providers/push_provider.dart';
import 'package:myt_flutter/shared/providers/registration_provider.dart';
import 'package:myt_flutter/ui/components/app_card.dart';
import 'package:myt_flutter/ui/components/app_row.dart';
import 'package:myt_flutter/ui/components/island_tab_bar.dart';
import 'package:shared_preferences/shared_preferences.dart';

// App Store screenshots (screenshots/take.sh on Codemagic's macOS machines)
// and Google Play screenshots (screenshots/take_android.sh, Android emulator).
// The real app on live Supabase data, signed out, opened on one screen per
// launch. take.sh writes `<shot> <lang>` to `tmp/shot_request` in the app's
// data container before each launch (SIMCTL_CHILD_* variables never reached
// the app on Codemagic), and photographs the simulator once `tmp/shot_ready`
// exists; take_android.sh does the same in the app's temp folder through
// `adb shell run-as` (see [_shotDir]). shot_ready holds the `<shot> <lang>` the app actually used, which
// take.sh compares with what it asked for, or `failed: <reason>` when the
// screen can't be opened. Nothing is written to the database: no device
// registration, no event view.

/// The raw screens (1.4.0). The App Store slides are composed from these
/// (screenshots/compose.py): 01 prayer_light, 02 notifications, 03 the
/// widgets (drawn, no screen), 04 times, 05 monthly, 06 news, 07 community +
/// event, 08 donate, 09 marriage, 10 language + prayer_dark. Android's
/// slide 03 is the real home-screen widget instead (`widget`, Android only:
/// screenshots/compose_android.py).
const shots = [
  'prayer_light',
  'notifications',
  'widget',
  'times',
  'monthly',
  'news',
  'community',
  'event',
  'donate',
  'marriage',
  'language',
  'prayer_dark',
];

/// The event the `event` shot opens, matched by title.
const eventTitle = 'Gençlik Buluşması';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final (shot, lang) = await _request();

  // Saved as the member's choice too: code without a widget tree (the
  // home-screen widget's texts, notifications) reads the saved language,
  // not startApp's locale.
  await LocaleStore.save(Locale(lang));
  final prefs = await SharedPreferences.getInstance();
  // The push pre-prompt never opens on its own after three "Not now"s.
  await prefs.setInt('push_prompt_dismissals', 3);
  // Prayer reminders on, all five prayers, as a member would have them.
  await prefs.setBool('prayer_reminders_enabled', true);
  // The simulator can't grant notifications: show them as allowed and
  // schedule nothing.
  // ignore: invalid_use_of_visible_for_testing_member
  ReminderSync.permissionGranted = () async => true;
  // ignore: invalid_use_of_visible_for_testing_member
  ReminderSync.schedule = (_, {required channelName, notice}) async {};

  await startApp(
    locale: Locale(lang),
    themeMode: shot == 'prayer_dark' ? ThemeMode.dark : ThemeMode.light,
    overrides: [
      pushApiProvider.overrideWithValue(const _NoWritePushApi()),
      deviceCredentialsProvider.overrideWithValue(() async => null),
    ],
  );

  WidgetsBinding.instance.addPostFrameCallback((_) => _open(shot, lang));
}

/// The shot and language take.sh asked for. Without a readable request it
/// opens the first shot in English, and shot_ready says so: take.sh then
/// fails instead of keeping a wrong picture.
Future<(String, String)> _request() async {
  try {
    final words = (await File(
      '${_shotDir()}/shot_request',
    ).readAsString()).trim().split(RegExp(r'\s+'));
    if (words.length == 2) return (words[0], words[1]);
  } catch (_) {
    /* no request: defaults */
  }
  return (shots.first, 'en');
}

Future<void> _open(String shot, String lang) async {
  final context = rootNavigatorKey.currentContext!;
  final container = ProviderScope.containerOf(context);
  Future<void> loaded(Future<Object?> future) =>
      future.timeout(const Duration(seconds: 30)).then((_) {}, onError: (_) {});

  switch (shot) {
    case 'community':
      router.go('/community');
      await loaded(container.read(eventsProvider.future));
      await loaded(container.read(newsProvider.future));
    case 'event':
      final events = await container
          .read(eventsProvider.future)
          .timeout(const Duration(seconds: 30));
      final pick = events
          .where((e) => e.event.title.contains(eventTitle))
          .firstOrNull;
      // Never another event in its place: take.sh fails the run on this.
      if (pick == null) {
        return _ready(
          'failed: no upcoming event titled "$eventTitle" '
          '(${events.length} upcoming)',
        );
      }
      router.go('/community');
      await Future<void>.delayed(const Duration(milliseconds: 500));
      router.push('/community/event/${pick.event.id}');
    case 'notifications':
      // Over Profile, so the Prayer home appears only once in slides 1-9.
      router.go('/profile');
      await Future<void>.delayed(const Duration(seconds: 1));
      final profile = rootNavigatorKey.currentContext!;
      if (profile.mounted) unawaited(showRemindersSheet(profile));
    case 'times':
      await loaded(container.read(prayerProvider.future));
      if (!container.read(prayerProvider).hasValue) {
        return _ready('failed: no prayer times loaded');
      }
      // Let the times card and the links card ease in before measuring. On a
      // slow emulator the card can still be its taller loading skeleton, so
      // measure again for up to 20 s before giving up.
      String? failure;
      for (var i = 0; i < 10; i++) {
        await Future<void>.delayed(const Duration(seconds: 2));
        failure = await _scrollToTimes();
        if (failure == null) break;
      }
      if (failure != null) return _ready('failed: $failure');
    case 'monthly':
      await loaded(container.read(prayerProvider.future));
      if (!container.read(prayerProvider).hasValue) {
        return _ready('failed: no prayer times loaded');
      }
      router.push('/prayer/monthly');
    case 'news':
      // The news DETAIL (photos and title), not the home section: the Prayer
      // home screen appears only once. Real news only, with at least two
      // photos (the cover counts), so the gallery's dots show; a missing item
      // fails the run, nothing stands in. Featured first, then the newest.
      final news = await container
          .read(mosqueNewsProvider.future)
          .timeout(const Duration(seconds: 30), onTimeout: () => const []);
      final pick = newsRailOrder(news)
          .where((n) => n.slides.length >= 2)
          .firstOrNull;
      if (pick == null) {
        return _ready(
          'failed: no published mosque news with at least 2 photos '
          '(${news.length} published)',
        );
      }
      router.go('/community');
      await Future<void>.delayed(const Duration(milliseconds: 500));
      router.push('/community/news', extra: pick);
    case 'marriage':
      // Signed out, the service opens on its gate (MarriageRoutes.entryFor).
      router.go('/profile');
      await Future<void>.delayed(const Duration(milliseconds: 500));
      router.push(MarriageRoutes.gate);
    case 'donate':
      // Over Profile, not Prayer: the home screen appears only once.
      router.go('/profile');
      // The sheet must show the funds, not only "All donation options".
      for (
        var i = 0;
        i < 30 && container.read(donationFundsProvider).isEmpty;
        i++
      ) {
        await Future<void>.delayed(const Duration(seconds: 1));
      }
      if (container.read(donationFundsProvider).isEmpty) {
        return _ready('failed: no donation funds loaded');
      }
      await Future<void>.delayed(const Duration(seconds: 1));
      final profile = rootNavigatorKey.currentContext!;
      if (profile.mounted) unawaited(showDonateSheet(profile));
    case 'language':
      router.go('/profile');
      // On a slow emulator the tab switch can outlast a fixed delay: open the
      // sheet, wait up to 7.5 s for its rows, and open it once more if not.
      const langs = ['English', 'Türkçe', 'Français'];
      Set<String> rows() => _elements()
          .map((e) => e.widget)
          .whereType<AppListRow>()
          .map((r) => r.title)
          .toSet();
      var missing = langs;
      for (var attempt = 0; attempt < 2 && missing.isNotEmpty; attempt++) {
        await Future<void>.delayed(const Duration(seconds: 2));
        final profile = rootNavigatorKey.currentContext!;
        if (profile.mounted) unawaited(showLanguageSheet(profile));
        for (var i = 0; i < 15 && missing.isNotEmpty; i++) {
          await Future<void>.delayed(const Duration(milliseconds: 500));
          final shown = rows();
          missing = [
            for (final l in langs)
              if (!shown.contains(l)) l,
          ];
        }
      }
      // Let the sheet finish sliding in.
      await Future<void>.delayed(const Duration(milliseconds: 800));
      if (missing.isNotEmpty) {
        return _ready('failed: language sheet lacks ${missing.join(', ')}');
      }
    case 'prayer_light' || 'prayer_dark':
      await loaded(container.read(prayerProvider.future));
      if (!container.read(prayerProvider).hasValue) {
        return _ready('failed: no prayer times loaded');
      }
    case 'widget':
      // Android only: take_android.sh pinned both widgets to the launcher and
      // photographs the home screen once this run has written their data, in
      // this language, from live rows (the same code as a member's launch).
      if (!isAndroidApp) return _ready('failed: the widget shot is Android only');
      await loaded(container.read(prayerProvider.future));
      if (!container.read(prayerProvider).hasValue) {
        return _ready('failed: no prayer times loaded');
      }
      await PrayerWidgetSync.sync();
    default:
      return _ready('failed: unknown shot "$shot"');
  }

  // Pages fetch their own details and photos, then animate in.
  await Future<void>.delayed(const Duration(seconds: 5));
  await _ready('$shot $lang');
}

/// Scrolls Prayer so "Today at the mosque" sits just under the status bar,
/// then checks that the whole times card and the links card under it are
/// above the tab bar. Returns why not, or null.
Future<String?> _scrollToTimes() async {
  final l = rootNavigatorKey.currentContext!.l10n;
  final home = _elements()
      .where((e) => e.widget is PrayerHomeScreen)
      .firstOrNull;
  final scrollable = home == null
      ? null
      : _elements(home)
            .where((e) => e.widget is Scrollable)
            .map((e) => (e as StatefulElement).state as ScrollableState)
            .firstOrNull;
  if (scrollable == null) return 'Prayer is not on screen';
  final position = scrollable.position;

  // The list is lazy: step down until the section is built.
  Element? findHeader() => _elements(scrollable.context as Element).where((e) {
    final w = e.widget;
    return w is SectionHeader && w.title == l.todayAtTheMosque;
  }).firstOrNull;
  var header = findHeader();
  while (header == null && position.pixels < position.maxScrollExtent) {
    position.jumpTo(min(position.pixels + 200, position.maxScrollExtent));
    await WidgetsBinding.instance.endOfFrame;
    header = findHeader();
  }
  if (header == null) return 'no "${l.todayAtTheMosque}" section on Prayer';

  final top = MediaQuery.paddingOf(header).top + 12;
  position.jumpTo(
    (position.pixels + _rect(header).top - top).clamp(
      position.minScrollExtent,
      position.maxScrollExtent,
    ),
  );
  await WidgetsBinding.instance.endOfFrame;
  header = findHeader();
  if (header == null) return 'the "${l.todayAtTheMosque}" section went away';

  // The links card under the times (1.4.0): "Aylık vakitler" and
  // "Namaz bildirimleri" must both be above the tab bar.
  final links = _elements(scrollable.context as Element)
      .where((e) => e.widget.key == const ValueKey('prayer-links'))
      .firstOrNull;
  if (links == null) return 'no links card under the times';
  final island = _elements()
      .where((e) => e.widget is IslandTabBar)
      .map(_rect)
      .firstOrNull;
  final bottom = island?.top ?? MediaQuery.sizeOf(header).height;
  if (_rect(header).top < top - 1) {
    return '"${l.todayAtTheMosque}" is under the status bar';
  }
  // The whole links card, on iOS and on Android's tall screen (411 × 914 dp).
  if (_rect(links).bottom > bottom) {
    return 'the links card is under the tab bar';
  }
  return null;
}

/// Every element below [root] (the whole tree by default), parents first.
Iterable<Element> _elements([Element? root]) sync* {
  final stack = <Element>[root ?? WidgetsBinding.instance.rootElement!];
  while (stack.isNotEmpty) {
    final element = stack.removeLast();
    yield element;
    final children = <Element>[];
    element.visitChildElements(children.add);
    stack.addAll(children.reversed);
  }
}

Rect _rect(Element element) {
  final box = element.renderObject! as RenderBox;
  return box.localToGlobal(Offset.zero) & box.size;
}

/// Tells take.sh the screen is up (`<shot> <lang>`) or why it isn't
/// (`failed: …`). Written aside and renamed, so take.sh never reads it
/// half-written.
Future<void> _ready(String status) async {
  final temp = _shotDir();
  final ready = await File('$temp/shot_ready.part').writeAsString(status);
  await ready.rename('$temp/shot_ready');
}

/// Where shot_request and shot_ready live: iOS's `tmp` in the data
/// container; on Android, the folder Flutter gives as the system temp
/// (the app's `code_cache`), which take_android.sh reaches with run-as.
String _shotDir() => Directory.systemTemp.path;

/// The device RPCs, answered as if offline, so a screenshot run never adds
/// a device to push_devices.
class _NoWritePushApi implements PushApi {
  const _NoWritePushApi();

  @override
  Future<RegisterResult> register(DeviceIdentity id, DevicePayload payload) =>
      throw const PushException(PushError.network);

  @override
  Future<void> setEventNotifications(
    DeviceIdentity id,
    String eventId, {
    required bool enabled,
  }) => throw const PushException(PushError.network);

  @override
  Future<DeviceSettings> deviceSettings(DeviceIdentity id) =>
      throw const PushException(PushError.network);
}
