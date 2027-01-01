import 'package:flutter/services.dart';

import 'native_ui.dart';

/// One row of a native list sheet. [icon] is an SF Symbol name.
class NativeSheetRow {
  const NativeSheetRow({
    required this.id,
    required this.title,
    required this.icon,
  });

  final String id;
  final String title;
  final String icon;
}

/// iOS's own sheet (UISheetPresentationController) with a SwiftUI list.
abstract final class NativeSheet {
  /// Whether one is up. Flutter can't draw over it.
  static bool get isOpen => _isOpen;
  static bool _isOpen = false;

  /// The chosen row's id once the sheet has closed, null when it closed
  /// without a choice. Throws when iOS couldn't show it, so the caller can
  /// open its Flutter sheet instead.
  static Future<String?> showList({
    required String title,
    required String note,
    required List<List<NativeSheetRow>> sections,
  }) async {
    if (_isOpen) return null;
    _isOpen = true;
    try {
      return await NativeUi.channel.invokeMethod<String>('showListSheet', {
        'title': title,
        'note': note,
        'sections': [
          for (final section in sections)
            [
              for (final row in section)
                {'id': row.id, 'title': row.title, 'icon': row.icon},
            ],
        ],
      });
    } finally {
      _isOpen = false;
    }
  }

  /// Closes the open sheet, before a page opens under it.
  static Future<void> dismiss() async {
    if (!_isOpen) return;
    try {
      await NativeUi.channel.invokeMethod<void>('dismissSheet');
    } on PlatformException catch (_) {
      // It is closing already.
    }
  }
}
