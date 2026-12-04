# Bonflower for iOS

A small iOS app around [bonflower.com](https://bonflower.com), plus a home-screen and lock-screen widget showing
today's commitments, your lives, and which friends have logged today.

## How it fits together

- **App/**: a SwiftUI app that shows bonflower.com full screen in a `WKWebView`. Members get the same app they
  already use. `TokenBridge.swift` adds a script to the page that reports the web app's sign-in (localStorage
  `bf.tokens`, `bf.current`, `bf.acct`) whenever the web app changes it. The app saves the sign-in to a shared
  Keychain group. No change to bonflower.com is needed.
- **Widget/**: a WidgetKit extension with two widgets. **Today** (small, medium, large, Lock Screen) shows your
  rows as a slice of the board, yesterday and today. Logging takes two taps and makes one write (iOS 17 interactive
  widgets). A tap on an empty cell you can still log shows that row's choices in place: the real done, skip, and
  didn't-happen cells, plus ×. Picking one sends a single `PUT /api/me/entries`. Level 2 rows leave out "didn't
  happen" (it costs a life and needs the app's confirm). A logged cell never changes from the widget; a tap opens
  the app. **Friends** (medium, large) shows who was active lately, with their cells for today. Cells,
  glyphs, and colors follow board.css. Commitment icons are the web's own SVGs (`Widget/Icons.xcassets`, regenerate
  with `scripts/sync-icons.sh ../bonflower-2`). The widget It reads the sign-in from the Keychain, calls `GET /api/home` to pick the
  challenge, then calls `GET /api/board`, and draws a `TodaySummary`. It refreshes about every 30 minutes, when you
  leave the app, and at midnight (offline: the new day starts with nothing logged).
- **Packages/BonflowerKit/**: everything both targets share: models, API client, the summary logic, the
  sign-in store, and colors that match the web (`oklch(.66 .11 h)` for players, tokens.css dark neutrals). It has
  no UIKit dependency, so a future full-native app can reuse it unchanged. Run its tests with
  `swift test --package-path Packages/BonflowerKit`.

IDs: app `com.bonflower.ios`, widget `com.bonflower.ios.widget`, shared Keychain
group `<TeamID>.com.bonflower.ios.shared`. Team `SPJZZKVU87`.

## Build

The Xcode project is generated from `project.yml`:

```sh
brew install xcodegen
xcodegen generate
open Bonflower.xcodeproj
```

- **CI** (`.github/workflows/build.yml`): every push runs the package tests and an unsigned simulator build.
- **TestFlight** (`.github/workflows/testflight.yml`, run by hand): signs automatically with the App Store Connect
  API key (key 6WQLMDW5S9; the one secret is `ASC_KEY_P8`, the .p8 file's contents), archives, and uploads. The build number is the
  run number.
- **By hand, as a fallback:** after `xcodegen generate`, choose Product → Archive in Xcode, then Distribute App →
  TestFlight & App Store.

## Known limits (v1)

- Passkey sign-in inside the app needs an `apple-app-site-association` file on bonflower.com (webcredentials).
  Email and password work today.
- Web push doesn't run inside an app's web view. Notifications still come through the Home Screen web app until
  native push is added.
- The widget doesn't confirm a Level 2 Fail, so it never logs one. Use the app for that.
