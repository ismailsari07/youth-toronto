# Ramadan timetable (imsakiye): plan

Status: **plan, waiting for the owner's approval** (2027-01-02). Touches four repos: pape-admin (database, panel), pape-api,
the website and this app. Goal: once it's built, every later Ramadan appears in the app and on the website without an app update.

## What we have

- `prayer_cache` holds one checked row per Toronto date, about 30 days ahead. Each row has the Hijri date, so a row in month 9 is a
  Ramadan day. Imsak is that row's Fajr and iftar is its Maghrib.
- The app, the website, the widget, Siri and the reminders already read those rows, with the panel's iqamah changes merged in.
- The app asks for up to 90 days, so rows further ahead need no change in how it reads.
- **Missing:** the whole month before Ramadan starts (the 30-day window completes it only around day one), a screen that shows it, and
  a place for tarawih. pape-api can read Diyanet's Ramadan table, but the call is off: its quota is 300 a year and was used up in 2026.

## The plan

1. **Times.** Once the 30-day window reaches the first day of Ramadan, fetch Diyanet's Ramadan table and store its days in `prayer_cache`
   through `ingest_prayer_days`, with the same checks. No second table, so a corrected time changes everywhere at once. The daily
   Monthly fetch keeps replacing days as they come into its window. Nothing is estimated: a day without a valid row stays missing.
   - pape-api: an endpoint for the Ramadan table, built with `buildDayPayloads`. To check first: that its rows carry every field that needs.
   - pape-admin: allow `ramadan` in `prayer_api_calls`, with a cap in `prayer_api_reserve`.
   - website refresh route: call it only when the month is incomplete in `prayer_cache`.
2. **Panel.** A "Ramazan" page: which days are stored and which are missing, a show/hide switch, tarawih time and a note in TR/EN/FR.
   Saved as a new `ramadan` section of `app_content`, which the app and the website already read in one call. Iqamah times for Ramadan
   keep using the existing overrides in Vakitler.
3. **App.** A "Ramazan imsakiyesi" screen (day, date, imsak, sunrise, Dhuhr, Asr, iftar, Isha; today highlighted) and an entry on Prayer.
   It appears by itself when the month is in the data and goes away after the last day. The switch hides it at any time.
4. **Website.** The same timetable on the prayer times page, with a print view for the mosque's wall.

## Dates

The app showed 23 Rajab 1448 on 1 January 2027 and 1 Sha'ban on 9 January, so Ramadan starts around 7–8 February. Diyanet's own table
decides the day. The app part has to be on the App Store before then. Ramadan ends before the clocks change on 14 March.

## For the owner to decide

- D1. Tarawih: one time for the whole month, or "after Isha"? Proposed: a text the panel can change, the same for every day.
- D2. When it appears: as soon as the whole month is stored (about a month ahead), or later? Proposed: as soon as it's stored.
- D3. App version: in 1.5.0, or a later one? Proposed: 1.5.0, which isn't published yet.
