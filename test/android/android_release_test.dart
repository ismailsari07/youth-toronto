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

  group('generate-upload-key (one-off, no Java needed locally)', () {
    final gen = workflows['generate-upload-key'] as YamlMap;
    final genScripts = [for (final s in gen['scripts'] as YamlList) (s as YamlMap)['script'] as String];
    final all = genScripts.join('\n');

    test('started by hand, publishes nothing, keeps only the keystore', () {
      expect(gen.containsKey('triggering'), isFalse);
      expect(gen.containsKey('publishing'), isFalse);
      expect(gen.containsKey('cache'), isFalse);
      expect(gen['artifacts'], ['upload-key/pape-upload.jks']);
    });

    test('the password reaches keytool only through the environment, never printed', () {
      final inputs = gen['inputs'] as YamlMap;
      expect((inputs['keystore_password'] as YamlMap).containsKey('default'), isFalse);
      final vars = (gen['environment'] as YamlMap)['vars'] as YamlMap;
      expect(vars['UPLOAD_KEY_PASSWORD'], r'${{ inputs.keystore_password }}');
      expect(all, isNot(contains('inputs.')));
      expect(all, contains('-storepass:env UPLOAD_KEY_PASSWORD'));
      expect(all, contains('-keypass:env UPLOAD_KEY_PASSWORD'));
      // Only its length may be shown; no echo, printf or -x trace of the value.
      final uses = RegExp(r'\$\{?#?UPLOAD_KEY_PASSWORD').allMatches(all).length;
      final lengths = RegExp(r'\$\{#UPLOAD_KEY_PASSWORD\}').allMatches(all).length;
      final caseTest = RegExp(r'case "\$UPLOAD_KEY_PASSWORD" in').allMatches(all).length;
      expect(uses, lengths + caseTest);
      expect(all, isNot(contains('set -x')));
      for (final s in genScripts) {
        expect(s.trimLeft(), startsWith('set +x'));
      }
    });

    test('the key the release build expects', () {
      expect(all, contains('-storetype PKCS12'));
      expect(all, contains('-keyalg RSA -keysize 2048 -validity 10000'));
      expect(all, contains('-alias upload'));
      expect(all, contains('-dname "CN=Pape Mosque, O=Canadian Turkish Islamic Trust, L=Toronto, ST=ON, C=CA"'));
      expect(all, contains('SHA1:'));
    });
  });
}
