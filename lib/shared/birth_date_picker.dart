import 'package:flutter/widgets.dart';

import '../l10n/l10n.dart';
import 'app_date_picker.dart';

/// The earliest date of birth the picker offers.
final firstBirthDate = DateTime(1920);

/// A date of birth, up to today. Nobody pages back month by month: see `far`
/// in [showAppDatePicker].
Future<DateTime?> showBirthDatePicker(BuildContext context, {DateTime? initial}) {
  final now = DateTime.now();
  return showAppDatePicker(
    context,
    title: context.l10n.dobField,
    initial: initial ?? DateTime(now.year - 25),
    first: firstBirthDate,
    last: DateTime(now.year, now.month, now.day),
    far: true,
  );
}
