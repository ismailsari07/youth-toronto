# Pape Mosque app (youth-toronto)

Flutter 3.38.5 · Riverpod · go_router · supabase_flutter. iOS, built on Codemagic, shipped through TestFlight.
Three tabs: Prayer (home), Community (events + announcements), Profile.

## Shared context lives in the admin panel

One Supabase project (`onczqxxdvmmmdcuhmyio`) serves this app, the website, pape-api and the admin panel.
The panel repo `github.com/ismailsari07/pape-admin` owns the schema and the shared briefing: read its
CLAUDE.md §2 (prayer pipeline), §3 (tables), §5 (decisions) and §8 (progress) before planning data work.
If this file contradicts it, the panel's CLAUDE.md wins; fix this file.

Rules that matter here:
- Prayer times come only from `prayer_cache`. Never call Diyanet or pape-api from the app.
- Never log personal data (names, emails, phones, document paths or URLs).
- Admins signed into the app get admin RLS: filter explicitly (`is_published`, announcement `status` and
  `expires_at`, banner `enabled`/`ends_at`) instead of trusting RLS to hide drafts.

## Content from the database (since 1.0.1)

Mosque info, opening hours, cemetery, burial contacts, the services list, links, the emergency banner and the
app config (minimum version, feature toggles) are edited in the panel and read with one call,
`rpc('app_content_bundle')` → `{version, content{mosque_info, cemetery, links, app_banner, app_config},
services[], contacts[]}`. Code: `lib/core/content/`.

- Fetched after the first frame and on resume after 15+ minutes; never blocks the UI.
- Order: live → last good bundle (shared_preferences) → `assets/content_defaults.json`. Parsed defensively:
  a bad required field falls back to the default's; a missing optional field (links, socials, lat/lng) is
  empty, because the database omits empty keys.
- Texts are `{tr, en, fr}`; fallback: chosen language → English → Turkish.
- The app checks the banner's `enabled`/`ends_at` itself. The update screen blocks only on fetched or cached
  data, only with an App Store link, and only when the app's version is below `min_supported_version`.
- UI strings stay in the ARB files (`lib/l10n/`); only content comes from the database.

## Donations (since 1.0.5)

Apple rule: donations happen OUTSIDE the app. The Donate pill on Prayer and the Donate row on Profile open one
standard bottom sheet, `showDonateSheet` (`lib/features/donations/donate_sheet.dart`, via `showAppSheet`, styled
like the Appearance sheet; since 1.0.7, replacing 1.0.5's pull-down menu). Each row closes the sheet and opens
the website in Safari (`LaunchMode.externalApplication`); never add a form or a web view.

- The pill (since 1.1.1, replacing the hero's heart circle; `HeroIdentityRow` in
  `lib/features/prayer/widgets/hero_identity_row.dart`): heart + `donatePill`, white with the hero button's green
  text, no animation, 44 pt tap target, VoiceOver reads `donation`. French is "Donner": "Faire un don" cut the mosque
  line on an iPhone SE. `test/prayer/hero_identity_row_test.dart` measures it with the bundled Manrope at 375 pt.
- Rows: active `donation_funds` (public read) in `display_order`, `is_active` filtered in the app, `unassigned`
  never shown, then "All donation options". Code: `lib/core/donations/`, `lib/features/donations/`.
- Cached like the content bundle (launch, resume after 15+ minutes); with nothing cached only "All donation
  options" shows.
- URL: `links.donation` from the bundle, else `https://papemosque.ca/donation`; a fund adds `?fund=<slug>`,
  which the website turns into that fund's open form.
- Fund titles (since 1.4.0): `title_i18n` from the panel's Fonlar, in the app language, then EN, then TR. The plain
  `title` column is a copy of Turkish and the fallback, also for lists cached before 1.4.0.

## Push notifications (since 1.0.8)

FCM, iOS and Android (Android since 1.4.1, see "Android"; `PushPlatform.start()` returns the unsupported
platform elsewhere, or on an Android build without `google-services.json`, and every push UI hides itself). The server side (`push_devices`, the sender) lives in
pape-admin (§3 `push_devices`, §5). Code: `lib/core/push/`, `lib/shared/providers/push_provider.dart`,
`lib/features/push/`.

- Per device, no login: `install_id` + secret in the Keychain (`first_unlock`; survives reinstall), never
  logged. RPCs `register_device`, `set_event_notifications`, `device_settings`; error codes in `push_api.dart`.
- `register_device` only when the payload's fingerprint changed or 24 h passed; 1 h pause after a throttle or
  53400. The FCM token comes from `getToken()` (not 17.x's FID API: the sender targets registration tokens).
- Pre-prompt sheet before the iOS prompt: only while iOS hasn't asked, once per session, 3 days after
  "Şimdi değil", never on its own after 3 (`push_prompt.dart`). If it never appears on a test phone, check
  iOS Settings first: when an earlier build already got permission, iOS has asked, so the sheet correctly
  stays hidden (seen on the 1.0.8 TestFlight check). To see it, use a phone that hasn't granted or refused
  the app's notifications. Taps route via `pushRoute()` to
  `/community/event/:id` / `/community/announcement/:id` (loaded by id, published filter), else Community.
- `AppDelegate` keeps itself as the notification-center delegate, so Firebase doesn't replace it; both
  plugins get every callback. Prayer reminders are back (1.3.0): on the phone, check that a foreground reminder
  isn't presented twice (both plugins answer `willPresent` for local notifications).
- Firebase pinned to `firebase_core` 4.x / `firebase_messaging` 16.x; 17.0 (Firebase iOS SDK 13) is untested.

## Sign in with Apple and Google (Apple since 1.1.0, Google since 1.4.1)

Setup steps (Google Cloud, Supabase) and behaviour: `docs/google-sign-in.md`. Apple: iOS only (`appleSignInSupported`),
hidden on Android. Google: iOS and Android (`googleSignInSupported`): `kGoogleSignInEnabled` (true) and the platform's OAuth
client IDs in `social_auth.dart` (Web everywhere, iOS on iOS); without them the button stays hidden. Apple is required as soon
as Google is offered on iOS (App Review 4.8).

Native only, both through `signInWithIdToken` with a fresh nonce (SHA-256 to Apple/Google, raw to Supabase; Google's
`initialize(clientId:, serverClientId:, nonce:)` is called per sign-in). Never a web redirect. Code:
`lib/core/auth_service.dart`, `lib/core/social_auth.dart`, `lib/features/profile/widgets/social_sign_in_buttons.dart`.

- Buttons above the email form on sign-in and sign-up: on iOS Apple first, same size as Google; on Android Google only. Social
  sign-ups have no phone or date of birth (the marriage flow asks for the date of birth).
- Apple sends the name only on the first authorization. It goes to `set_my_initial_name()` and waits in the Keychain
  (`PendingAppleName`) until saved; retried at launch. An Apple account without a name has `full_name = ''`; Profile
  shows "İsim ekle" while the name is still automatic (`isAutomaticName`, same rule as the RPC).
- Same verified email → Supabase links to the existing account (pape-admin CLAUDE.md §5, incl. the risk until SMTP).
- Delete: an Apple account gets 428 from `delete-account`, confirms with Apple once more, and the function revokes
  the Apple tokens before deleting (secrets `APPLE_TEAM_ID`, `APPLE_SIWA_KEY_ID`, `APPLE_SIWA_PRIVATE_KEY`; Deno tests
  in `supabase/functions/delete-account/`, run with `npx deno@2.5.6 test supabase/functions/delete-account/`).
- Delete on Android of an account with an Apple identity: the 428 can't be answered there, so `deleteAccount` returns
  `appleOnlyOnIphone` ("delete it on an iPhone or contact the mosque").
- iOS config: `com.apple.developer.applesignin` in `Runner.entitlements`; for Google the reversed iOS client ID as a URL
  scheme in `Info.plist` (`test/auth/google_config_test.dart`). GCP project `pape-mosquee` (also Firebase's); client IDs
  aren't secrets.

## Event registration (since 1.2.0)

Contract: pape-admin CLAUDE.md §10 (the server enforces everything; the app's checks only warn earlier). Decided
2026-10-18 (D1–D8, plan with screenshots: https://claude.ai/artifact/SuzywhUZgD5KgZG4HP4FmL). Code:
`lib/core/registration/`, `lib/shared/providers/registration_provider.dart`, `lib/features/registration/`.

- An event with `registration_form` gets a "Kayıt" badge on its card (no button: the list doesn't know the state)
  and registers in the app; `registration_link` events are unchanged. The page calls `event_registration_state`
  (always the source of the form and `form_version`, refetched on sign-in/out) and `record_event_view` (once per
  event per session, device credentials, errors ignored; "X kişi görüntüledi" only when `views` isn't null).
- What shows per state, and every error's text (TR/EN/FR ARB keys `reg*`): `event_registration_section.dart`,
  `registration_errors.dart`, `registration_text.dart`. `no_profile` has its own text (D2). Deadlines read
  "Son kayıt tarihi: …" (no Turkish suffix, D3), on the mosque's clock. Kill switch off hides everything except a
  member's own "Kayıtlısın" (D4). Unknown status = closed; an unknown required question type blocks sending with
  "update the app", an unknown optional one is skipped (D6).
- A number question without `integer` allows decimals, as the server reads it (D1; §10 fixed to match in
  pape-admin 3bc50b0). `test/fixtures/registration-forms.json` is a copy of pape-admin's shared fixture: refresh it when the
  server's form rules change (the test compares the app's parse with the server's signature).
- Nothing personal on disk: state in Riverpod memory, the draft (D8) in a session-only provider cleared on success
  and on member change.
- Push link: `register_device` is forced after every sign-in/sign-out (`main.dart`), because the payload's
  fingerprint has no member. After registering, the event leaves the local mute list (the server dropped its
  mute); `set_event_notifications` answering `P0001 registered` is `PushError.registered` (toggle stays on). The
  event's notification row is on and locked only while push can arrive (D5).

## Contribution box (next version after 1.3.1)

Optional "call this number to contribute" card on the event page, after "About this event"
(`lib/features/community/widgets/event_contribution_card.dart`). Information only, no payment. Columns
`youth_events.contribution_phone/_heading/_text/_name`: no phone means no card. The phone is always
`416 555 0142` (Canada/US, set by the panel), so `telUri` dials it. The heading and text are single-language, like
the event title; only "Tap to call" is translated. **When this version is on the App Store:** set
`APP_SHOWS_CONTRIBUTION = true` in pape-admin `src/lib/event-contribution.ts`.

## Email codes and password reset (1.4.0)

Supabase sends auth email through Resend SMTP (`noreply@papemosque.ca`). The member types a 6-digit code (`{{ .Token }}`)
into the app, so nothing depends on a link opening the app. Code: `lib/core/email_auth.dart` (`EmailAuth.instance`,
replaceable in tests), `confirm_email_screen.dart`, `reset_password_screen.dart`, `widgets/email_code.dart`; tests
`test/auth/email_auth_test.dart`. Templates, dashboard settings and rollout order: `docs/email-templates/README.md`.

- Sign-up with no session opens "E-postanızı onaylayın" (`verifyOTP` signup signs in). A sign-in refused with
  `email_not_confirmed` sends a new code and opens the same screen. "Kodu tekrar gönder" waits 60 s, Supabase's interval.
- With "Confirm email" on, Supabase answers a sign-up for a registered address like a success, with no identities and no
  email. The app says the address has an account and offers sign-in and "Şifremi unuttum". Before 1.4.0 the app already
  said "email taken", so this reveals nothing new.
- "Şifremi unuttum": email, then code (`verifyOTP` recovery signs in), then new password (`updateUser`). The code step
  reads the same for any address; only a rate limit or a network failure shows (`resetRequestError`).
- Every request passes `kAuthEmailRedirect` (`https://papemosque.ca/hesap/onaylandi`). The Reset password template
  shows the code when `.RedirectTo` equals it and the panel's link otherwise, so that URL must be in Supabase's Redirect URLs.

## Keyboard (since 1.2.1)

The keyboard always has a way out (TestFlight 1.2.0: number, phone and multi-line fields had none). Code:
`lib/ui/components/app_text_input.dart`; tests `test/widget/keyboard_test.dart` and the iPhone SE group in
`test/registration/registration_screen_test.dart`.

- Every text field is an `AppTextInput` (`AppField` and `BoxInput` use it; a test fails on a raw `TextField`). A tap
  outside closes the keyboard (Flutter only does this on desktop/web) without eating the tap. One-line fields
  say Next (moves to the next field on the screen, skipping read-only ones) or, with `last: true`, Done (runs
  `onSubmit`: sign in, create account, save name; delete-account and the registration form only close).
- `KeyboardAccessoryHost` (MaterialApp.builder) shows "Bitti / Done / Terminé" with up/down arrows on top of the iOS
  keyboard for number, phone and multi-line fields, and adds its 44 pt to `viewInsets` so scaffolds and sheets clear it.
- Scroll views holding fields set `keyboardDismissBehavior: onDrag` (a test checks every feature file).
- A submit button that must stay visible while typing lives in the body, not `bottomNavigationBar` (the keyboard covers
  that slot). The registration form does this and hides its "can't be cancelled" line while the keyboard is up: on an
  iPhone SE that leaves about 150 pt of form between the nav bar and Send.

## Prayer reminders (back since 1.3.0; budget and notice since 1.3.1; athan only since 1.4.0)

Owner's hard rule: a prayer notification must NEVER fire at a wrong time. If real data runs out, reminders stop; no
estimates, no filling, no carrying a day forward (pape-admin `docs/prayer-range-migrations.md`). `prayer_cache` holds a
rolling ~30-day window, one validated row per Toronto date. Code: `lib/core/reminder_sync.dart`, `prayer_days.dart`,
`prayer_refresh.dart`; tests `test/reminders/`, `test/widget/prayer_widget_data_test.dart`. Decided 2026-10-19.

- `scheduleDays` uses a day only if it has its own row whose `gregorianDate` is that date; nothing is ever filled. The
  reminders and the widget share it. Widget: yesterday + 14 days; after the last row it shows "open the app".
- Reminders fill iOS's 64 pending slots (1.3.1, decided with the owner): 63 for reminders (`reminderBudget`), 1 for the
  notice, `otherLocalNotifications = 0` (event/announcement pushes are remote; count any new local notification there).
  Whole days only, in date order from today, until the next day doesn't fit or the rows run out: 12 days with all five
  prayers, 21 with three.
- The notice (`buildNotice`, id 9999, payload `open_prayer` → Prayer): "your reminders stop tomorrow, open the app" at
  10:00 Toronto on the last scheduled day; if that has passed, the middle of the next prayer gap still ahead, never in
  21:30–08:00, else none. Rebuilt with every sync, so a regular user never sees it; none when reminders are off.
- Every reminder fires at the athan; the owner removed "5 minutes before the iqamah" in 1.4.0. `loadSettings` deletes the old
  `prayer_reminders_timing` key, and the launch's sync replaces what was pending. Offline, or until the updated app first
  runs, the old iqamah-time reminders stay pending; the next successful sync replaces them.
- Friday's Dhuhr fires at the Dhuhr athan; its body gives that row's `jumaaPrayerTime` ("Öğle ezanı · Cuma namazı 13:00'te",
  `reminderFridayBody`, `clockInSentence` adds the Turkish suffix). No readable Jumu'ah time: the plain athan text, never an
  invented time. Follows the Dhuhr switch. The notice's gaps still go around Jumu'ah.
- Default: a saved on/off wins; with none, on only if iOS already allows notifications (e.g. after the push pre-prompt).
  The iOS prompt never appears on its own: only `sync(ask: true)` from the reminders sheet asks. The owner rejected a
  "reminders stop" notice on 2026-10-10 and decided the local one above for 1.3.1.
- Rescheduled on launch, resume, pull-to-refresh on Prayer, settings/language changes, and the `prayer_refresh` silent
  push (pape-admin sends it after any change to a row dated today or later, debounced; FCM data
  `{"type":"prayer_refresh"}`, `content-available`). Foreground: `PushPlatform.received`; background:
  `onBackgroundPush`, on the app's own engine, so the widget bridge is there too. It needs a running engine (see "UIScene lifecycle").
  iOS may not deliver it (app swiped away, Low Power Mode, Background App Refresh off); the notice asks the member to open the app
  before the schedule runs out.
  A failed fetch keeps what's scheduled (it came from real rows); an empty answer clears it. A background
  prayer_refresh that rescheduled is recorded locally and shown in Profil → Uygulama hakkında as "Son arka plan
  yenileme" (`BackgroundRefreshLog`), to check delivery on TestFlight.
- No bell on the Prayer hero: next to the Donate pill it cut the mosque line on an iPhone SE. Reminders open from the
  links card under the prayer times ("Namaz bildirimleri"), Profile and Settings.
- Screens name them "Namaz bildirimleri" / "Prayer notifications" / "Notifications de prière" everywhere (`prayerNotifications`:
  rows, sheet title, delete-account list); `prayerReminders` is only the notifications' own wording (notice title, channel)
  (owner, 1.4.0; `test/l10n/prayer_notifications_label_test.dart`).

## Monthly times (since 1.4.0)

`/prayer/monthly` (`monthly_times_screen.dart`), from Prayer's untitled links card under today's times (1.4.0: "Aylık
vakitler" and "Namaz bildirimleri", which opens the reminders sheet; the times card holds only the times): every date from today to the last
`prayer_cache` row, athan over iqamah, Toronto dates. `monthDays` uses `scheduleDays`' rule, so a date without its own valid
row is listed as missing and nothing is filled or listed past the last row; an unreadable time is a dash, never its raw text.
Today is green, Fridays gold with the Jumu'ah time in the date column, which stays in view while the prayers scroll sideways.
Rows: `PrayerRows` (`prayer_month.dart`) keeps the reminders' fetch in memory for 15 minutes, so opening it usually makes no
call; `refreshPrayerSchedules` (pull, `prayer_refresh`) drops them. With reminders off or after 15 minutes it fetches once.

## French (audited 2026-11-02)

Canadian French, `vous`, gender-neutral wording. Terms: prière, adhan, iqama, Fajr/Dhohr/Asr/Maghrib/Icha, "Prière du
vendredi (Joumou'a)", mosquée, don, courriel. Typography: no space before `?`, `!`, `;`; no-break space before `:`; "2e".
`test/l10n/french_strings_test.dart` enforces keys, placeholders and typography; `test/l10n/french_layout_test.dart`
renders every main screen and sheet at 390 pt and fails on an overflow or cut text (`SHOT_DIR=<dir>` also saves PNGs).
Native: permission prompts in `ios/Runner/{fr,tr}.lproj/InfoPlist.strings`; the widget's own texts in `WidgetText`
(`PrayerWidget.swift`). The app name stays "Pape Mosque" on the home screen, as iOS Settings shows it.

## Siri and Shortcuts (since 1.4.0)

iOS 16+, ten App Shortcuts (Apple's limit) in EN/TR/FR. Same hard rule as the reminders: never a wrong or estimated time.
Code: `ios/Runner/Siri/`, `lib/core/siri_data_sync.dart`, `lib/core/siri_bridge.dart`, `lib/core/launch_gate.dart`.

- Data: three versioned JSON documents in the App Group (`siri_prayers`, `siri_events`, `siri_mosque`; shapes in
  `siri_data_sync.dart`), each written separately so one failed fetch can't touch another. Intents read only these, no
  network. Flutter writes every time as an instant and as text with the reminders' code; Swift compares instants and
  repeats the text. Prayers: with the widget sync, same rows. Events: after a successful fetch (launch, resume, pull,
  silent push); refused after 7 days. Mosque: after a content refresh and at launch.
- `INPreferences` needs `com.apple.developer.siri` in `Runner.entitlements` and SiriKit on the App ID: without it iOS throws an
  exception Swift can't catch, and build 26 of 1.4.0 crashed on every question ("Something went wrong"). Not the UIScene
  migration: the Siri launch had a running engine. `test/siri/siri_entitlement_test.dart` keeps the call and the entitlement
  together; `siri-check` signs RunnerTests ad hoc, runs the intents' `perform()` in the app and checks the entitlement.
- Spoken answers and cards follow Siri's language (`INPreferences.siriLanguageCode()`) only when `siriAuthorizationStatus()` is
  `.authorized`; then the language the app shows (`locale` in the widget's `prayer_widget_data`: the in-app choice or iOS's
  per-app language), then the bundle's, then English. Never the device's first. TestFlight 1.4.0 (Turkish Siri, English
  iPhone, app in Turkish, authorization never asked) got an English code from `siriLanguageCode()` and answered in English.
  We don't ask for Siri authorization (no prompt, no `NSSiriUsageDescription`): asking is the owner's call. Each answer
  records how its language was chosen, in every build; Profil → Uygulama hakkında shows it ("Son sesli yanıtın dili",
  e.g. `tr · assistant en-US (notDetermined) · app tr · device en`) only on TestFlight or a debug build, never in the App
  Store release. The App Store ships the TestFlight binary, so `AppDelegate.isTestBuild` reads the receipt
  (`sandboxReceipt`), not a build flag; `showsTestLines` in `reminders_provider.dart`. Option A for 1.4.0 (owner, 2026-11-06). Tests: `SiriLogicTests`, `test/siri/siri_language_test.dart`.
  Events are written in all three. iOS itself picks the titles in the Shortcuts app and Spotlight (`Localizable.strings`), from the
  device's language or the app's language in iOS Settings, not Siri's: Apple documents Siri's language as able to differ. So
  test those with the device in that language; `tool/check_siri_bundle.py` (in `siri-check`) proves the translations shipped. `test/siri/siri_terms_test.dart` keeps Swift's terms and phrases in step with the ARB files.
- Intents are in the Runner target (Apple's rule for App Shortcuts), so a question launches the app in the background, with
  Flutter only if iOS connects a scene (see "UIScene lifecycle"). They read only the App Group, so they answer either way.
  `LaunchGate` keeps a Flutter launch invisible: no launch counted, no pre-prompt, no `register_device`, no reminder reschedule, no
  sync of the panel's content, until the app really comes forward, then all of it once. (The unseen first frame can still
  run the home screen's read-only loads, like prayer times and events; they write nothing.)
  (`test/siri/launch_gate_test.dart` pumps the real `MytApp`). Silent pushes get the same gate and still reschedule through
  `onBackgroundPush`. The pre-prompt also never fires over a shortcut that brought the app forward.
- Directions and Call: Siri confirms, then `HandoffIntent` brings the app forward for a moment to open Maps or `tel:`; a
  background intent can't open another app. iOS adds its own `tel:` alert. Donate opens `showDonateSheet`.
- `AppIntents` is weak-linked (`-weak_framework`) because the app still runs on iOS 15.
- App names: `INAlternativeAppNames` with per-language values in `InfoPlist.strings`, limit three per language. Turkish's
  third is "Pape Camii'nde" so "Pape Camii'nde sıradaki namaz" matches. Apple's docs ask for an Intents extension; an Apple
  engineer wrote (June 2026) that it keeps working for App Shortcuts. If a phone ignores them, that extension is next.
- Prayer parameter: Siri matches the name in the phrase's language (Turkish İmsak, Öğle, İkindi, Akşam, Yatsı). No synonyms like
  "Sabah": that initializer needs iOS 17 and the table is read at build time, so it can't vary by iOS version.
- Turkish sentences say "13:07'de", "16:30'da" (`TurkishTime`: the suffix follows the last number said; on the hour, the
  hour: "16:00'da"); cards keep "13:07". Each time in `siri_prayers` is `{en, tr, fr}` (document version 2): Siri's language can
  differ from the app's, and a document missing a language is refused.
- No Apple names in any intent text: title, description, parameter, phrase, short title, spoken or snippet text, in any language.
  App Store Connect rejects the upload otherwise (ITMS-90626, build 23 of 1.4.0, "cannot contain 'siri'"), and only at upload.
  `test/siri/siri_trademark_test.dart` scans the code's string literals and every `.strings` file for these names.
- Tests: `tool/siri_swift_test.sh` runs the Foundation-only logic in Docker; workflow `siri-check` in `codemagic.yaml`
  compiles everything (the only compile of `AppIntents` and SwiftUI code; this machine has no Xcode) and runs RunnerTests.

## UIScene lifecycle (since 1.4.0)

Apple requires it from Xcode 27: an app built with that SDK without UIScene fails at launch. Flutter's official migration, on
3.38.5: `UIApplicationSceneManifest` in `Info.plist` with the stock `FlutterSceneDelegate` and no `SceneDelegate` of our own.
`AppDelegate` is a `FlutterImplicitEngineDelegate`: plugins and the three channels are registered in
`didInitializeImplicitFlutterEngine`; only the notification delegate is set in `didFinishLaunching`. Launch options are nil
now, and `UIApplication.delegate.window` is nil: never use them (`test/ios/ui_scene_test.dart`).

- The engine starts when the scene loads the storyboard. A launch with no scene runs no Dart. **Decided by the owner on 2026-11-05:**
  if a `prayer_refresh` push on a cold background launch does nothing because of this, accept it and document it here; don't add
  a custom engine or `SceneDelegate`. Reminders then update at the next launch or resume. The 12-day window and the notice cover
  running out; a corrected time reaches a phone like that only when the app next runs. Pushes to a suspended app with a live engine are not affected.
- iOS can drop a suspended app's scene and connect a new one, which starts a new engine, so registration must be repeatable.
- `siri-check`: `tool/check_scene_manifest.py` reads the built `Info.plist`; `tool/check_simulator_launch.sh` launches the app
  on a simulator and looks for the Debug-only "PapeScene" log line, which only the scene's engine can write (in the app's stderr or the
  simulator's log). Only the Runner target's Debug config defines `DEBUG`; without it the line is compiled out and the step fails
  with a working app, as on its first run (0103d81).

## Camimizden Haberler (since 1.4.0)

`lib/core/news/mosque_news.dart` reads `mosque_news` (published only; admins can read drafts), keeps the last good list in
shared_preferences. Named apart from `newsProvider`, which means announcements. Home: `NewsRail` under the emergency banner,
featured first, 188 pt cards so the times stay near; hidden with no news. Community: third segment, shown once something is
published; the segment lives in `communitySegmentProvider` so the rail's "See all" can open it. Detail: `NewsDetailScreen`
(4:5 `PageView`, dots, tap for `NewsViewer`, pinch to zoom). `NewsPhotoFrame`: a crop fills it; `fit: contain` shows the whole
photo over `PosterBackdrop`, and the viewer shows it clean. Push: `news_id` → `/community/news/:id`. Kill switch
`features.news`. With Events and Announcements both off there's no Community tab, so the rail has no "See all".

## Announcement photos on cards (since 1.4.0)

`PosterFrame` (`announcement_photo.dart`), the website's rule: the card keeps its 16:9 frame and the whole image shows
(contain), over a blurred, darkened copy of itself. Within 2% of 16:9 it just fills the frame, so photos look as before. The
detail page keeps the natural size. Event photos (`PhotoBand`) still crop.

## Clock times (since 1.4.0)

English "4:55 PM", Turkish "16:55" (morning "05:43"), French "16 h 55" (no-break spaces; on the hour "16 h"). One function,
`clockText` in `lib/shared/formatters.dart`, behind `prayerClockText` and `eventTime`; the widget and Siri get its text from
Flutter. Display only: instants and scheduling never read it (`test/l10n/clock_format_test.dart`, DST days included).
`french_layout_test.dart` fails on a 12-hour or colon time on any French screen. Free text from the panel isn't converted.

## Android (since 1.4.1, branch `feature/android`)

Google Play, package `ca.papemosque.app`, minSdk 24, targetSdk 36 (Flutter 3.38's), version and build number shared with iOS.
Android-only strings are one block at the end of each ARB file, every key prefixed `android` (keeps merges with other branches
small). `flutter test` runs as Android by default: a test of iOS behaviour pins `TargetPlatform.iOS`. Code: `lib/core/android/`.

- Push: `AndroidPushPlatform` (`push_platform.dart`). Firebase Android app + `android/app/google-services.json` (committed, like
  iOS's plist; the Gradle plugin is applied only when the file exists). `register_device` sends `platform: android`. Android 13+'s
  permission is shared with the reminders (`AndroidNotifications`); Android never says "not asked", so the app remembers asking.
  Android shows nothing for a push while the app is open, so `NotificationService.showPush` does, in the push's channel; taps on
  those (also from a closed app, `launchPushData`) route like any push. Channels, created by the app in its language: `events`,
  `announcements` (also news), `general` (broadcasts, tests, and the manifest's Firebase default), `prayer_reminders`. The sender
  should name them (`android.notification.channel_id`, pape-admin). Small icon `@drawable/ic_stat_notify` (crescent and star,
  `tool/gen_android_notification_icon.py`). The background handler runs in its own isolate on Android: `initBackgroundIsolate`
  sets up time zones, a read-only Supabase client (no session, no token refresh: it must never rotate the member's refresh token)
  and the plugin. No Android backup (`allowBackup=false`): the Keystore keys don't travel, so a restored secure storage couldn't be read.
- Prayer reminders: `SCHEDULE_EXACT_ALARM` on every version (owner, never `USE_EXACT_ALARM`: Play keeps it for alarm clocks and
  calendars). Asked only from the reminders sheet, after `ExactAlarmSheet` explains it. Refused: nothing is scheduled at all, never
  an inexact (late) reminder; the plugin itself throws rather than fall back. `notificationsAllowed()` needs both permissions.
  Default sound only (no athan, no sound choice; the sheet hides it). No saved choice = off on Android (otherwise 12 and 13 would
  start them alone, 14+ not). The manifest's `ScheduledNotificationReceiver` and `ScheduledNotificationBootReceiver` show them and
  put them back after a reboot or update (a missing receiver is silent: `test/android/android_manifest_test.dart`). Time-zone or
  clock changes need nothing: each alarm is an absolute instant on Toronto's clock. `cancelAll()` on Android clears only what's
  pending (clearing delivered ones would empty the tray of pushes).
- Home-screen widget (1.4.1): `SmallPrayerWidget` (next prayer, countdown, athan, iqamah) and `MediumPrayerWidget` (also the
  day's times, the current row green), `android/app/src/main/kotlin/ca/papemosque/app/widget/`. Same document as iOS
  (`buildPrayerWidgetData`, key `prayer_widget_data`), written by `PrayerWidgetSync` through `home_widget` (0.10.0; SharedPreferences,
  works from the background push isolate), which then redraws both providers. `PrayerWidgetModel` is Swift's `PrayerEntry.make`
  (JVM tests: `./gradlew :app:testDebugUnitTest`); past the last stored prayer, or with no data, "open the app" (`WidgetText`, same
  sentences as iOS, `test/android/android_widget_test.dart`). Android widgets have no timeline: the provider sets an alarm for the
  next stored time (Sunrise too) and redraws then, plus on boot, update, clock/zone/locale change and the exact-alarm permission
  changing; `updatePeriodMillis` 30 min is only a safety net. The countdown (a `Chronometer`) shows only with exact alarms allowed:
  the redraw at the athan stops it, and a late inexact redraw would show a negative count. Without them: athan and iqamah, no
  countdown. A tap opens `papemosque:///prayer` with an explicit intent (`flutter_deeplinking_enabled`, no intent-filter, so no
  other app can open the scheme). Picker texts: `res/values{,-tr,-fr}/widget_strings.xml`. No lock-screen widgets on Android.
- Look (1.4.1): icon option A (owner, 2026-12-02): the App Store artwork fills the 72 dp a launcher shows; adaptive foreground,
  themed monochrome layer, legacy icons and the Play listing icon (`android/play/icon-512.png`) all come from
  `tool/gen_android_icons.py`. Splash on the app's ground (`launch_ground`, light/dark): Android 12+ shows the launcher icon,
  7-11 the iOS launch tile. Edge-to-edge on every version (`main.dart`); `statusBarOver()` gives transparent bars with no scrim,
  icons following the background (never Flutter's stock light/dark styles: they paint a black navigation bar;
  `test/android/android_ui_test.dart`). Predictive back on (`enableOnBackInvokedCallback`); in-app pops keep the iOS-style slide
  (`AppPageTransitionsBuilder`, the owner's "same push on every device"); Flutter's predictive builder would replace it with a
  Material fade. Pull-to-refresh: `RefreshIndicator` on Android, the iOS control on iOS (`RefreshableList`).
- Release (1.4.1): `docs/ANDROID_RELEASE.md`. Codemagic workflow `android-release` (YAML mode, started by hand, asks for the
  build number: one sequence with iOS, above TestFlight's and Play's latest) runs analyze, tests and the JVM tests and keeps a
  signed `.aab` + `mapping.txt` as artifacts; it publishes nothing, the upload to Play Console is manual. Upload key: Codemagic
  `android_signing` `pape_upload_key` (CM_KEYSTORE_*), or a local `android/key.properties`; never in the repo. Play App Signing
  holds the app signing key. `proguard-rules.pro` keeps flutter_local_notifications' models: saved reminders are Gson JSON read
  back after a reboot or update (`test/android/android_release_test.dart`).
- Emulator screenshots without network: `tool/android_screens/main.dart` (sample data, real screens; `--es route
  /prayer|/sheet|/registration`). Debug builds also have `WidgetPreviewActivity` for the widgets.

## App Store screenshots (branch `screenshots`)

6.9" (1320×2868), en + tr + fr, made on Codemagic's macOS machines by the yaml-configured Codemagic app (workflow
`screenshots` in `codemagic.yaml`, started by hand from this branch; switch the app back to the Workflow Editor
afterwards). It builds `screenshots/main.dart` for the simulator (no signing) and `screenshots/take.sh` launches it once
per raw shot on an iPhone 16 Pro Max with a 9:41 status bar. The entry point runs the real app through `startApp()`
(`lib/main.dart`) on live data, signed out, and never writes to the database (no `register_device`, no
`record_event_view`). Raw PNGs are build artifacts; a missing screen (no "Gençlik Buluşması" event, no published mosque
news with at least 2 photos, no donation funds) fails the run instead of showing something else.

`screenshots/compose.py` turns the raw shots into the ten App Store slides (1.4.0 order: Diyanet, athan notifications,
widgets, iqamah/Jumu'ah, monthly, news, community + event, donate, marriage/funeral, languages + dark). The design is the
1.0.x set's, measured from its PNGs; Inter stands in for SF Pro; the widget slide is drawn, not captured. Images never go
into git.

## Google Play screenshots (branch `screenshots-android`)

Phone, 1080×1920 (9:16), en + tr + fr, workflow `screenshots-android` (linux_x2, x86_64 Android 14 emulator with KVM; mac_mini_m2 fails with HVF HV_UNSUPPORTED, started by hand
in YAML mode; steps in `docs/ANDROID_RELEASE.md` §7). Same entry point and handshake as the App Store set (`screenshots/main.dart`;
on Android the files are in `code_cache`, through `run-as`). `screenshots/take_android.sh` writes the AVD by hand (exactly
1080×2400, 420 dpi: a current phone's 9:20; 1080×1920 looked like a 2017 phone), uses gesture navigation and SystemUI demo
mode, and fails on any other size. The slides stay 1080×1920 (9:16, what Play wants); the tall phone is cut off by their bottom edge. Slide 03 is the
real widget: the debug-only `WidgetPinActivity` pins both widgets (before exact alarms are allowed, or the ticking countdown
keeps uiautomator from reading the launcher's sheet), the script taps "Add to home screen" and photographs the launcher's second
page, where the Pixel launcher puts them. The entry point saves the shot's language with `LocaleStore`, which the widget reads.
`screenshots/compose_android.py` reuses compose.py's captions and helpers, with an Android frame (no notch or island); slide 03's
subtitle differs because Android has no lock-screen widgets. Output RGB, no alpha, ≤ 8 MB (checked). Images never go into git.

## Release checklist

Full guide: `docs/RELEASE.md`.

1. `dart run tool/gen_content_defaults.dart` (refreshes `assets/content_defaults.json` from the live bundle;
   the banner is never bundled). Commit the result if it changed.
2. Bump `version:` in `pubspec.yaml`. `flutter analyze` and `flutter test` clean.
3. Codemagic build → TestFlight.
4. Once it ships: set `latest_build` in the panel (İçerik ve Ayarlar → Uygulama ayarları).
