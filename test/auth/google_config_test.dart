import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:myt_flutter/core/social_auth.dart';

/// Google sign-in's setup in the app. The client IDs come from Google Cloud
/// (project pape-mosquee); see docs/google-sign-in.md for every step.
void main() {
  final plist = File('ios/Runner/Info.plist').readAsStringSync();

  test('the iOS client ID, reversed, is a URL scheme (Google returns to the app through it)', () {
    if (kGoogleIosClientId.isEmpty) {
      expect(plist, isNot(contains('com.googleusercontent.apps.')),
          reason: 'a scheme without its client ID in social_auth.dart');
      return;
    }
    final id = kGoogleIosClientId.replaceAll('.apps.googleusercontent.com', '');
    expect(plist, contains('<string>com.googleusercontent.apps.$id</string>'));
  });

  test('IDs are OAuth client IDs, not secrets or URLs', () {
    for (final id in [kGoogleWebClientId, kGoogleIosClientId]) {
      if (id.isEmpty) continue;
      expect(id, matches(RegExp(r'^\d+-[a-z0-9]+\.apps\.googleusercontent\.com$')));
    }
    if (kGoogleIosClientId.isNotEmpty) {
      expect(kGoogleIosClientId, isNot(kGoogleWebClientId));
    }
  });
}
