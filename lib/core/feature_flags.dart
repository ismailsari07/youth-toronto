/// Prayer reminders (back since 1.3.0, off 1.0.2–1.2.x). They were off
/// while prayer_cache held only today's row and the app filled later days
/// with it. Now the rows cover about 30 days and the app schedules only from
/// real rows (scheduleDays), as many days as fit in iOS's 64 slots. While false: nothing is
/// scheduled, every pending reminder is cancelled at launch, and the bell,
/// the reminders sheet and the reminder rows are hidden.
const bool kPrayerRemindersEnabled = true;

/// Sign in with Google, on iOS and Android (since 1.4.1; 1.1.0–1.4.0 shipped
/// Apple only). The button also needs the platform's OAuth client IDs
/// (kGoogleWebClientId, kGoogleIosClientId in social_auth.dart, and the
/// reversed iOS client ID as a URL scheme in ios/Runner/Info.plist): until
/// they're filled in it stays hidden, so this can be on before they exist.
const bool kGoogleSignInEnabled = true;
