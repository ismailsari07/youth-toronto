# Android release (Google Play, since 1.4.1)

The Android app is built on Codemagic (`android-release` in `codemagic.yaml`) as a signed `.aab`, and uploaded to Play
Console **by hand**. Nothing is published automatically. Play Console and Codemagic rename menus now and then, so treat
the paths below as a guide.

Two keys are involved:

| Key | Who has it | Signs | If lost |
|---|---|---|---|
| **Upload key** (`pape-upload.jks`) | You, Codemagic | Every `.aab` you upload | Play Console can reset it (Setup → App signing → Request upload key reset); takes a few days, the app keeps working |
| **App signing key** | Google only (Play App Signing) | What phones install from Google Play | Can't be lost: Google keeps it |

The upload key and its password never go into the repository, a chat, an email or a code session.

## 1. Create the upload keystore (on your own computer)

You need `keytool`, which comes with Java. Android Studio has one:

- macOS: `/Applications/Android Studio.app/Contents/jbr/Contents/Home/bin/keytool`
- Windows: `C:\Program Files\Android\Android Studio\jbr\bin\keytool.exe`
- Or any JDK 17+: `keytool`

1. Make a password in your password manager first: 24+ random characters, letters and digits only (some tools choke on
   symbols). Name the entry "Pape Mosque, Android upload key".
2. Open a terminal in a folder **outside** the project (for example your Documents), and run:

   ```bash
   keytool -genkeypair -v -keystore pape-upload.jks -storetype PKCS12 -keyalg RSA -keysize 2048 -validity 10000 -alias upload -dname "CN=Pape Mosque, O=Canadian Turkish Islamic Trust, L=Toronto, ST=ON, C=CA"
   ```

3. It asks for the keystore password twice: paste the one from step 1. PKCS12 uses the same password for the key, so
   there is one password. (If it asks for a separate key password, press Enter to reuse it.)
4. Check it, and note the SHA-1 (not secret; you'll need it in section 6):

   ```bash
   keytool -list -v -keystore pape-upload.jks -alias upload
   ```

   It shows `Alias name: upload`, `Valid until:` about 27 years ahead, and `SHA1: AA:BB:…`.

### Without Java: the `generate-upload-key` workflow (one-off)

If you can't install Java, Codemagic's machine runs the same `keytool` command (same type, size, validity, alias and name).

1. Generate the password in the password manager (24+ letters and digits) and save the entry first.
2. Switch the Codemagic app to **YAML configuration**, **Start new build**, branch `feature/android`, workflow
   **Generate the Play upload key**. Paste the password into **keystore_password** and start.
3. The log shows "Password accepted (N characters)", then the alias, owner, validity and the `SHA1:` and `SHA256:`
   lines. It never prints the password: the scripts read it from an environment variable only.
4. Download the artifact `pape-upload.jks` from the build page.
5. Run it **once**. Each run makes a new, different key, and Play only accepts the one you enrol (a second key would
   need an upload key reset).
6. Switch the Codemagic app back to Workflow Editor.

Codemagic keeps build inputs and artifacts with the build. So until you delete them, anyone on the Codemagic team can
open that build and see the password you typed and download the keystore. After step 4, delete the build or its
artifact if Codemagic offers that, and keep the team to people who may hold the key. Section 3 then stores the key as
an encrypted code signing identity, where it isn't shown again.

## 2. Back it up in two places

Back up three things together: the file `pape-upload.jks`, the password, and the alias `upload`.

1. **Password manager** (the mosque's, e.g. 1Password or Bitwarden): the entry from step 1, with `pape-upload.jks`
   attached as a file and a note "alias: upload, PKCS12, created 2026-12, for ca.papemosque.app".
2. **Offline**: an encrypted USB stick (BitLocker on Windows, an encrypted APFS volume on macOS) kept at the mosque,
   holding `pape-upload.jks` and a text file with the alias, **without** the password. The password stays in the
   password manager only, so a lost stick alone is useless.

Then check the backup: open the attached file from the password manager on another computer and run the
`keytool -list` command above with that password. Don't keep loose copies in Downloads, email, Google Drive or Dropbox
without encryption, and never put the file inside the project folder (`.gitignore` excludes `*.jks` and `key.properties`,
but don't rely on it).

## 3. Add it to Codemagic

1. Codemagic → **Teams** → your team → **codemagic.yaml settings** → **Code signing identities** → **Android
   keystores** → **Upload keystore**.
2. File: `pape-upload.jks`. Keystore password: the password. Key alias: `upload`. Key password: the same password.
3. **Reference name: `pape_upload_key`** (the workflow asks for exactly this name).
4. Save. Codemagic stores it encrypted and gives it to builds only as `CM_KEYSTORE_PATH`, `CM_KEYSTORE_PASSWORD`,
   `CM_KEY_ALIAS` and `CM_KEY_PASSWORD`; `android/app/build.gradle.kts` reads those. The build log never prints them.

A local release build (optional, on your computer) reads `android/key.properties` instead:

```properties
storeFile=/absolute/path/to/pape-upload.jks
storePassword=…
keyAlias=upload
keyPassword=…
```

Without a key, release builds fall back to the debug key; Play refuses those, and the workflow stops before building.

## 4. Build the .aab on Codemagic

There is one Codemagic app, so this is the same switch as `siri-check` (RELEASE.md §4):

1. Switch the Codemagic app to **YAML configuration**.
2. **Start new build** → branch (`feature/android` now, `main` once merged) → workflow **Android release**.
3. It asks for **build_number**. One sequence with iOS, always increasing: take the latest build number in App Store
   Connect → TestFlight, add 1, and make sure it's higher than every build already in Play Console (Test and release →
   App bundle explorer). The next iOS build may get the same number; that's fine, the stores are separate.
4. The build runs `flutter analyze`, `flutter test`, builds the bundle, runs the widget's JVM tests
   (`./gradlew :app:testDebugUnitTest`) and checks the bundle isn't signed with the debug key. The last step prints the
   upload certificate's owner and SHA-1.
5. Download the artifacts: `app-release.aab` (to upload) and `mapping.txt` (keep it with the release; Play can take it
   to make crash reports readable).
6. Switch the Codemagic app back to **Workflow Editor** and check the iOS settings are intact.

The version name is `pubspec.yaml`'s part before the `+`, as on iOS.

## 5. First upload to Play Console (manual, internal testing)

The account is an organization account, so the "12 testers for 14 days" rule for new personal accounts doesn't apply.

1. Play Console → **Create app**: name "Pape Mosque", default language, **App**, **Free**, accept the declarations.
2. **Test and release → Testing → Internal testing → Testers**: create an email list (Google accounts of the testers,
   up to 100), save. Copy the **opt-in link**.
3. **Internal testing → Create new release**.
4. **App signing**: the first release asks how the app is signed. Choose **Use a Google-generated key** (Play App
   Signing, the default). Google then holds the app signing key, and your `pape-upload.jks` becomes the upload key.
   Don't upload or export a key of your own.
5. Drag `app-release.aab` into **App bundles**. Play reads the package (`ca.papemosque.app`), version name and code.
   From then on this package name is fixed for good.
6. Release name: Play fills it in (e.g. `27 (1.4.1)`). Release notes in Turkish, English and French.
7. **Next** → read the warnings (a "no deobfuscation file" warning is fine; you can upload `mapping.txt` in App bundle
   explorer) → **Save** → **Start rollout to Internal testing**.
8. If Play won't roll out, the Dashboard's "Set up your app" lists what's missing: privacy policy URL, app access (a
   test account for the reviewers, because some screens need sign-in), ads (none), content rating, target audience,
   data safety, and the account-deletion URL (the website's page from the pape-admin/website list).
9. Testers open the opt-in link on their Android phone, accept, then install from Google Play. Internal testing builds
   are available within minutes and get no full review.

Later uploads: steps 3, 5–7, with a new build number each time.

## 6. The two SHA-1 fingerprints for Google sign-in

Google sign-in on Android works only for builds signed with a key whose SHA-1 is registered (docs/google-sign-in.md
step 6). Both are public fingerprints, not secrets.

1. **App signing key** (Google's; what every phone that installs from Google Play gets, internal testing included):
   Play Console → the app → **Test and release → Setup → App signing** (older menus: Setup → App integrity → App
   signing) → **App signing key certificate** → **SHA-1 certificate fingerprint**. It appears after step 5.4.
2. **Upload key** (yours): on the same page under **Upload key certificate**, or in the Codemagic log (last step,
   `SHA1:`), or from `keytool -list -v -keystore pape-upload.jks -alias upload`.

Add both in Firebase: **Firebase console → project "Pape Mosque" → ⚙ Project settings → General → Your apps → the
Android app `ca.papemosque.app` → Add fingerprint** → paste the SHA-1 → **Save**; repeat for the second. Firebase creates
the Android OAuth clients in Google Cloud project `pape-mosquee` (APIs & Services → Credentials shows them as "Android
client (auto created by Google Service)"). The app passes the Web client ID itself, so a new `google-services.json` isn't
needed for sign-in; if you download one anyway, it can be committed.

Then test on a phone that installed the internal testing build: Profile → Sign in → Google. A configuration error means
the app signing key's SHA-1 is missing or wrong.

## 7. Google Play screenshots (branch `screenshots-android`)

The phone set for the store listing: ten slides per language (en, tr, fr), 1080×1920 PNG (9:16), 24-bit with no
alpha, each under 8 MB. Same captions and design as the App Store set (`screenshots` branch, docs/RELEASE.md §7),
with an Android phone frame and the real home-screen widget on slide 03. Nothing is signed with the upload key and
nothing is uploaded.

1. Switch the Codemagic app to **YAML configuration**.
2. **Start new build**: branch `screenshots-android`, workflow **Google Play screenshots (phone 1080×1920, en + tr + fr)**.
   No inputs. Expect 30–60 minutes: debug build, an x86_64 Android 14 emulator on Codemagic Linux (KVM; the Macs can't run one) (Pixel 7 shape, 1080×2400, 420 dpi), 12 raw
   shots × 3 languages, then the slides.
3. Download the artifacts: `screenshots/out-android/{en,tr,fr}/01.png … 10.png` are the slides for Play Console;
   `screenshots/out-android-raw/` holds the raw shots. A failed run also leaves `build/emulator.log` and
   `build/failure.png` (what the emulator showed when it stopped), with its view tree in `build/failure-*.{xml,txt}`.
4. Switch the Codemagic app back to **Workflow Editor** and check the iOS settings are intact.
5. Play Console → **Grow users → Store presence → Main store listing** (and each translation) → **Phone screenshots**:
   upload 01–10 of that language in order.

The run uses live data, read-only, and fails instead of showing a stand-in when one of these is missing: an upcoming
event titled "Gençlik Buluşması", a published mosque news item with at least 2 photos, donation funds, and prayer times
(a run never photographs the loading skeleton). Fix the data in the panel and run it again.

How it works: `screenshots/take_android.sh` writes the AVD itself (so the screen is exactly 1080×2400, 9:20 like a current phone; the slides stay 9:16, the
phone in them is cut off by the bottom edge), boots it
headless, sets gesture navigation and demo mode (09:41, full battery, Wi-Fi, no notifications), grants the
notification and exact-alarm permissions, and launches `screenshots/main.dart` once per shot with the same
`shot_request`/`shot_ready` handshake as iOS (in the app's `code_cache`, via `adb shell run-as`). The entry point also saves
the shot's language as the member's choice, because the widget reads that one. For the widget it pins both widgets with the
debug-only `WidgetPinActivity` and taps "Add to home screen" on the Pixel launcher's sheet (found with uiautomator), before
exact alarms are allowed: with them the countdown ticks every second, and uiautomator then never sees an idle screen. The
launcher puts the widgets on its second home page, so the shot swipes there and checks, in `dumpsys activity top`'s view
tree, that both show prayer times. The `times` shot needs the whole links card above the tab bar, as on iOS. `screenshots/compose_android.py` makes the slides.
Locally (Linux with KVM, or a Mac): `flutter build apk --debug -t screenshots/main.dart`, then
`ANDROID_SDK_ROOT=<sdk> bash screenshots/take_android.sh` (`LANGS`, `SHOTS`, `RAM` to narrow it down), then the compose
command from `codemagic.yaml`.

## Checklist

- [ ] `pape-upload.jks` created outside the project; `keytool -list` shows alias `upload`
- [ ] Backed up in the password manager (file + password) and on an encrypted USB stick (file, no password); restore checked
- [ ] Keystore in Codemagic as `pape_upload_key`
- [ ] Version name bumped in `pubspec.yaml`; build number chosen above TestFlight's and Play's latest
- [ ] `android-release` green; `.aab` and `mapping.txt` downloaded; Codemagic back on Workflow Editor
- [ ] Internal testing release rolled out with Play App Signing (Google-generated key)
- [ ] Both SHA-1s added in Firebase; Google sign-in works on the internal testing build
- [ ] Phone screenshots regenerated (`screenshots-android`) if the UI changed, uploaded per language
