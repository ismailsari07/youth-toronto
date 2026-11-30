import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// Owner, 1.4.0: screens call them "Namaz bildirimleri" / "Prayer
/// notifications" / "Notifications de prière" everywhere (Prayer, the sheet,
/// Profile, Settings). "prayerReminders" stays only in the notifications'
/// own wording, which didn't change: the reminders themselves and, on
/// Android, their notification channel's name in the system settings.
void main() {
  test('only the reminder sync and the Android channel use prayerReminders', () {
    final users = [
      for (final f in Directory('lib').listSync(recursive: true).whereType<File>())
        if (f.path.endsWith('.dart') &&
            !f.path.startsWith('lib/l10n/') &&
            f.readAsStringSync().contains('.prayerReminders'))
          f.path,
    ]..sort();
    expect(users, [
      'lib/core/android/android_notifications.dart',
      'lib/core/reminder_sync.dart',
    ]);
  });
}
