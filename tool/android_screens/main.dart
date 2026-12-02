// Screenshots of real screens on an Android emulator, with sample data and no
// network (the emulator here can't reach Supabase). Not part of the app: build
// it on its own and pick the screen with the activity's "route" extra.
//
//   flutter build apk --profile --target-platform android-x64 -t tool/android_screens/main.dart
//   adb shell am start -n ca.papemosque.app/.MainActivity --es route /prayer
//   routes: /prayer (Prayer with the tab bar), /sheet (the reminders sheet over
//   it), /registration (an event's registration form, signed in)
import 'dart:convert';
import 'dart:ui' show PlatformDispatcher;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:myt_flutter/core/content/content_repository.dart';
import 'package:myt_flutter/core/event_schedule.dart';
import 'package:myt_flutter/core/models.dart';
import 'package:myt_flutter/core/mosque_time.dart';
import 'package:myt_flutter/core/prayer_days.dart';
import 'package:myt_flutter/core/registration/registration_api.dart';
import 'package:myt_flutter/core/registration/registration_state.dart';
import 'package:myt_flutter/features/prayer/screens/prayer_home_screen.dart';
import 'package:myt_flutter/features/prayer/widgets/reminders_sheet.dart';
import 'package:myt_flutter/features/registration/registration_screen.dart';
import 'package:myt_flutter/l10n/l10n.dart';
import 'package:myt_flutter/shared/providers/auth_provider.dart';
import 'package:myt_flutter/shared/providers/content_provider.dart';
import 'package:myt_flutter/shared/providers/donations_provider.dart';
import 'package:myt_flutter/shared/providers/events_news_provider.dart';
import 'package:myt_flutter/shared/providers/mosque_news_provider.dart';
import 'package:myt_flutter/shared/providers/prayer_provider.dart';
import 'package:myt_flutter/shared/providers/registration_provider.dart';
import 'package:myt_flutter/theme/app_icon.dart';
import 'package:myt_flutter/theme/app_theme.dart';
import 'package:myt_flutter/ui/components/app_text_input.dart';
import 'package:myt_flutter/ui/components/island_tab_bar.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show User;
import 'package:timezone/timezone.dart' as tz;

class _FakeRegistrationApi implements RegistrationApi {
  @override
  Future<RegistrationState> state(String eventId) async => RegistrationState.fromJson({
        'form': _form,
        'form_version': 'v1',
        'status': 'open',
        'deadline': '2026-12-15T23:59:00Z',
        'places_left': 3,
        'require_phone': true,
        'available': true,
        'me': {
          'has_profile': true,
          'full_name': 'Zeynep Aksoy',
          'name_missing': false,
          'email': 'zeynep@example.com',
          'phone': null,
          'phone_missing': true,
          'registration': null,
        },
      });

  @override
  Future<int?> recordView(String eventId, DeviceCredentials device) async => 30;

  @override
  Future<void> register({
    required String eventId,
    required String formVersion,
    required Map<String, Object> answers,
    String? fullName,
    String? phone,
    DeviceCredentials? device,
  }) async {}
}

const _form = {
  'questions': [
    {'id': 'q_SHRT2222', 'type': 'short_text', 'required': true, 'label': {'tr': 'Okul', 'en': 'School'}},
    {
      'id': 'q_NMBR2222', 'type': 'number', 'required': false, 'min': 12, 'max': 18, 'integer': true,
      'label': {'tr': 'Yaş', 'en': 'Age'},
    },
    {
      'id': 'q_SNGL2222', 'type': 'single_choice', 'required': false, 'label': {'tr': 'Beden', 'en': 'Size'},
      'options': [
        {'id': 'o_AAAAA2', 'label': {'tr': 'S'}},
        {'id': 'o_AAAAA3', 'label': {'tr': 'M'}},
      ],
    },
    {'id': 'q_YSN22222', 'type': 'yes_no', 'required': true, 'label': {'tr': 'Servis?', 'en': 'Shuttle?'}},
    {'id': 'q_LNGT2222', 'type': 'long_text', 'required': false, 'label': {'tr': 'Not', 'en': 'Note'}},
  ],
};

PrayerDay _day(DateTime day) => (
      date: mosqueDateKey(day),
      payload: PrayerCachePayload.fromJson({
        'dailyPrayerTimes': [
          {'name': 'Fajr', 'time': '05:43', 'iqamah': '06:13'},
          {'name': 'Sunrise', 'time': '07:11'},
          {'name': 'Dhuhr', 'time': '1:11', 'iqamah': '1:30'},
          {'name': 'Asr', 'time': '4:23', 'iqamah': '4:40'},
          {'name': 'Maghrib', 'time': '7:02', 'iqamah': '7:07'},
          {'name': 'Isha', 'time': '8:19', 'iqamah': '8:35'},
        ],
        'hijriDate': '22.3.1448',
        'gregorianDate': diyanetDate(day),
        'jumaaPrayerTime': '1:30',
      }),
    );

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
  initMosqueTime();
  await initializeDateFormatting();
  final content = await ContentRepository.loadLocal();
  final route = PlatformDispatcher.instance.defaultRouteName;
  final today = mosqueNow();
  final start = tz.TZDateTime(mosqueTz, today.year, today.month, today.day + 9, 18);
  final event = UpcomingEvent(
    YouthEvent(
      id: '00000000-0000-4000-8000-000000000001',
      title: 'Gençlik Kampı',
      description: 'Hafta sonu kampı.',
      location: '336 Pape Avenue, Toronto',
      dateTime: start.toUtc(),
      isFree: true,
      attendingCount: 0,
      category: 'youth',
      recurrence: 'none',
      isPublished: true,
      registrationForm: jsonDecode(jsonEncode(_form)) as Map<String, dynamic>,
    ),
    start,
  );
  final user = User(
    id: 'u1',
    appMetadata: const {},
    userMetadata: const {},
    aud: 'authenticated',
    createdAt: '2024-03-01T00:00:00Z',
    email: 'zeynep@example.com',
  );

  runApp(
    ProviderScope(
      overrides: [
        initialContentProvider.overrideWithValue(content),
        appVersionProvider.overrideWithValue('1.4.1'),
        currentUserProvider.overrideWithValue(user),
        userProfileProvider.overrideWith((ref) async => {
              'full_name': 'Zeynep Aksoy',
              'email': 'zeynep@example.com',
              'created_at': '2024-03-01T00:00:00Z',
              'date_of_birth': '1990-05-04',
            }),
        prayerProvider.overrideWith((ref) async => _day(today).payload),
        prayerMonthProvider.overrideWith(
          (ref) async => [for (var i = 0; i < 14; i++) _day(DateTime(today.year, today.month, today.day + i))],
        ),
        eventsProvider.overrideWith((ref) async => [event]),
        newsProvider.overrideWith((ref) async => const []),
        mosqueNewsProvider.overrideWith((ref) async => const []),
        initialDonationFundsProvider.overrideWithValue(const []),
        registrationApiProvider.overrideWithValue(_FakeRegistrationApi()),
        deviceCredentialsProvider.overrideWithValue(() async => null),
      ],
      child: _ScreensApp(route: route, event: event),
    ),
  );
}

class _ScreensApp extends StatelessWidget {
  const _ScreensApp({required this.route, required this.event});

  final String route;
  final UpcomingEvent event;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: appLightTheme,
      darkTheme: appDarkTheme,
      locale: const Locale('tr'),
      supportedLocales: AppLocalizations.supportedLocales,
      localizationsDelegates: const [
        AppLocalizations.delegate,
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      // As the app's own builder: the bar styles and the keyboard's host.
      builder: (context, child) => AnnotatedRegion<SystemUiOverlayStyle>(
        value: statusBarOver(Theme.of(context).brightness),
        child: KeyboardAccessoryHost(child: child!),
      ),
      home: route == '/registration'
          ? RegistrationScreen(upcoming: event)
          : _PrayerShell(openSheet: route == '/sheet'),
    );
  }
}

/// Prayer under the floating tab bar, as AppShell lays it out.
class _PrayerShell extends StatefulWidget {
  const _PrayerShell({required this.openSheet});

  final bool openSheet;

  @override
  State<_PrayerShell> createState() => _PrayerShellState();
}

class _PrayerShellState extends State<_PrayerShell> {
  @override
  void initState() {
    super.initState();
    if (widget.openSheet) {
      Future<void>.delayed(const Duration(seconds: 3), () {
        if (mounted) showRemindersSheet(context);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    return Scaffold(
      extendBody: true,
      body: const PrayerHomeScreen(),
      bottomNavigationBar: IslandTabBar(
        tabs: [
          IslandTab(icon: AppIcons.mosque, label: l.tabPrayer),
          IslandTab(icon: AppIcons.calendar, label: l.tabCommunity),
          IslandTab(icon: AppIcons.person, label: l.tabProfile),
        ],
        index: 0,
        onSelect: (_) {},
      ),
    );
  }
}
