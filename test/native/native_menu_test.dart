import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:myt_flutter/features/profile/widgets/appearance_sheet.dart';
import 'package:myt_flutter/l10n/l10n.dart';
import 'package:myt_flutter/theme/app_theme.dart';
import 'package:myt_flutter/theme/theme_mode_provider.dart';
import 'package:myt_flutter/ui/native/native_menu.dart';
import 'package:myt_flutter/ui/native/native_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// The Appearance row's native menu, with iOS's side played by the test:
/// what the button is told, what a choice does, and who gets a touch.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final ios = TargetPlatformVariant.only(TargetPlatform.iOS);
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  const codec = StandardMethodCodec();

  late List<String> touches;
  late List<Map<Object?, Object?>> updates;
  Map<Object?, Object?>? created;
  int? viewId;

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    touches = [];
    updates = [];
    created = null;
    viewId = null;
    messenger.setMockMethodCallHandler(SystemChannels.platform_views, (
      call,
    ) async {
      if (call.method == 'create') {
        final args = call.arguments as Map<Object?, Object?>;
        expect(args['viewType'], NativeMenuRow.viewType);
        viewId = args['id'] as int;
        created = const StandardMessageCodec().decodeMessage(
          ByteData.sublistView(args['params'] as Uint8List),
        ) as Map<Object?, Object?>;
        messenger.setMockMethodCallHandler(
          MethodChannel('${NativeMenuRow.viewType}/$viewId'),
          (call) async {
            expect(call.method, 'update');
            updates.add(call.arguments as Map<Object?, Object?>);
            return null;
          },
        );
      }
      if (call.method.endsWith('Gesture')) touches.add(call.method);
      return null;
    });
  });

  tearDown(() {
    messenger.setMockMethodCallHandler(SystemChannels.platform_views, null);
    if (viewId != null) {
      messenger.setMockMethodCallHandler(
        MethodChannel('${NativeMenuRow.viewType}/$viewId'),
        null,
      );
    }
  });

  Future<ProviderContainer> pump(
    WidgetTester tester, {
    Locale locale = const Locale('tr'),
    double textScale = 1,
  }) async {
    tester.view.physicalSize = const Size(375, 667);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final container = ProviderContainer();
    addTearDown(container.dispose);
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp(
          locale: locale,
          supportedLocales: AppLocalizations.supportedLocales,
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          theme: appLightTheme,
          home: MediaQuery.withClampedTextScaling(
            minScaleFactor: textScale,
            maxScaleFactor: textScale + 0.001,
            child: Scaffold(
              body: ListView(
                children: const [
                  AppearanceRow(nativeMenu: true),
                  SizedBox(height: 2000),
                ],
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    return container;
  }

  Future<void> select(WidgetTester tester, String id) async {
    await messenger.handlePlatformMessage(
      '${NativeMenuRow.viewType}/$viewId',
      codec.encodeMethodCall(MethodCall('select', id)),
      (_) {},
    );
    await tester.pumpAndSettle();
  }

  List<Map<Object?, Object?>> items(Map<Object?, Object?> args) => [
        for (final section in args['sections'] as List)
          for (final item in section as List) item as Map<Object?, Object?>,
      ];

  testWidgets('the button gets translated texts, icons and the check', (
    tester,
  ) async {
    await pump(tester);
    final args = created!;
    expect(args['value'], 'Sistem');
    expect((args['sections'] as List).map((s) => (s as List).length), [1, 2]);
    expect(items(args).map((i) => i['title']), ['Sistem', 'Açık', 'Koyu']);
    expect(items(args).map((i) => i['selected']), [true, false, false]);
    expect(items(args).every((i) => i['icon'] != null), isTrue);
  }, variant: ios);

  testWidgets('a choice changes the app and is sent back once', (tester) async {
    final container = await pump(tester);
    await select(tester, 'dark');
    expect(container.read(themeModeProvider), ThemeMode.dark);
    expect(await ThemeModeStore.load(), ThemeMode.dark);
    expect(updates.where((u) => u['value'] == 'Koyu'), hasLength(1));
    expect(items(updates.last).map((i) => i['selected']), [false, false, true]);
  }, variant: ios);

  testWidgets('a quick tap goes to the button', (tester) async {
    await pump(tester);
    await tester.tap(find.byType(UiKitView));
    await tester.pump();
    expect(touches, ['acceptGesture']);
  }, variant: ios);

  testWidgets('a resting finger goes to the button while still down', (
    tester,
  ) async {
    await pump(tester);
    final finger = await tester.startGesture(
      tester.getCenter(find.byType(UiKitView)),
    );
    await tester.pump(const Duration(milliseconds: 100));
    expect(touches, isEmpty);
    await tester.pump(const Duration(milliseconds: 60));
    expect(touches, ['acceptGesture']);
    // Sliding on to an item no longer scrolls the list.
    await finger.moveBy(const Offset(0, -80));
    await tester.pump();
    expect(tester.state<ScrollableState>(find.byType(Scrollable)).position.pixels, 0);
    await finger.up();
    await tester.pumpAndSettle();
    expect(touches, ['acceptGesture']);
  }, variant: ios);

  testWidgets('a drag from the row scrolls the list instead', (tester) async {
    await pump(tester);
    await tester.drag(find.byType(UiKitView), const Offset(0, -200));
    await tester.pumpAndSettle();
    expect(touches, ['rejectGesture']);
    expect(
      tester.state<ScrollableState>(find.byType(Scrollable)).position.pixels,
      greaterThan(0),
    );
  }, variant: ios);

  testWidgets('VoiceOver gets one node, without a tap action', (tester) async {
    final semantics = tester.ensureSemantics();
    await pump(tester);
    final node = tester.getSemantics(find.byType(NativeMenuRow));
    expect(node, matchesSemantics(label: 'Görünüm', value: 'Sistem', isButton: true));
    expect(node.childrenCount, 0);
    semantics.dispose();
  }, variant: ios);

  testWidgets('the member\'s text size reaches the button', (tester) async {
    await pump(tester, locale: const Locale('fr'), textScale: 2);
    expect(created!['fontSize'], closeTo(30, 0.1));
    expect(tester.takeException(), isNull);
  }, variant: ios);

  testWidgets('Android keeps the sheet', (tester) async {
    await pump(tester);
    expect(find.byType(UiKitView), findsNothing);
    await tester.tap(find.byType(AppearanceRow));
    await tester.pumpAndSettle();
    expect(find.text('Koyu'), findsOneWidget);
  }, variant: TargetPlatformVariant.only(TargetPlatform.android));

  testWidgets('iOS is told the in-app appearance', (tester) async {
    final sent = <Object?>[];
    messenger.setMockMethodCallHandler(NativeUi.channel, (call) async {
      sent.add((call.method, call.arguments));
      return null;
    });
    addTearDown(() => messenger.setMockMethodCallHandler(NativeUi.channel, null));
    for (final mode in ThemeMode.values) {
      await NativeUi.setAppearance(mode);
    }
    expect(sent, [
      ('setAppearance', 'system'),
      ('setAppearance', 'light'),
      ('setAppearance', 'dark'),
    ]);
  }, variant: ios);
}
