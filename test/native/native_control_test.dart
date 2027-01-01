import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:myt_flutter/l10n/l10n.dart';
import 'package:myt_flutter/shared/app_date_picker.dart';
import 'package:myt_flutter/shared/birth_date_picker.dart';
import 'package:myt_flutter/theme/app_theme.dart';
import 'package:myt_flutter/ui/components/app_controls.dart';
import 'package:myt_flutter/ui/components/app_row.dart';
import 'package:myt_flutter/ui/components/app_scaffolding.dart';
import 'package:myt_flutter/ui/native/native_control.dart';

import 'fake_native_sheet.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final ios = TargetPlatformVariant.only(TargetPlatform.iOS);
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;

  late List<String> touches;
  late List<Map<Object?, Object?>> updates;
  Map<Object?, Object?>? created;
  MethodChannel? channel;

  setUp(() {
    touches = [];
    updates = [];
    created = null;
    channel = null;
    messenger.setMockMethodCallHandler(SystemChannels.platform_views, (
      call,
    ) async {
      if (call.method == 'create') {
        final args = call.arguments as Map;
        created = const StandardMessageCodec().decodeMessage(
          ByteData.sublistView(args['params'] as Uint8List),
        ) as Map<Object?, Object?>;
        channel = MethodChannel('${NativeControl.viewType}/${args['id']}');
        messenger.setMockMethodCallHandler(channel!, (call) async {
          updates.add(call.arguments as Map<Object?, Object?>);
          return null;
        });
      }
      if (call.method.endsWith('Gesture')) touches.add(call.method);
      return null;
    });
  });

  tearDown(() {
    messenger.setMockMethodCallHandler(SystemChannels.platform_views, null);
    if (channel case final c?) messenger.setMockMethodCallHandler(c, null);
  });

  Future<void> fromIos(Object? value) => messenger.handlePlatformMessage(
        channel!.name,
        const StandardMethodCodec().encodeMethodCall(MethodCall('event', value)),
        (_) {},
      );

  Future<void> pump(WidgetTester tester, Widget child, {String lang = 'en'}) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: appLightTheme,
        locale: Locale(lang),
        supportedLocales: AppLocalizations.supportedLocales,
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        home: Scaffold(body: child),
      ),
    );
    await tester.pump();
  }

  group('switch', () {
    testWidgets('sends the change, and goes back when the app refuses', (
      tester,
    ) async {
      final sent = <bool>[];
      await pump(
        tester,
        Center(child: AppSwitch(label: 'Events', value: true, onChanged: sent.add)),
      );
      expect(created, containsPair('on', true));
      await fromIos(false);
      await tester.pump();
      expect(sent, [false]);
      // This app kept it on.
      expect(updates.last['on'], isTrue);
    }, variant: ios);

    testWidgets('VoiceOver reads the row\'s name and can turn it', (tester) async {
      final handle = tester.ensureSemantics();
      final sent = <bool>[];
      await pump(
        tester,
        Center(child: AppSwitch(label: 'Events', value: true, onChanged: sent.add)),
      );
      final node = tester.getSemantics(find.bySemanticsLabel('Events'));
      expect(node, isSemantics(isToggled: true, hasTapAction: true));
      tester.binding.performSemanticsAction(
        SemanticsActionEvent(
          type: SemanticsAction.tap,
          viewId: tester.view.viewId,
          nodeId: node.id,
        ),
      );
      await tester.pump();
      expect(sent, [false]);
      handle.dispose();
    }, variant: ios);

    testWidgets('a locked one leaves the touch to its row', (tester) async {
      var opened = 0;
      await pump(
        tester,
        AppListRow(
          title: 'Row',
          trailing: const AppSwitch(label: 'Row', value: true),
          onTap: () => opened++,
        ),
      );
      expect(created, containsPair('enabled', false));
      await tester.tapAt(tester.getCenter(find.byType(AppSwitch)));
      expect(opened, 1);
      expect(touches, isNot(contains('acceptGesture')));
    }, variant: ios);

    testWidgets('a tap is the switch\'s, a scroll is the page\'s', (tester) async {
      await pump(
        tester,
        ListView(
          children: [
            Align(child: AppSwitch(label: 'a', value: true, onChanged: (_) {})),
            const SizedBox(height: 2000),
          ],
        ),
      );
      final at = tester.getCenter(find.byType(AppSwitch));
      await tester.tapAt(at);
      expect(touches, ['acceptGesture']);
      touches.clear();
      await tester.dragFrom(at, const Offset(0, -200));
      expect(touches, ['rejectGesture']);
      touches.clear();
    }, variant: ios);
  });

  testWidgets('segments: what iOS shows, and the choice', (tester) async {
    final handle = tester.ensureSemantics();
    final sent = <int>[];
    await pump(
      tester,
      AppSegmented(labels: const ['Events', 'News'], index: 0, onChanged: sent.add),
    );
    expect(created, containsPair('labels', ['Events', 'News']));
    await fromIos(1);
    await tester.pump();
    expect(sent, [1]);
    expect(
      tester.getSemantics(find.bySemanticsLabel('Events')),
      isSemantics(isSelected: true, hasTapAction: true),
    );
    handle.dispose();
  }, variant: ios);

  testWidgets('back: closes the page, and a swipe there is the page\'s', (
    tester,
  ) async {
    final handle = tester.ensureSemantics();
    await pump(
      tester,
      Builder(
        builder: (context) => TextButton(
          onPressed: () => Navigator.of(context).push(
            MaterialPageRoute<void>(
              builder: (_) => const Scaffold(
                body: PlainNavBar(eyebrow: 'A', title: 'Page'),
              ),
            ),
          ),
          child: const Text('open'),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    expect(created, containsPair('symbol', 'chevron.backward'));
    expect(find.bySemanticsLabel('Back'), findsOneWidget);
    final at = tester.getCenter(find.byType(NativeControl));
    await tester.tapAt(at);
    expect(touches, ['acceptGesture']);
    await fromIos(null);
    await tester.pumpAndSettle();
    expect(find.text('Page'), findsNothing);
    handle.dispose();
  }, variant: ios);

  group('date picker', () {
    late FakeNativeSheet native;
    setUp(() => native = FakeNativeSheet());
    tearDown(() => native.dispose());

    Future<List<DateTime?>> open(
      WidgetTester tester,
      Future<DateTime?> Function(BuildContext) show,
    ) async {
      final results = <DateTime?>[];
      await pump(
        tester,
        Builder(
          builder: (context) => TextButton(
            onPressed: () async => results.add(await show(context)),
            child: const Text('open'),
          ),
        ),
        lang: 'tr',
      );
      await tester.tap(find.text('open'));
      await settle(tester);
      return results;
    }

    testWidgets('a date of birth: wheels, in the app\'s language', (tester) async {
      final results = await open(
        tester,
        (c) => showBirthDatePicker(c, initial: DateTime(2200)),
      );
      final date = native.spec['date'] as Map;
      expect(date['first'], '1920-01-01');
      expect(date['value'], date['last'], reason: 'never in the future');
      expect(date['wheels'], isTrue);
      expect(date['locale'], 'tr');

      await native.event('date', '1990-03-31');
      await native.event('done');
      await settle(tester);
      expect(results, [DateTime(1990, 3, 31)]);
    }, variant: ios);

    testWidgets('closing it without "done" changes nothing', (tester) async {
      final results = await open(
        tester,
        (c) => showAppDatePicker(
          c,
          title: 'x',
          initial: DateTime(2026, 10, 18),
          first: DateTime(1900),
          last: DateTime(2100),
        ),
      );
      expect((native.spec['date'] as Map)['value'], '2026-10-18');
      await native.event('date', '2026-10-20');
      native.dragAway();
      await settle(tester);
      expect(results, [null]);
    }, variant: ios);

    testWidgets('Material\'s opens if iOS refuses', (tester) async {
      native.refuses = true;
      await open(tester, showBirthDatePicker);
      expect(find.byType(DatePickerDialog), findsOneWidget);
    }, variant: ios);
  });
}
