import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart' show ThemeMode;
import 'package:flutter/services.dart';

/// UIKit's own components (ios/Runner/NativeUI/; docs/NATIVE-UI.md). iOS only:
/// elsewhere every caller keeps its Flutter widget.
abstract final class NativeUi {
  static const channel = MethodChannel('ca.papemosque.app/native_ui');

  static bool get supported =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.iOS;

  /// Gives iOS the in-app appearance, so what it draws (menus, the keyboard)
  /// matches the app when that differs from the phone's.
  static Future<void> setAppearance(ThemeMode mode) async {
    if (!supported) return;
    try {
      await channel.invokeMethod<void>('setAppearance', mode.name);
    } catch (_) {
      // iOS keeps following the phone.
    }
  }
}
