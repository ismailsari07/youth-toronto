import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import '../../core/registration/registration_form.dart' show isoDate;
import 'native_ui.dart';

/// One row of a native sheet. Icons are SF Symbol names; ids come back in
/// [NativeSheet.show]'s `onEvent`.
class SheetRow {
  const SheetRow._(this._map);

  /// Opens something.
  SheetRow.link({required String id, required String title, String? icon})
      : this._({'kind': 'link', 'id': id, 'title': title, 'icon': icon});

  /// Reads only: [value] at the end, [detail] under the title. [action] is a
  /// small button that sends the row's id.
  SheetRow.info({
    required String id,
    required String title,
    String? icon,
    String? value,
    String? detail,
    String? action,
  }) : this._({
          'kind': 'info',
          'id': id,
          'title': title,
          'icon': icon,
          'value': value,
          'detail': detail,
          'action': action,
        });

  /// Sends its id with a bool.
  SheetRow.toggle({
    required String id,
    required String title,
    String? icon,
    required bool on,
    bool enabled = true,
  }) : this._({
          'kind': 'toggle',
          'id': id,
          'title': title,
          'icon': icon,
          'on': on,
          'enabled': enabled,
        });

  /// One of several. With [playing] it has a play/stop button, which sends
  /// `play:<id>`.
  SheetRow.choice({
    required String id,
    required String title,
    required bool selected,
    bool enabled = true,
    bool? playing,
    String? playLabel,
  }) : this._({
          'kind': 'choice',
          'id': id,
          'title': title,
          'on': selected,
          'enabled': enabled,
          'playing': playing,
          'playLabel': playLabel,
        });

  SheetRow.button({required String id, required String title})
      : this._({'kind': 'button', 'id': id, 'title': title});

  /// A one-line name field. Sends its id with the text on every change, and
  /// `submit` on Done.
  SheetRow.field({required String id, required String hint})
      : this._({'kind': 'field', 'id': id, 'title': hint});

  SheetRow.text({required String id, required String text})
      : this._({'kind': 'text', 'id': id, 'title': text});

  final Map<String, Object?> _map;
}

class SheetSection {
  const SheetSection({this.header, this.footer, required this.rows});

  final String? header;
  final String? footer;
  final List<SheetRow> rows;
}

enum SheetActionStyle { primary, secondary, destructive }

/// A full-width button at the sheet's foot.
class SheetAction {
  const SheetAction({
    required this.id,
    required this.title,
    this.style = SheetActionStyle.primary,
    this.enabled = true,
    this.busy = false,
  });

  final String id;
  final String title;
  final SheetActionStyle style;
  final bool enabled;
  final bool busy;
}

/// A day to pick. Sends `date` with "2027-01-31" on every change.
class SheetDate {
  const SheetDate({
    required this.value,
    required this.first,
    required this.last,
    this.wheels = false,
    required this.locale,
  });

  final DateTime value;
  final DateTime first;
  final DateTime last;

  /// Day, month and year wheels instead of a month's calendar.
  final bool wheels;

  /// The app's language, which can differ from the phone's.
  final String locale;

  Map<String, Object?> _toMap() => {
        'value': isoDate(value),
        'first': isoDate(first),
        'last': isoDate(last),
        'wheels': wheels,
        'locale': locale,
      };
}

/// Everything a sheet shows: a [date], sections of rows, or with none a question
/// ([icon], [heading], [message]).
class SheetSpec {
  const SheetSpec({
    this.title = '',
    this.date,
    this.icon,
    this.heading,
    this.message,
    this.danger = false,
    this.sections = const [],
    this.actions = const [],
    this.error,
    this.dismissible = true,
    this.tall = false,
  });

  final String title;
  final SheetDate? date;
  final String? icon;
  final String? heading;
  final String? message;
  final bool danger;
  final List<SheetSection> sections;
  final List<SheetAction> actions;

  /// Shown over the buttons.
  final String? error;

  /// False while something must finish first.
  final bool dismissible;
  final bool tall;

  Map<String, Object?> toMap() => {
        'title': title,
        'date': date?._toMap(),
        'icon': icon,
        'heading': heading,
        'message': message,
        'danger': danger,
        'error': error,
        'dismissible': dismissible,
        'tall': tall,
        'sections': [
          for (final s in sections)
            {
              'header': s.header,
              'footer': s.footer,
              'rows': [for (final r in s.rows) r._map],
            },
        ],
        'actions': [
          for (final a in actions)
            {
              'id': a.id,
              'title': a.title,
              'style': a.style.name,
              'enabled': a.enabled,
              'busy': a.busy,
            },
        ],
      };
}

/// iOS's own sheet (UISheetPresentationController) with SwiftUI inside. One at
/// a time; Flutter can't draw over it.
class NativeSheet<T> {
  NativeSheet._(this._spec, this._onEvent);

  static NativeSheet<Object?>? _open;

  /// Whether one is up.
  static bool get isOpen => _open != null;

  SheetSpec _spec;
  final void Function(NativeSheet<T> sheet, String id, Object? value) _onEvent;
  String? _sent;
  T? _result;
  bool _closing = false;

  /// Shows [spec] and completes once the sheet is gone: with what [close] was
  /// given, or null when the member closed it. [onOpen] runs first, for what
  /// keeps the sheet up to date. Throws when iOS couldn't show it, so the
  /// caller can open its Flutter sheet instead.
  static Future<T?> show<T>(
    SheetSpec spec, {
    required void Function(NativeSheet<T> sheet, String id, Object? value)
        onEvent,
    void Function(NativeSheet<T> sheet)? onOpen,
  }) async {
    if (isOpen) return null;
    final sheet = NativeSheet<T>._(spec, onEvent);
    _open = sheet;
    NativeUi.channel.setMethodCallHandler(_handle);
    try {
      final map = spec.toMap();
      sheet._sent = jsonEncode(map);
      final gone = NativeUi.channel.invokeMethod<void>('showSheet', map);
      onOpen?.call(sheet);
      await gone;
      return sheet._result;
    } finally {
      _open = null;
    }
  }

  static Future<void> _handle(MethodCall call) async {
    final sheet = _open;
    if (call.method != 'sheetEvent' || sheet == null || sheet._closing) return;
    final args = call.arguments as Map<Object?, Object?>;
    sheet._event(args['id'] as String, args['value']);
  }

  void _event(String id, Object? value) => _onEvent(this, id, value);

  /// Redraws the sheet, if it's still up and anything changed.
  void update(SheetSpec spec) {
    if (!identical(_open, this) || _closing) return;
    _spec = spec;
    final map = spec.toMap();
    final encoded = jsonEncode(map);
    if (encoded == _sent) return;
    _sent = encoded;
    unawaited(_invoke('updateSheet', map));
  }

  /// A switch moved on the iOS side already: what was last sent no longer
  /// says how it looks, so the next [update] goes out even if equal.
  void resend() => _sent = null;

  /// Closes the sheet; [show] then completes with [result].
  void close([T? result]) {
    if (!identical(_open, this) || _closing) return;
    _closing = true;
    _result = result;
    unawaited(_invoke('closeSheet'));
  }

  /// Closes the open sheet, if it may close, before a page opens under it.
  static void dismiss() {
    final sheet = _open;
    if (sheet != null && sheet._spec.dismissible) sheet.close();
  }

  static Future<void> _invoke(String method, [Object? args]) async {
    try {
      await NativeUi.channel.invokeMethod<void>(method, args);
    } catch (_) {
      debugPrint('NativeSheet: $method failed');
    }
  }
}
