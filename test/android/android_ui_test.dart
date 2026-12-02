import 'dart:io';

import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:myt_flutter/theme/app_theme.dart';
import 'package:myt_flutter/ui/components/refreshable.dart';

/// Android's look (Phase 4, 1.4.1): pull-to-refresh, edge-to-edge bars,
/// predictive back, the adaptive icon and the splash.
void main() {
  Future<void> pump(WidgetTester tester) => tester.pumpWidget(
        MaterialApp(
          theme: appLightTheme,
          home: Scaffold(
            body: RefreshableList(
              onRefresh: () async {},
              padding: const EdgeInsets.only(top: 40),
              children: const [SizedBox(height: 900, child: Text('row'))],
            ),
          ),
        ),
      );

  testWidgets("Android: Android's own pull-to-refresh, no bounce", (tester) async {
    await pump(tester);
    expect(find.byType(RefreshIndicator), findsOneWidget);
    expect(find.byType(CupertinoSliverRefreshControl), findsNothing);
    final scroll = tester.widget<CustomScrollView>(find.byType(CustomScrollView));
    expect(scroll.physics, isNot(isA<BouncingScrollPhysics>()));
  }, variant: TargetPlatformVariant.only(TargetPlatform.android));

  testWidgets('iOS keeps its control', (tester) async {
    await pump(tester);
    expect(find.byType(CupertinoSliverRefreshControl), findsOneWidget);
    expect(find.byType(RefreshIndicator), findsNothing);
  }, variant: TargetPlatformVariant.only(TargetPlatform.iOS));

  test('system bars: transparent, no scrim, icons follow the background', () {
    for (final (background, icons) in const [
      (Brightness.light, Brightness.dark),
      (Brightness.dark, Brightness.light),
    ]) {
      final s = statusBarOver(background);
      expect(s.statusBarColor, const Color(0x00000000));
      expect(s.systemNavigationBarColor, const Color(0x00000000));
      expect(s.systemNavigationBarContrastEnforced, isFalse);
      expect(s.statusBarIconBrightness, icons);
      expect(s.systemNavigationBarIconBrightness, icons);
      // iOS reads this one: what's behind the bar.
      expect(s.statusBarBrightness, background);
    }
    // Nothing paints the stock styles' opaque black navigation bar.
    final lib = Directory('lib').listSync(recursive: true).whereType<File>()
        .where((f) => f.path.endsWith('.dart'));
    for (final f in lib) {
      expect(f.readAsStringSync(), isNot(contains('SystemUiOverlayStyle.light')), reason: f.path);
      expect(f.readAsStringSync(), isNot(contains('SystemUiOverlayStyle.dark')), reason: f.path);
    }
  });

  group('native resources', () {
    const res = 'android/app/src/main/res';
    final manifest = File('android/app/src/main/AndroidManifest.xml').readAsStringSync();

    test('predictive back is on', () {
      expect(manifest, contains('android:enableOnBackInvokedCallback="true"'));
    });

    test('adaptive icon with the themed monochrome layer', () {
      final xml = File('$res/mipmap-anydpi-v26/ic_launcher.xml').readAsStringSync();
      expect(xml, contains('@mipmap/ic_launcher_foreground'));
      expect(xml, contains('@mipmap/ic_launcher_monochrome'));
      expect(xml, contains('@color/ic_launcher_background'));
      for (final (d, scale) in const [('mdpi', 1.0), ('hdpi', 1.5), ('xhdpi', 2.0), ('xxhdpi', 3.0), ('xxxhdpi', 4.0)]) {
        for (final layer in ['ic_launcher_foreground', 'ic_launcher_monochrome']) {
          final png = img.decodePng(File('$res/mipmap-$d/$layer.png').readAsBytesSync())!;
          expect(png.width, (108 * scale).round(), reason: '$d $layer');
        }
        final legacy = img.decodePng(File('$res/mipmap-$d/ic_launcher.png').readAsBytesSync())!;
        expect(legacy.width, (48 * scale).round(), reason: '$d legacy');
      }
    });

    test('the monochrome layer is one colour: alpha only', () {
      final png = img.decodePng(File('$res/mipmap-xxxhdpi/ic_launcher_monochrome.png').readAsBytesSync())!;
      for (final p in png) {
        if (p.a > 0) expect((p.r, p.g, p.b), (255, 255, 255));
      }
    });

    test('splash on the app ground, light and dark, before and from Android 12', () {
      final light = File('$res/values/colors.xml').readAsStringSync();
      final dark = File('$res/values-night/colors.xml').readAsStringSync();
      expect(light, contains('<color name="launch_ground">#EEF1EF</color>'));
      expect(dark, contains('<color name="launch_ground">#0A1310</color>'));
      for (final d in ['values-v31', 'values-night-v31']) {
        final s = File('$res/$d/styles.xml').readAsStringSync();
        expect(s, contains('windowSplashScreenBackground">@color/launch_ground'));
        expect(s, contains('windowSplashScreenAnimatedIcon">@mipmap/ic_launcher'));
      }
      expect(File('$res/drawable/launch_background.xml').readAsStringSync(), contains('@drawable/splash_tile'));
    });

    test('Google Play icon: 512 × 512 PNG under 1 MB', () {
      final file = File('android/play/icon-512.png');
      final png = img.decodePng(file.readAsBytesSync())!;
      expect((png.width, png.height), (512, 512));
      expect(file.lengthSync(), lessThan(1024 * 1024));
    });
  });
}
