import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show AuthChangeEvent;

import 'core/android/android_notifications.dart';
import 'core/auth_service.dart';
import 'core/content/content_repository.dart';
import 'core/donations/donation_funds.dart';
import 'core/launch_gate.dart';
import 'core/mosque_time.dart';
import 'core/notification_service.dart';
import 'core/prayer_service.dart';
import 'core/push/push_platform.dart';
import 'core/push/push_prompt.dart';
import 'core/push/push_sync.dart';
import 'core/prayer_refresh.dart';
import 'core/router.dart';
import 'core/siri_bridge.dart';
import 'core/siri_data_sync.dart';
import 'features/donations/donate_sheet.dart';
import 'features/push/push_prompt_sheet.dart';
import 'features/update/screens/update_required_screen.dart';
import 'l10n/l10n.dart';
import 'l10n/locale_provider.dart';
import 'shared/providers/auth_provider.dart';
import 'shared/providers/content_provider.dart';
import 'shared/providers/donations_provider.dart';
import 'shared/providers/push_provider.dart';
import 'theme/app_theme.dart';
import 'theme/theme_mode_provider.dart';
import 'ui/components/app_text_input.dart';

/// Retries a saved Apple name. A variable only so tests can replace it.
@visibleForTesting
Future<bool> Function() flushPendingAppleName = AuthService.flushPendingName;

void main() => startApp();

/// Everything [main] does, so the App Store screenshot run
/// (screenshots/main.dart) starts exactly the same app. [locale] and
/// [themeMode] stand in for the saved choices when given; [overrides] are
/// added to the app's own and must not repeat them. The release app passes
/// nothing.
Future<void> startApp({
  Locale? locale,
  ThemeMode? themeMode,
  List<Override> overrides = const [],
}) async {
  WidgetsFlutterBinding.ensureInitialized();
  _silencePdfViewerLogs();
  await SystemChrome.setPreferredOrientations([DeviceOrientation.portraitUp]);
  // Android: draw under the status and navigation bars on every version, as
  // Android 15+ requires anyway (targetSdk 36). Bar styles: statusBarOver().
  if (isAndroidApp) {
    await SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
  }
  // Prayer times and reminders run on Toronto time; load the zone data first.
  try {
    initMosqueTime();
  } catch (e) {
    debugPrint('Time zone init failed: $e');
  }
  try {
    await PrayerService.initialize();
  } catch (e) {
    // Supabase init failed — start anyway; data screens show their error state.
    debugPrint('Supabase init failed: $e');
  }
  try {
    await NotificationService.initialize(
      onOpenPrayer: () => router.go('/prayer'),
    );
  } catch (e) {
    // Reminders are optional — never let them stop the app from opening.
    debugPrint('Notification init failed: $e');
  }
  // Push (iOS and Android): Firebase, the OS's current answer and the saved choices,
  // so Settings and the event page show the right state on the first frame.
  final pushPlatform = await PushPlatform.start();
  var pushPermission = PushPermission.unsupported;
  try {
    pushPermission = await pushPlatform.status();
  } catch (_) {
    /* push stays off this launch */
  }
  final pushLocal = await PushSync.loadLocal();
  // A Siri question or a silent push can start the app with no screen: then
  // nothing is counted or started until it comes forward (LaunchGate).
  final startedInBackground = await SiriBridge.isInBackground();
  final launchCount = startedInBackground
      ? await PushPromptStore.nextLaunch()
      : await PushPromptStore.countLaunch();
  final savedLocale = await LocaleStore.load();
  final savedThemeMode = await ThemeModeStore.load();
  // The last good content bundle, else the one shipped in the app. Local
  // only; the network fetch runs after the first frame.
  final content = await ContentRepository.loadLocal();
  final donationFunds = await DonationFunds.loadCached();
  String? appVersion;
  try {
    appVersion = (await PackageInfo.fromPlatform()).version;
  } catch (_) {
    // Unknown version: the update screen never shows.
  }
  runApp(
    ProviderScope(
      overrides: [
        savedLocaleProvider.overrideWithValue(locale ?? savedLocale),
        savedThemeModeProvider.overrideWithValue(themeMode ?? savedThemeMode),
        initialContentProvider.overrideWithValue(content),
        initialDonationFundsProvider.overrideWithValue(donationFunds),
        appVersionProvider.overrideWithValue(appVersion),
        pushPlatformProvider.overrideWithValue(pushPlatform),
        initialPushPermissionProvider.overrideWithValue(pushPermission),
        initialPushLocalProvider.overrideWithValue(pushLocal),
        launchCountProvider.overrideWithValue(launchCount),
        ...overrides,
      ],
      child: MytApp(startedInBackground: startedInBackground),
    ),
  );
}

/// pdfrx reports every PDF it opens through `debugPrint` — in release builds
/// too, where that reaches the device log. Opening a marriage-service
/// document must never leave a trace in a log, so its lines are dropped.
/// Everything else still prints as before.
void _silencePdfViewerLogs() {
  final print = debugPrint;
  debugPrint = (String? message, {int? wrapWidth}) {
    final text = message ?? '';
    if (text.startsWith('PdfDocument') ||
        text.startsWith('PdfViewer') ||
        text.startsWith('pdfrx')) {
      return;
    }
    print(message, wrapWidth: wrapWidth);
  };
}

class MytApp extends ConsumerStatefulWidget {
  const MytApp({super.key, this.startedInBackground = false});

  final bool startedInBackground;

  @override
  ConsumerState<MytApp> createState() => _MytAppState();
}

class _MytAppState extends ConsumerState<MytApp> {
  late final AppLifecycleListener _lifecycle;
  late final LaunchGate _gate = LaunchGate(
    startedInBackground: widget.startedInBackground,
    onFirstForeground: _firstForeground,
  );

  @override
  void initState() {
    super.initState();
    // Keep the reminders (up to 63 ahead) and the iOS widget's two weeks of
    // times fresh: once the first frame is up, on every resume, on a pull
    // on Prayer and on a prayer_refresh silent push (see prayer_refresh.dart;
    // in the background it arrives at onBackgroundPush instead).
    // Fire-and-forget: neither sync throws or blocks the UI, and neither
    // ever shows the permission prompt.
    ref.read(pushPlatformProvider).received.listen(handlePushData);
    // A donate shortcut while the app is already running.
    SiriBridge.channel.setMethodCallHandler((call) async {
      if (call.method == 'action') await _takeSiriAction();
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _gate.firstFrame(
        isResumed:
            WidgetsBinding.instance.lifecycleState == AppLifecycleState.resumed,
      );
    });
    _lifecycle = AppLifecycleListener(onResume: _onResume);
    // The server links this device to whoever registered it last
    // (push_devices.user_id): tell it after every sign-in and sign-out.
    ref.listenManual(authStateProvider, (_, next) {
      final event = next.valueOrNull?.event;
      if (event == AuthChangeEvent.signedIn || event == AuthChangeEvent.signedOut) {
        ref.read(pushProvider.notifier).onAuthChanged();
      }
    });
  }

  /// What a launch does once the app is really on screen: at the first frame,
  /// or at the first resume after a background launch. Runs once.
  void _firstForeground() {
    if (widget.startedInBackground) PushPromptStore.countLaunch();
    // Android's notification channels, named in the app's language, before
    // any push or reminder needs them.
    refreshAndroidChannels();
    _syncSchedules();
    // The panel's content: at every launch, and on resume once it's
    // 15 minutes old. In the background; screens keep what they show.
    ref.read(contentProvider.notifier).refresh(force: true);
    ref.read(donationFundsProvider.notifier).refresh(force: true);
    // What Siri reads, from the content this launch starts with (the fetch
    // above rewrites it). Written here too for a member offline since install.
    SiriDataSync.writeMosque(ref.read(contentProvider));
    ref.read(pushProvider.notifier).start(navigate: _openFromNotification);
    // An Apple name whose save failed at sign-in (Apple never resends it).
    flushPendingAppleName().then((saved) {
      if (saved && mounted) ref.invalidate(userProfileProvider);
    });
    _takeSiriAction();
    // From the second launch on, our pre-prompt may ask (once): never over a
    // Siri handoff or the donation sheet, and never off screen.
    Future<void>.delayed(const Duration(milliseconds: 1200), () async {
      if (await SiriBridge.hadAction()) return;
      final resumed =
          WidgetsBinding.instance.lifecycleState == AppLifecycleState.resumed;
      final context = rootNavigatorKey.currentContext;
      if (resumed && mounted && context != null && context.mounted) {
        maybeShowPushPrompt(context, ref, PromptTrigger.launch);
      }
    });
  }

  /// The donate shortcut: the same sheet as the Donate pill.
  Future<void> _takeSiriAction() async {
    if (await SiriBridge.takeAction() != 'donate') return;
    final context = rootNavigatorKey.currentContext;
    if (mounted && context != null && context.mounted) {
      showDonateSheet(context);
    }
  }

  void _onResume() {
    if (!_gate.resume()) return;
    _syncSchedules();
    ref.read(contentProvider.notifier).refresh();
    ref.read(donationFundsProvider.notifier).refresh();
    ref.read(pushProvider.notifier).onResume();
  }

  /// A tapped notification: its event or announcement over the current
  /// screen, or the Community tab when it links to neither.
  void _openFromNotification(String path) {
    if (path == '/community') {
      router.go(path);
    } else {
      router.push(path);
    }
  }

  void _syncSchedules() => prayerRefresh();

  @override
  void dispose() {
    _lifecycle.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp.router(
      onGenerateTitle: (context) => context.l10n.appTitle,
      locale: ref.watch(localeOverrideProvider),
      supportedLocales: AppLocalizations.supportedLocales,
      localizationsDelegates: const [
        AppLocalizations.delegate,
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      localeListResolutionCallback: (device, _) =>
          resolveAppLocale(null, device ?? const []),
      theme: appLightTheme,
      darkTheme: appDarkTheme,
      themeMode: ref.watch(themeModeProvider),
      routerConfig: router,
      // Below the panel's minimum version (and only then) the update screen
      // replaces the whole app; nothing else is reachable.
      // Status-bar icons follow the theme: dark over the light ground,
      // light over the dark one (the Prayer hero sets its own).
      // The keyboard's Done bar (iOS) sits over every screen and sheet.
      builder: (context, child) => AnnotatedRegion<SystemUiOverlayStyle>(
        value: statusBarOver(Theme.of(context).brightness),
        child: KeyboardAccessoryHost(
          child: ref.watch(updateRequiredProvider)
              ? const UpdateRequiredScreen()
              : child!,
        ),
      ),
      debugShowCheckedModeBanner: false,
    );
  }
}
