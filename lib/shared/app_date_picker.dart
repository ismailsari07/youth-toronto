import 'package:flutter/material.dart';

import '../l10n/l10n.dart';
import '../ui/native/native_sheet.dart';
import '../ui/native/native_ui.dart';

/// Picks a day: iOS's own picker in a native sheet, Material's elsewhere (and
/// if iOS can't show it). Null when closed without choosing. [far] is for a
/// day years away, like a date of birth: wheels on iOS, the year list first on
/// Android.
Future<DateTime?> showAppDatePicker(
  BuildContext context, {
  required String title,
  required DateTime initial,
  required DateTime first,
  required DateTime last,
  bool far = false,
}) async {
  final start = initial.isBefore(first)
      ? first
      : (initial.isAfter(last) ? last : initial);
  if (NativeUi.supported) {
    FocusManager.instance.primaryFocus?.unfocus();
    final l = context.l10n;
    var day = start;
    try {
      return await NativeSheet.show<DateTime>(
        SheetSpec(
          title: title,
          date: SheetDate(
            value: start,
            first: first,
            last: last,
            wheels: far,
            locale: Localizations.localeOf(context).toLanguageTag(),
          ),
          actions: [SheetAction(id: 'done', title: l.done)],
        ),
        onEvent: (sheet, id, value) {
          if (id == 'date') day = DateTime.parse(value as String);
          if (id == 'done') sheet.close(day);
        },
      );
    } catch (_) {
      // iOS couldn't show its sheet: Material's asks.
      if (!context.mounted) return null;
    }
  }
  return showDatePicker(
    context: context,
    initialDate: start,
    firstDate: first,
    lastDate: last,
    initialDatePickerMode: far ? DatePickerMode.year : DatePickerMode.day,
  );
}
