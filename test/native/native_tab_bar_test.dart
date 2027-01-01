import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:myt_flutter/theme/app_icon.dart';
import 'package:myt_flutter/theme/app_theme.dart';
import 'package:myt_flutter/ui/components/app_tab_bar.dart';
import 'package:myt_flutter/ui/native/native_tab_bar.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final ios = TargetPlatformVariant.only(TargetPlatform.iOS);
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;

  late List<Map<Object?, Object?>> updates;
  late List<String> touches;
  late List<int> selected;
  MethodChannel? channel;

  setUp(() {
    updates = [];
    touches = [];
    selected = [];
    channel = null;
    messenger.setMockMethodCallHandler(SystemChannels.platform_views, (
      call,
    ) async {
      if (call.method == 'create') {
        final id = (call.arguments as Map)['id'];
        channel = MethodChannel('${NativeTabBar.viewType}/$id');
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

  Future<void> fromIos(String method, Object? value) =>
      messenger.handlePlatformMessage(
        channel!.name,
        const StandardMethodCodec().encodeMethodCall(MethodCall(method, value)),
        (_) {},
      );

  Widget app({int index = 0, bool community = true, String? badge}) =>
      MaterialApp(
        theme: appLightTheme,
        home: Scaffold(
          extendBody: true,
          body: Builder(
            builder: (context) => ListView(
              padding: EdgeInsets.only(bottom: tabBottomInset(context)),
              children: [
                for (var i = 0; i < 30; i++)
                  SizedBox(height: 60, child: Text('row $i')),
              ],
            ),
          ),
          bottomNavigationBar: AppTabBar(
            tabs: [
              const AppTab(
                icon: AppIcons.mosque,
                symbol: AppTab.mosqueSymbol,
                label: 'Prayer',
              ),
              if (community)
                AppTab(
                  icon: AppIcons.calendar,
                  symbol: 'calendar',
                  label: 'Community',
                  badge: badge,
                ),
              const AppTab(
                icon: AppIcons.person,
                symbol: 'person',
                label: 'Profile',
              ),
            ],
            index: index,
            onSelect: selected.add,
          ),
        ),
      );

  testWidgets('tells iOS what changed, and only that', (tester) async {
    await tester.pumpWidget(app());
    await tester.pump();
    updates.clear();
    await tester.pumpWidget(app());
    expect(updates, isEmpty);

    await tester.pumpWidget(app(index: 1, badge: 'Unread'));
    await tester.pump();
    expect(updates.single['index'], 1);
    expect([for (final t in updates.single['tabs'] as List) (t as Map)['badge']], [
      false,
      true,
      false,
    ]);

    await tester.pumpWidget(app(community: false));
    await tester.pump();
    expect(updates.last['tabs'], hasLength(2));
  }, variant: ios);

  testWidgets('a tap selects, and the bar hears where the app is', (
    tester,
  ) async {
    await tester.pumpWidget(app());
    await tester.pump();
    updates.clear();
    await fromIos('select', 2);
    await tester.pump();
    expect(selected, [2]);
    // This app stayed on the first tab: the bar must go back to it.
    expect(updates.last['index'], 0);
  }, variant: ios);

  testWidgets('the height iOS measured moves the content with it', (
    tester,
  ) async {
    await tester.pumpWidget(app());
    await tester.pump();
    expect(tester.getSize(find.byType(NativeTabBar)).height, 49);
    await fromIos('height', 83.0);
    await tester.pump();
    final bar = tester.getRect(find.byType(NativeTabBar));
    expect(bar.height, 83);
    await tester.drag(find.text('row 2'), const Offset(0, -5000));
    await tester.pumpAndSettle();
    expect(tester.getRect(find.text('row 29')).bottom, lessThan(bar.top));
  }, variant: ios);

  testWidgets('touches on the bar are the bar\'s, those above the content\'s', (
    tester,
  ) async {
    await tester.pumpWidget(app());
    await tester.pump();
    final bar = tester.getRect(find.byType(NativeTabBar));
    await tester.tapAt(bar.center);
    expect(touches, ['acceptGesture']);
    touches.clear();
    // Inside the platform view, above the bar: the list still scrolls there.
    final row = tester.getTopLeft(find.text('row 1'));
    await tester.dragFrom(
      bar.topCenter - const Offset(0, NativeTabBar.headroom / 2),
      const Offset(0, -100),
    );
    await tester.pump();
    expect(touches, ['rejectGesture']);
    expect(tester.getTopLeft(find.text('row 1')).dy, lessThan(row.dy));
  }, variant: ios);

  testWidgets('VoiceOver gets one node per tab, and can open it', (
    tester,
  ) async {
    final handle = tester.ensureSemantics();
    await tester.pumpWidget(app(index: 1, badge: 'Unread'));
    await tester.pump();
    final node = tester.getSemantics(find.bySemanticsLabel('Community'));
    expect(node.value, 'Unread');
    expect(node.flagsCollection.isSelected, isNot(equals(
      tester.getSemantics(find.bySemanticsLabel('Prayer')).flagsCollection.isSelected,
    )));
    tester.binding.performSemanticsAction(
      SemanticsActionEvent(
        type: SemanticsAction.tap,
        viewId: tester.view.viewId,
        nodeId: tester.getSemantics(find.bySemanticsLabel('Profile')).id,
      ),
    );
    await tester.pump();
    expect(selected, [2]);
    handle.dispose();
  }, variant: ios);

  testWidgets('Android has Material\'s own bar', (tester) async {
    await tester.pumpWidget(app(badge: 'Unread'));
    expect(find.byType(NavigationBar), findsOneWidget);
    expect(find.byType(UiKitView), findsNothing);
    expect(find.byType(Badge), findsOneWidget);
    await tester.tap(find.text('Profile'));
    await tester.tap(find.text('Prayer'));
    expect(selected, [2, 0]);
  }, variant: TargetPlatformVariant.only(TargetPlatform.android));

  test('no glass painted by Flutter is left', () {
    for (final f in Directory('lib').listSync(recursive: true)) {
      if (f is! File || !f.path.endsWith('.dart')) continue;
      expect(f.readAsStringSync(), isNot(contains('BackdropFilter(')), reason: f.path);
    }
  });
}
