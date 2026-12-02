import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:yaml/yaml.dart';

/// The Play release (since 1.4.1): the upload key comes only from Codemagic's
/// android_signing or a local key.properties, never from the repository, and
/// the android-release workflow tests, signs and keeps the .aab without
/// publishing it (docs/ANDROID_RELEASE.md).
void main() {
  final gradle = File('android/app/build.gradle.kts').readAsStringSync();
  final workflows = (loadYaml(File('codemagic.yaml').readAsStringSync()) as YamlMap)['workflows'] as YamlMap;
  final release = workflows['android-release'] as YamlMap;
  final scripts = [for (final s in release['scripts'] as YamlList) (s as YamlMap)['script'] as String];

  test('release builds read the upload key from Codemagic or key.properties', () {
    for (final name in ['CM_KEYSTORE_PATH', 'CM_KEYSTORE_PASSWORD', 'CM_KEY_ALIAS', 'CM_KEY_PASSWORD']) {
      expect(gradle, contains('env["$name"]'));
    }
    expect(gradle, contains('rootProject.file("key.properties")'));
    expect(gradle, contains('if (uploadKey != null) "upload" else "debug"'));
    // No password or keystore written into the build file.
    expect(gradle, isNot(contains(RegExp(r'(store|key)Password\s*=\s*"'))));
    expect(gradle, isNot(contains(RegExp(r'storeFile\s*=\s*file\("'))));
  });

  test('R8 keeps the notification models that saved reminders are read back with', () {
    expect(gradle, contains('"proguard-rules.pro"'));
    final rules = File('android/app/proguard-rules.pro').readAsStringSync();
    expect(rules, contains('-keep class com.dexterous.flutterlocalnotifications.** { *; }'));
  });

  test('keystores and key.properties stay out of git', () {
    final ignored = File('.gitignore').readAsStringSync() + File('android/.gitignore').readAsStringSync();
    for (final pattern in ['*.jks', '*.keystore', 'key.properties']) {
      expect(ignored, contains(pattern));
    }
    final tracked = Process.runSync('git', ['ls-files']).stdout as String;
    expect(tracked, isNot(contains(RegExp(r'\.(jks|keystore)$|key\.properties$', multiLine: true))));
  });

  test('the workflow signs with the uploaded key, tests first and publishes nothing', () {
    final env = release['environment'] as YamlMap;
    expect(env['flutter'], '3.38.5');
    expect(env['android_signing'], ['pape_upload_key']);
    expect(release.containsKey('publishing'), isFalse);
    expect(release.containsKey('triggering'), isFalse);
    expect((release['inputs'] as YamlMap).containsKey('build_number'), isTrue);
    final build = scripts.indexWhere((s) => s.contains('flutter build appbundle --release'));
    expect(build, greaterThan(0));
    expect(scripts[build], contains(r'--build-number="$APP_BUILD_NUMBER"'));
    expect(scripts.indexWhere((s) => s.trim() == 'flutter test'), lessThan(build));
    expect(scripts.indexWhere((s) => s.trim() == 'flutter analyze'), lessThan(build));
    expect(scripts.any((s) => s.contains(':app:testDebugUnitTest')), isTrue);
    expect(scripts.any((s) => s.contains('CN=Android Debug')), isTrue);
    expect(release['artifacts'], contains('build/app/outputs/bundle/release/app-release.aab'));
  });
}
