# Native iOS components

Approved by the owner on 2026-12-31. One stage at a time: each gets its own TestFlight round, and the next starts only after the owner accepts it.

**Rule:** iOS draws the component. No imitation, shader, `BackdropFilter` or glass painted by Flutter. What can't be done exactly is said, not faked.

## Status

| Stage | What | Status |
|---|---|---|
| 0 | Flutter 3.50.4 and Xcode 27.2, no UI change | Accepted on 2026-12-31 (1.5.0 on TestFlight) |
| 1 | One menu: the Appearance row (Profile and Settings) | Accepted by the owner on 2027-01-01 (1.5.0 on TestFlight) |
| 2 | Sheets, and the Language and form-choice menus | Accepted by the owner on 2027-01-01 (1.5.0 (37) on TestFlight) |
| 3 | Tab bar | Liked by the owner on 2027-01-01 (1.5.0 (38) on TestFlight); VoiceOver and smoothness not confirmed yet |
| 4 | Date picker, switch, segmented control, back button | On TestFlight since 2027-01-01 (1.5.0 (39)); waiting for the owner's phone test |
| - | Dynamic Island | Dropped |

## Decisions

- **Our own code, no package.** `cupertino_native_better` 2.26.2 draws menus and the tab bar with Flutter on iOS 15–25, which breaks the rule, and brings about 53,000 lines plus SVGKit.
- **Bridge:** a `MethodChannel`, like the app's other ones. Dart sends translated texts and ids; Swift returns the chosen id or an event. Riverpod keeps the state. Registration runs in `didInitializeImplicitFlutterEngine` and must be repeatable.
- **Menus:** `UIButton` + `UIMenu` in a `UiKitView`. Appearance, language and the registration form's long single choice become menus on iOS. Donate stays a sheet (decided in 1.0.7).
- **Sheets:** `UISheetPresentationController` with SwiftUI content. Flutter content would need a second engine: another isolate, no shared Riverpod state, a second Supabase session, plugins registered twice.
- **Tab bar:** `UITabBar` in a `UiKitView`. Not possible: minimize on scroll, the bottom accessory and the automatic scroll edge effect, which need `UITabBarController` and a native scroll view.
- **Look:** iOS's standard look with only the tint in the app's green. The sheets lose their custom cards.
- **Below iOS 26:** the same UIKit components in their older look. iOS 15 has only medium and large sheets.
- **Android:** the current Flutter sheets, and an opaque Material `NavigationBar` for the tab bar.
- **`StickyBottomBar`:** its blur goes too; it becomes opaque.
- **Dynamic Island dropped:** the only candidate, a countdown to the next prayer, is covered by the widget and the reminders. A Live Activity ends after 8 hours, and moving to the next prayer needs a push; a late one would show an old time, against the "never a wrong time" rule.

## Stage 1: the menu

Swift in `ios/Runner/NativeUI/`, Dart in `lib/ui/native/`, tests in `test/native/` and `ios/RunnerTests/NativeMenuTests.swift`.

- `NativeMenuRow`: Flutter draws the row's icon and title; a `UIButton` over the whole row draws the value and chevrons and opens the `UIMenu`. Each button has its own channel, `ca.papemosque.app/menu_button/<id>`: `update` to iOS, `select` back.
- **Touches:** Flutter's default `eager` policy plus a 150 ms hold, which is what `UIScrollView` does. A finger that moves at once scrolls the list; one that lifts or rests goes to the button, still down, so press-slide-release works.
- **VoiceOver:** one Flutter node with label and value and no tap action. VoiceOver then taps the screen there, which opens the menu.
- **Appearance:** the in-app choice is set on the app's window (`NativeUi.setAppearance`), so it also reaches the keyboard and system sheets.
- **Where:** the Appearance row on Profile and in Settings (Settings opens only when signed in).

## Stage 2: the sheets

One native sheet for all of them: `SheetController` with SwiftUI inside (`ios/Runner/NativeUI/NativeSheet.swift`), described by Dart (`SheetSpec`, `lib/ui/native/native_sheet.dart`). Donate, About, the push pre-prompt, withdrawing a marriage application, adding a name and prayer notifications use it.

- Flutter keeps the state and the rules. It sends the whole description again when something changes (`updateSheet`); iOS sends back ids and values (`sheetEvent`). `NativeSheet.show` completes once the sheet is gone.
- Every sheet keeps its Flutter version: Android uses it, and iOS too if the native one can't be shown. A change to one needs the same change in the other.
- Flutter can't draw over it: a tapped notification closes it first (unless it must finish, like a withdrawal), and the push pre-prompt waits while one is up (`NativeSheet.isOpen`).
- `NativeSheetTests` presents each one in the app on a simulator and saves pictures, light and dark: artifacts of `siri-check`.

Menus, not sheets: Language (`LanguageRow`), and a registration form's long single choice, where the button covers a Flutter-drawn field (`NativeMenuButton`).

## Stage 3: the tab bar

`AppTabBar` (`lib/ui/components/app_tab_bar.dart`): on iOS `NativeTabBar`, a `UITabBar` (`ios/Runner/NativeUI/TabBarView.swift`); on Android Material's `NavigationBar`, opaque. `StickyBottomBar` is opaque too, so no `BackdropFilter` is left (a test checks).

- go_router keeps the selection. iOS sends each tap, also on the open tab (back to its root), and is then told again which tab is open.
- **Icons:** SF Symbols, and our own mosque (`TabMosque` in the asset catalog), because no SF Symbol draws one.
- **Height:** iOS measures the bar and tells Flutter; the scaffold passes it on, and `tabBottomInset(context)` keeps the last card clear of it.
- **The glass's edge:** Flutter cuts a platform view at its box, so the view reaches 24 pt above the bar. Touches there go to the content.
- **VoiceOver:** three nodes made by Flutter, each opening its tab, because of flutter/flutter#194389.
- `NativeTabBarTests` opens each tab in the running app and saves pictures: artifacts of `siri-check`.

## Stage 4: date picker and small controls

Added on 2027-01-01 at the owner's request.

- **Date picker:** SwiftUI's `DatePicker` in the native sheet (`showAppDatePicker`): wheels for a date of birth, a calendar for a form's date. In the app's language, Gregorian; days travel as "2027-01-31". "Done" chooses, every other way out changes nothing. Material's on Android and as the fallback.
- **Switch, segmented control, round button:** `NativeControl` (`lib/ui/native/native_control.dart`, `ControlView.swift`), one platform view each, behind `AppSwitch`, `AppSegmented` and `NavButton`. The view is 12 pt larger than the control all round, as with the tab bar.
- After each event the control is told the app's value again, so one the app refused goes back.
- **VoiceOver:** Flutter nodes; `AppSwitch` takes the row's title as its label.
- **Kept in Flutter:** cards, lists, the monthly table, the moon and the headers, which are the app's own design with no iOS component to use; and pull-to-refresh, which needs a native scroll view.
- `NativeTabBarTests.testInTheApp` also saves pictures of pushed pages.

## Risks to check on the phone

- VoiceOver touch exploration doesn't reach a platform view that shares its area with a scrolling list (flutter/flutter#194389, open). Each one gets a labelled `Semantics` node.
- Touches on a menu button inside a scrolling list (`UiKitViewGestureBlockingPolicy`).
- Frame times on Prayer: the moon animates all the time under the tab bar's platform view.
- Flutter can't draw over a native sheet, so sheets come before the tab bar and only one is open at a time.
- The in-app appearance must reach iOS (`overrideUserInterfaceStyle`).

## Acceptance

Tested by the owner on an iPhone with iOS 26 or later, through Codemagic and TestFlight. There is no older iPhone to test on, so the iOS 15–25 look is only checked on simulators.

- **Stage 0:** tests and `siri-check` green. On the phone: push, Siri, the widget's link, Sign in with Apple, prayer reminders, and opening a PDF in the marriage service (its viewer was upgraded).
- **Stage 1:** icons, a separator and the selected mark; submenu and destructive style on a TestFlight-only test row. Opens 20 times out of 20, press-drag-release selects, the list still scrolls from the row. Light/dark, TR/EN/FR, large text and VoiceOver. If it fails, the plan stops here.
- **Stage 2:** dragging a sheet closed returns the right result ("Not now" for the push prompt). Donate opens Safari after the sheet closes. The keyboard covers neither field nor button. Siri's donate shortcut opens the same sheet.
- **Stage 3:** the glass shows live content and its rim isn't cut off. No flicker on page pushes, the Community tab hides and returns, the unread mark shows. Frame times not clearly worse than today. VoiceOver finds all three tabs by swiping and by touch. If performance or VoiceOver fails, it doesn't ship.
- **Stage 4:** the back button doesn't flicker or come late on a push, and swiping back from the left edge still works. A page scrolls when the finger starts on a switch. The date sheet fits without scrolling; closing it without "Done" changes nothing.
