# Open work (2027-01-02)

Written when the work moved to the "Pape Tech Stack" project. Branch: `claude/awesome-ritchie-9h6qux`, not merged into `main`.

## App 1.5.0

- [ ] The owner's phone test of 1.5.0 (39), native UI stage 4: `docs/NATIVE-UI.md`, Acceptance. First the back button (flicker, back swipe),
      then switches, the Community segments, both date pickers, VoiceOver. VoiceOver and smoothness of the tab bar are unconfirmed too.
- [ ] **Links** (Profile → Mosque & contact, last section) must be easier to find. Proposed, not approved: social buttons on Profile's
      first screen and under the map, addresses from the panel as today. First confirm that this section is what the owner meant, not the
      card under the prayer times (monthly times, notifications).
- [ ] A TestFlight build with "Monthly prayer times" and without "Athan · Iqamah" beside "Today at the mosque" (b2678d4, tests passed, not
      on TestFlight yet). Was to go out with Links.
- [ ] **Two things are called 1.5.0:** this branch, and `feature/marriage-e2ee` (the encrypted marriage application, 9 commits this branch
      doesn't have, last one 2026-11-19, `version: 1.5.0+1`). The owner decides which ships as 1.5.0.
- [ ] App Store release of 1.5.0: only when the owner says "yayınla". Steps: `docs/RELEASE.md`.

## Ramadan timetable

- [ ] Plan in `docs/RAMADAN.md`, **not approved yet**. Decisions D1 (tarawih), D2 (when it appears) and D3 (version) are open.
      Ramadan starts around 7–8 February 2027, and the app screen must be on the App Store before then.

## Check, then do

- [ ] Panel constants still `false` in pape-admin: `APP_READS_CONTENT`, `APP_SHOWS_CONTRIBUTION`, `APP_SHOWS_FUND_TRANSLATIONS`,
      `APP_SHOWS_NEWS`. Set them to `true` if 1.4.0 is on the App Store (`docs/RELEASE.md` §8). App Store Connect had closed the 1.4.0
      train by 2026-12-31, which suggests that it is; confirm in App Store Connect.
- [ ] Same condition: `latest_build` and `links.app_store` in the panel, "Confirm email" in Supabase.
- [ ] pape-admin CLAUDE.md §1 still says Flutter 3.38.5 and "App Store release pending" for the app.

## Other open work, from pape-admin CLAUDE.md (§8, §9); not re-checked

- [ ] Email announcements: the website's unsubscribe pages, the Vercel firewall exemption, then opening the bulk lock. On 2027-01-02 the
      website's `main` still had only the old `/api/unsubscribe`.
- [ ] Marriage E2EE phases 1 and 2 (form, vault) are marked "awaiting approval".
- [ ] Sending address and domain in Apple's Sign in with Apple for Email Communication.
- [ ] Google sign-in, titles per language for events and announcements: postponed.
