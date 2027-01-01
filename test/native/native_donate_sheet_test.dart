// Only for the fake launcher; both come with url_launcher.
// ignore_for_file: depend_on_referenced_packages
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:myt_flutter/core/donations/donation_funds.dart';
import 'package:myt_flutter/features/donations/donate_sheet.dart';
import 'package:myt_flutter/l10n/l10n.dart';
import 'package:myt_flutter/shared/providers/donations_provider.dart';
import 'package:myt_flutter/theme/app_theme.dart';
import 'package:myt_flutter/ui/native/native_sheet.dart';
import 'package:myt_flutter/ui/native/native_ui.dart';
import 'package:plugin_platform_interface/plugin_platform_interface.dart';
import 'package:url_launcher_platform_interface/link.dart';
import 'package:url_launcher_platform_interface/url_launcher_platform_interface.dart';

class _Launcher extends UrlLauncherPlatform with MockPlatformInterfaceMixin {
  final opened = <(String, PreferredLaunchMode)>[];

  @override
  LinkDelegate? get linkDelegate => null;

  @override
  Future<bool> launchUrl(String url, LaunchOptions options) async {
    opened.add((url, options.mode));
    return true;
  }
}

/// Donate on iOS, with the native sheet's side played by the test.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final ios = TargetPlatformVariant.only(TargetPlatform.iOS);
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  const funds = [
    DonationFund(slug: 'zekat', title: 'Zekât'),
    DonationFund(slug: 'sadaka', title: 'Sadaka'),
  ];

  late _Launcher launcher;
  late List<MethodCall> calls;
  late Completer<String?> sheet;

  setUp(() {
    launcher = _Launcher();
    UrlLauncherPlatform.instance = launcher;
    calls = [];
    messenger.setMockMethodCallHandler(NativeUi.channel, (call) async {
      calls.add(call);
      return call.method == 'showListSheet' ? sheet.future : null;
    });
  });

  tearDown(() => messenger.setMockMethodCallHandler(NativeUi.channel, null));

  /// The played iOS answers over a few turns, with no frame scheduled.
  Future<void> settle(WidgetTester tester) async {
    for (var i = 0; i < 5; i++) {
      await tester.pump(const Duration(milliseconds: 10));
    }
    await tester.pumpAndSettle();
  }

  Future<void> open(WidgetTester tester, {List<DonationFund> list = funds}) async {
    // Made inside the test's zone, or its answer never arrives.
    sheet = Completer();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [initialDonationFundsProvider.overrideWithValue(list)],
        child: MaterialApp(
          theme: appLightTheme,
          locale: const Locale('tr'),
          supportedLocales: AppLocalizations.supportedLocales,
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          home: Builder(
            builder: (context) => TextButton(
              onPressed: () => showDonateSheet(context),
              child: const Text('open'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await settle(tester);
  }

  testWidgets('sends the funds, then all options, and opens no Flutter sheet', (
    tester,
  ) async {
    await open(tester);
    final args = calls.single.arguments as Map;
    expect(args['title'], 'Bağış yap');
    expect(args['note'], "Web sitemiz Safari'de açılır");
    expect(
      [for (final s in args['sections'] as List) [for (final r in s as List) (r as Map)['title']]],
      [
        ['Zekât', 'Sadaka'],
        [isNotEmpty],
      ],
    );
    expect(find.byType(DonateSheet), findsNothing);
    sheet.complete(null);
    await settle(tester);
  }, variant: ios);

  testWidgets('a fund opens its page in Safari once the sheet has closed', (
    tester,
  ) async {
    await open(tester);
    expect(NativeSheet.isOpen, isTrue);
    expect(launcher.opened, isEmpty);
    sheet.complete('sadaka');
    await settle(tester);
    final (url, mode) = launcher.opened.single;
    expect(Uri.parse(url).queryParameters['fund'], 'sadaka');
    expect(mode, PreferredLaunchMode.externalApplication);
    expect(NativeSheet.isOpen, isFalse);
  }, variant: ios);

  testWidgets('all options opens the page without a fund', (tester) async {
    await open(tester, list: const []);
    final sections = (calls.single.arguments as Map)['sections'] as List;
    final row = (sections.single as List).single as Map;
    sheet.complete(row['id'] as String);
    await settle(tester);
    expect(Uri.parse(launcher.opened.single.$1).queryParameters, isEmpty);
  }, variant: ios);

  testWidgets('dragging it closed opens nothing', (tester) async {
    await open(tester);
    sheet.complete(null);
    await settle(tester);
    expect(launcher.opened, isEmpty);
    expect(find.byType(DonateSheet), findsNothing);
  }, variant: ios);

  testWidgets('a second tap while it is up asks iOS nothing', (tester) async {
    await open(tester);
    await tester.tap(find.text('open'));
    await settle(tester);
    expect(calls, hasLength(1));
    sheet.complete(null);
    await settle(tester);
  }, variant: ios);

  testWidgets('dismiss reaches iOS only while it is up', (tester) async {
    await open(tester);
    await NativeSheet.dismiss();
    expect(calls.last.method, 'dismissSheet');
    sheet.complete(null);
    await settle(tester);
    await NativeSheet.dismiss();
    expect(calls, hasLength(2));
  }, variant: ios);

  testWidgets('our own sheet opens when iOS cannot show one', (tester) async {
    await open(tester);
    sheet.completeError(PlatformException(code: 'no_window'));
    await settle(tester);
    expect(find.byType(DonateSheet), findsOneWidget);
    expect(NativeSheet.isOpen, isFalse);
  }, variant: ios);
}
