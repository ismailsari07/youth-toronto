# Sign in with Google (iOS and Android, since 1.4.1)

Native on both platforms, through `signInWithIdToken` with a fresh nonce: Google's sheet on iOS, Android's Credential
Manager sheet on Android. Never a web redirect. Apple stays on iOS (first, App Review 4.8) and is hidden on Android.
Code: `lib/core/auth_service.dart` (`signInWithGoogle`), `lib/core/social_auth.dart` (client IDs, platform rules),
`lib/features/profile/widgets/social_sign_in_buttons.dart`. Tests: `test/auth/social_buttons_test.dart`,
`test/auth/google_config_test.dart`.

The button shows only when `kGoogleSignInEnabled` is true **and** the platform's client IDs are in `social_auth.dart`.

## Google Cloud (project `pape-mosquee`, the same project as Firebase)

1. **Google Auth Platform → Branding** (the OAuth consent screen): app name "Pape Mosque", user support email, developer
   contact email, authorized domain `papemosque.ca`, home page `https://papemosque.ca`, privacy policy
   `https://papemosque.ca/privacy`. No logo (a logo needs Google's brand verification).
2. **Audience**: External, then **Publish app** (status "In production"). In "Testing" only listed test users can sign in.
3. **Data Access**: only `openid`, `.../auth/userinfo.email`, `.../auth/userinfo.profile` (non-sensitive: no verification).
4. **Clients → Create client → Web application**, name "Supabase". Authorized redirect URI
   `https://onczqxxdvmmmdcuhmyio.supabase.co/auth/v1/callback`. Keep its **client ID** and **client secret**.
   This is the server client: Android's ID tokens are issued to it.
5. **Clients → Create client → iOS**, name "Pape Mosque iOS", bundle ID `ca.papemosque.app` (+ App Store ID and Team ID).
   Keep its **client ID**; the "iOS URL scheme" it shows is that ID reversed.
6. **Android clients**: one per signing key, package `ca.papemosque.app`. Easiest from the Firebase console (Project
   settings → Your apps → the Android app → **Add fingerprint**): Firebase then creates the Android OAuth clients in this
   project. Add the SHA-1 of
   - the **app signing key** (Play Console → Test and release → Setup → App signing): what every build installed from
     Google Play is signed with, internal testing included;
   - the **upload key** (`keytool -list -v -keystore pape-upload.jks -alias upload`, or the last step of Codemagic's
     `android-release` log), for release builds signed locally with it;
   - a debug key only to test `flutter run` builds on a phone (`./gradlew signingReport` on that machine).
   Where to find each, step by step: `docs/ANDROID_RELEASE.md` §6.
   Without the right SHA-1 the sheet fails with a configuration error (the app logs `Google sign-in: providerConfigurationError`
   or `clientConfigurationError`, never the account).

## Supabase (project `onczqxxdvmmmdcuhmyio`)

1. **Authentication → Sign In / Providers → Google**: Enable.
   - **Client IDs**: `<web client ID>,<iOS client ID>` (comma-separated, web first).
   - **Client Secret**: the web client's secret.
   - **Skip nonce checks**: OFF.
   - Save.
2. **Authentication → Sign In / Providers → Email → Confirm email**: ON (it is since 1.4.0; check). Supabase links a Google
   sign-in to an existing account with the same verified email; with unconfirmed sign-ups someone could have registered
   that address first (pape-admin CLAUDE.md §5).
3. Nothing in URL Configuration: the native flow uses no redirect.

## In the app (done 2026-12-02)

- `kGoogleWebClientId` and `kGoogleIosClientId` in `lib/core/social_auth.dart`.
- iOS: the reversed iOS client ID as a URL scheme in `ios/Runner/Info.plist` (`CFBundleURLTypes`);
  `test/auth/google_config_test.dart` fails without it. The IDs are passed from Dart, so `GIDClientID` /
  `GIDServerClientID` aren't needed.

## Behaviour

- Google gives the name in the token; `handle_new_user()` stores it (no "İsim ekle" step, unlike Apple).
- Sign-out also signs out of Google (the next sign-in shows the account picker); deleting the account disconnects it.
- An Apple-made account on Android: no Apple button. "Şifremi unuttum" with the account's email sets a password for
  Android (for a Hide My Email address the code arrives only if `noreply@papemosque.ca` is registered with Apple's
  private email relay). Deleting it needs Apple's confirmation, which only an iPhone can give: the app says so
  (`androidErrorDeleteAppleAccount`).
