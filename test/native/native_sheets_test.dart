import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:myt_flutter/core/reminder_settings.dart';
import 'package:myt_flutter/features/marriage/widgets/withdraw_sheet.dart';
import 'package:myt_flutter/features/prayer/widgets/reminders_sheet.dart';
import 'package:myt_flutter/features/profile/widgets/about_sheet.dart';
import 'package:myt_flutter/features/profile/widgets/add_name_sheet.dart';
import 'package:myt_flutter/features/profile/widgets/language_sheet.dart';
import 'package:myt_flutter/l10n/l10n.dart';
import 'package:myt_flutter/l10n/locale_provider.dart';
import 'package:myt_flutter/shared/providers/content_provider.dart';
import 'package:myt_flutter/shared/providers/reminders_provider.dart';
import 'package:myt_flutter/theme/app_theme.dart';
import 'package:myt_flutter/ui/native/native_menu.dart';
import 'package:myt_flutter/ui/native/native_sheet.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fake_native_sheet.dart';

/// Keeps the real rules for switches, without saving or scheduling.
class _Reminders extends ReminderSettingsNotifier {
  _Reminders(this.start);
  final ReminderSettings start;

  @override
  Future<ReminderSettings> build() async => start;

  @override
  Future<void> setEnabled(bool on) async =>
      state = AsyncData(state.requireValue.copyWith(enabled: on));

  @override
  Future<void> setPrayer(String prayer, bool on) async {
    final prayers = {...state.requireValue.prayers};
    on ? prayers.add(prayer) : prayers.remove(prayer);
    state = AsyncData(state.requireValue.copyWith(prayers: prayers));
  }

  @override
  Future<void> setSound(ReminderSound sound) async =>
      state = AsyncData(state.requireValue.copyWith(sound: sound));
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final ios = TargetPlatformVariant.only(TargetPlatform.iOS);
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  const sound = MethodChannel('ca.papemosque.app/notification_sound');

  late FakeNativeSheet native;
  late List<String> played;

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    native = FakeNativeSheet();
    played = [];
    messenger.setMockMethodCallHandler(sound, (call) async {
      played.add(call.method);
      return call.method == 'preview' ? 3.0 : null;
    });
  });

  tearDown(() {
    native.dispose();
    messenger.setMockMethodCallHandler(sound, null);
  });

  Future<Object?> Function() opener(
    Future<Object?> Function(BuildContext) show,
    List<Object?> results,
    BuildContext context,
  ) =>
      () async {
        results.add(await show(context));
        return null;
      };

  Future<List<Object?>> open(
    WidgetTester tester,
    Future<Object?> Function(BuildContext) show, {
    ReminderSettings reminders = const ReminderSettings(),
  }) async {
    final results = <Object?>[];
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          appVersionProvider.overrideWithValue('1.5.0'),
          reminderSettingsProvider.overrideWith(() => _Reminders(reminders)),
          athanBundledProvider.overrideWith((ref) async => true),
        ],
        child: MaterialApp(
          theme: appLightTheme,
          locale: const Locale('tr'),
          supportedLocales: AppLocalizations.supportedLocales,
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          home: Builder(
            builder: (context) => TextButton(
              onPressed: opener(show, results, context),
              child: const Text('open'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await settle(tester);
    return results;
  }

  group('prayer notifications', () {
    testWidgets('shows the settings and follows every change', (tester) async {
      await open(tester, showRemindersSheet);
      expect(native.row('enabled')['on'], isTrue);
      expect(native.row('Fajr')['on'], isTrue);
      expect(native.row('athan')['on'], isTrue);

      await native.event('Fajr', false);
      await settle(tester);
      expect(native.row('Fajr')['on'], isFalse);
      expect(native.row('Dhuhr')['on'], isTrue);

      await native.event('silent');
      await settle(tester);
      expect(native.row('silent')['on'], isTrue);
      expect(native.row('athan')['on'], isFalse);

      await native.event('enabled', false);
      await settle(tester);
      expect(native.row('enabled')['on'], isFalse);
      // Locked, not hidden, while the master switch is off.
      expect(native.row('Dhuhr')['enabled'], isFalse);
      expect(native.row('silent')['enabled'], isFalse);

      native.dragAway();
      await settle(tester);
      expect(NativeSheet.isOpen, isFalse);
    }, variant: ios);

    testWidgets('a preview plays, and closing the sheet stops it', (
      tester,
    ) async {
      await open(tester, showRemindersSheet);
      await native.event('play:athan');
      await settle(tester);
      expect(native.row('athan')['playing'], isTrue);
      expect(native.row('silent')['playing'], isNull);
      native.dragAway();
      await settle(tester);
      expect(played, ['preview', 'stopPreview']);
      // Its timer must not touch a sheet that is gone.
      await tester.pump(const Duration(seconds: 5));
      expect(tester.takeException(), isNull);
    }, variant: ios);

    testWidgets('a preview that ends turns back into play', (tester) async {
      await open(tester, showRemindersSheet);
      await native.event('play:standard');
      await settle(tester);
      expect(native.row('standard')['playing'], isTrue);
      await tester.pump(const Duration(seconds: 4));
      await settle(tester);
      expect(native.row('standard')['playing'], isFalse);
      native.dragAway();
      await settle(tester);
    }, variant: ios);
  });

  group('add name', () {
    testWidgets('an empty name stays, a failed save says so', (tester) async {
      await open(tester, showAddNameSheet);
      final l = lookupAppLocalizations(const Locale('tr'));
      await native.event('name', '   ');
      await native.event('submit');
      await settle(tester);
      expect(native.spec['error'], l.enterName);

      // No Supabase in a test: the save fails.
      await native.event('name', ' Ayşe ');
      await native.event('submit');
      await settle(tester);
      expect(native.spec['error'], l.saveFailedLater);
      expect(native.action('submit')['enabled'], isTrue);
      expect(native.isUp, isTrue);
      native.dragAway();
      await settle(tester);
    }, variant: ios);
  });

  group('withdraw', () {
    testWidgets('keeping the application answers false', (tester) async {
      final results = await open(tester, showWithdrawSheet);
      expect(native.action('withdraw')['style'], 'destructive');
      await native.event('keep');
      await settle(tester);
      expect(results, [false]);
    }, variant: ios);

    testWidgets('dragging it away answers false', (tester) async {
      final results = await open(tester, showWithdrawSheet);
      native.dragAway();
      await settle(tester);
      expect(results, [false]);
    }, variant: ios);

    testWidgets('locked while deleting, open again when that fails', (
      tester,
    ) async {
      final results = await open(tester, showWithdrawSheet);
      await native.event('withdraw');
      await settle(tester);
      final updates = [
        for (final c in native.calls)
          if (c.method == 'updateSheet') c.arguments as Map,
      ];
      expect(updates.first['dismissible'], isFalse);
      expect(updates.last['dismissible'], isTrue);
      expect(updates.last['error'], isNotNull);
      expect(results, isEmpty);
      native.dragAway();
      await settle(tester);
    }, variant: ios);
  });

  testWidgets('about shows the version', (tester) async {
    await open(tester, showAboutSheet);
    expect(native.row('version')['value'], '1.5.0');
    native.dragAway();
    await settle(tester);
  }, variant: ios);

  testWidgets('every sheet falls back to ours when iOS refuses', (
    tester,
  ) async {
    native.refuses = true;
    await open(tester, showAboutSheet);
    expect(find.byType(AboutSheet), findsOneWidget);
  }, variant: ios);

  testWidgets('a sheet that must finish is not closed for a page', (
    tester,
  ) async {
    await open(
      tester,
      (_) => NativeSheet.show<void>(
        const SheetSpec(title: 'x', dismissible: false),
        onEvent: (_, _, _) {},
      ),
    );
    NativeSheet.dismiss();
    await settle(tester);
    expect(native.methods, ['showSheet']);
    native.dragAway();
    await settle(tester);
  }, variant: ios);

  testWidgets('the language menu: device, then each language', (tester) async {
    final container = ProviderContainer();
    addTearDown(container.dispose);
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp(
          locale: const Locale('tr'),
          supportedLocales: AppLocalizations.supportedLocales,
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          theme: appLightTheme,
          home: const Scaffold(body: LanguageRow()),
        ),
      ),
    );
    final menu = tester.widget<NativeMenuRow>(find.byType(NativeMenuRow));
    expect(menu.sections.first.single.selected, isTrue);
    expect(menu.sections.last.map((i) => i.id), containsAll(['en', 'tr', 'fr']));
    menu.onSelected('fr');
    await tester.pump();
    expect(container.read(localeOverrideProvider), const Locale('fr'));
    menu.onSelected('device');
    await tester.pump();
    expect(container.read(localeOverrideProvider), isNull);
  }, variant: ios);
}
