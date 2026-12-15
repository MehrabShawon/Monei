# Xpense

A personal expense-manager Android app (Flutter), built as a full clone of the
original app's design with extra features: default account,
quick description chips, persistent reorder, monthly Statistics, and
flawless import of the original app's `.isar` backup files.
Package: `com.shawon.xpense` (installs alongside the original).
Current version: 1.0.12+13 (novoice flavor: voice entry removed).

## Toolchain used

- Flutter 3.50.3 (stable), Dart 3.14.x (bundled with Flutter)
- JDK 21 (Temurin 21.0.13)
- Android SDK with compileSdk/targetSdk 36, minSdk 24
- arm64 release builds

## Setup on Linux / Zorin OS

1. Install Flutter (stable channel) and add `flutter/bin` to PATH:
   https://docs.flutter.dev/get-started/install/linux
2. Install JDK 17 or 21 and Android Studio (or just the Android SDK
   command-line tools), then accept licenses:
   `flutter doctor --android-licenses`
3. In this project folder:
   - `flutter pub get`
   - `flutter test`
   - `flutter build apk --release --target-platform android-arm64`
4. The APK lands in `build/app/outputs/flutter-apk/app-release.apk`.
   Rename it with the version, e.g. `xpense-clone-v1.0.5.apk` (exact name,
   dots, no spaces).

Notes: `android/local.properties` is machine-specific and not included in
the source zip; Flutter regenerates it. The release build is signed with
the debug key (see `android/app/build.gradle.kts`), so it installs over
previous versions and keeps app data.

## Project structure

- `lib/main.dart` — app entry, theme (AMOLED black + blue shades),
  bottom navigation (Home / Statistics / Accounts / Profile)
- `lib/state.dart` — AppState: Isar database, money formatter
  ("Tk 50", no decimals unless fractional, comma from 10000 up,
  western grouping), data-layer writes, backup/restore
- `lib/models.dart` + `lib/models.g.dart` — Isar schema (generated file;
  regenerate with build_runner if models ever change)
- `lib/pages_home.dart` — Home, Search, Statistics (monthly donut,
  category transactions page)
- `lib/pages_accounts.dart` — Accounts list, account detail,
  add/edit account, adjust balance
- `lib/pages_transactions.dart` — Add/edit transaction, detail,
  select account/category sheets
- `lib/pages_profile.dart` — Profile & settings, manage
  categories/accounts (reorder), default account, chips, theme,
  currency, backup & restore
- `lib/pages_budgets.dart` — budget code (no tab in UI; data imports safely)
- `lib/icons.dart`, `lib/widgets.dart`, `lib/currencies.dart` — SVG icon
  widget/avatar, shared widgets, currency list (BDT/USD/JPY only in picker)
- `assets/icons/` — 81 SVG icons used across the app
- `test/` — import test (496/496 links) + statistics/formatter/widget tests
- `BUILD-NOTES.md` — full build history and design decisions

## Schema warning — do not break import

The Isar schema must match the original app exactly, or `.isar` backup
import breaks. Critical: `Account.transactions` and
`Category.transactions` are the forward `IsarLinks<Transaction>`;
`Transaction.account` / `Transaction.category` are
`@Backlink(to: 'transactions')`. Reversing this makes every imported
transaction read as unlinked. Do not rename collections/fields or change
field types/order. New app-only settings belong in SharedPreferences
(like default account and chips), not in Isar.

Also: the original app stamps a `batchId` on every transaction, not only
transfers. Real transfers are identified from the Transfer collection
links, never from `batchId != null`.

## Version rule

Every modification gets a new version: bump `version:` in
`pubspec.yaml` (name + code, e.g. `1.0.5+6`) and deliver the APK named
`xpense-clone-v1.0.5.apk`.

## Changelog summary

- v1.0.0 — full clone, same design, .isar import verified 496/496;
  default account, quick chips, persistent reorder
- v1.0.1 — exact-UI pass from original screenshots: AMOLED black/blue,
  4 tabs (no budget/language), BDT/USD/JPY only, monthly Statistics,
  account all-time summary + totals, backup share-sheet filename
- v1.0.2 — month nav bounded to data, density/font match, transfer/totals
  fix, no decimals unless fractional, category sheet 3-per-row,
  donut fixed + outside % labels, account types 3x2 grid, GitHub row,
  Transportaion auto-rename, all 81 SVG icons app-wide
- v1.0.3 — "Tk 50" spacing everywhere, nav icons restored + wallet for
  Accounts, fixed month pill, donut leader lines removed, category rows
  open transactions (Statistics + account detail), comma from 10000
  (western), outline Income/Expense chip, thinner total cards,
  compact select sheets with account cards, Profile row icons
- v1.0.4 — donut % labels fully clear of the ring; five optional
  features, each with an on/off switch in Profile > Features
  (default on): CSV export (all / this month, share sheet),
  description autocomplete with auto-category, hide balances eye
  toggle, undo delete (incl. transfer pairs), accent colour picker
  (8 presets).
- v1.0.5 — negatives "Tk -4,000"; hidden/visible balance same space
  on Home; CSV export, accent colour, description autocomplete and
  undo delete removed (hide balances stays); account cards compact
  (136 -> 116dp); GitHub row removed, Profile renamed Settings;
  local auto backup daily 11:55 PM (AlarmManager, boot reschedule,
  catch-up on open), Settings > Features toggle default on, files
  xpense-auto-backup-YYYY-MM-DD.isar in Android/data/com.shawon.xpense/
  files/Xpense backups/, nothing auto-deleted. (Google Drive sync,
  idea 24, skipped by Shawon.)
- v1.0.6 — negatives "Tk – 4,000"; account cards narrower (248x120);
  Settings ordered by title length, Backup last; bigger/tighter Home
  balance; light-theme contrast fix; cards float inside blue header;
  CRITICAL delete-wipe fix (empty shared batchId no longer treated as
  a transfer pair; delete-one verified 496 -> 495 on real backup)
- v1.0.8 — Voice entry experiment: mic button on Home (Settings >
  Features toggle), speak e.g. "lunch category food expense fifty
  taka", review the prefilled Confirm screen, tap Save. English +
  Bangla recognizer toggle; nothing auto-saves.
- v1.0.7 — Home balance centred with equal gaps; negative formats by
  place (cards/daily "Tk –4830", transaction + Statistics category
  rows "–76 Tk", Statistics expense card "Tk –16,185"); two account
  cards fully visible on Home (width from screen, 171.5dp at 393dp);
  currency selected code black in light theme; original light theme
  palette sampled from screenshots (dark blue #3A5CA4 cards/buttons
  with white text, pale lavender #F0F2FF header/cards, #DDE2FF FAB)
- v1.0.9 — Natural voice entry: speak freely in any order, English,
  Bangla script or mixed ("rickshaw journey fifty taka", "চা খাইছি
  দশ টাকা" -> Tea / Food / 10 expense); category inferred from
  keywords, type from verbs, confirm screen still required. Total
  expense cards positive ("Tk 10,289", no minus); account-detail
  Categories "Tk +600" / "Tk –600". Home account cards slightly
  bigger and responsive (LayoutBuilder): exactly two fill any screen
  width, third card not visible until scrolled.
- v1.0.11 — Voice regression fix: mic starts listening immediately,
  "speak now" cue is timer-driven (never waits on a device callback),
  hint + retry if nothing heard in ~8s. Delete confirmation toggle
  in Settings > Features (default on; off deletes a transaction
  immediately, account/category warnings always show). Much faster
  startup and save/delete (parallel load, incremental updates,
  lazy Home list).
- v1.0.10 — Voice capture fix: "speak now" cue only when the mic is
  really capturing, longest merged transcript kept (first words no
  longer dropped), 5s pause tolerance, one auto-restart on
  no-match/timeout. Quick chips carry a category (tap fills
  description + category; new-chip flow picks one; Food/Rickshaw/
  Tuition auto-matched). Account categories "+2,39,519 Tk" style,
  daily totals "–663 Tk", lakh grouping from 1,000
  (1,000 / 10,000 / 1,10,000).
- v1.0.12 — Two builds, same version, install over each other:
  xpense-clone-v1.0.12-voice.apk and xpense-clone-v1.0.12-novoice.apk
  (novoice: no mic, no voice toggle, no speech dependency, no
  RECORD_AUDIO permission, smaller). Synchronous Isar writes like
  the original app (writeTxnSync/putSync/deleteSync/loadSync) so
  save/delete land in the same frame as the tap; delete is now
  optimistic (dialog Confirm deletes and leaves the page in the
  same frame, no waiting for animations). Voice transcript cleanup:
  stutter/revision fragments ("cate categ category trans…") and
  hesitations removed, misheard titles fuzzy-matched
  (riekshavara -> Rickshaw). Smaller APK: arm64-only native libs,
  R8 minify + resource shrink, obfuscated Dart. Schema untouched.
  Device-untested; phone test is the verdict.
- v1.0.13 — Google Sans base font everywhere (Roboto removed);
  Nothing NDot headings only (account names, Total balance,
  screen/section titles; never numbers/body/buttons; NDot
  personal-use only). Statistics/Accounts/Settings headings
  aligned identical, bigger. Voice build: English only (Bangla
  toggle removed), retries x3, sound-level bar, Done always.
- v1.0.14 — Michroma (OFL) heading font replaces NDot; Google
  Sans base. Settings > Fonts: import your own TTF/OTF for
  headings and/or body, reset to defaults anytime. Tab
  headings bigger (25sp).
- v1.0.15 (novoice only) — Audiowide Regular (OFL) heading font
  replaces Michroma; Google Sans base, numbers Google Sans.
  Settings > Fonts import/reset kept (heading reset = Audiowide).
- v1.0.16 (novoice only) — fix: headings now really render in
  Audiowide (bundled as TTF; the v1.0.15 WOFF2 subset could not
  be parsed by Android and silently fell back to Google Sans).
  Launcher icon glyph centered in all densities + adaptive icon.
- v1.0.17 — API voice entry (Gemini / OpenAI-compatible, Settings >
  Voice API), home-screen widget with balance + mic, audit fixes.


## v1.0.18
- Widget: balance removed; mic, Add expense/income, Food/Rickshaw buttons.
- Voice API: date/time from speech (Bangla/English), multiple entries in one recording with Save-all confirm.

## v1.0.19
- Widget visual redesign (card layout, vector mic/category icons).

## v1.0.20
- Widget fills its size evenly, no blank space (remove/re-add widget once).
- Voice API: multiple profiles (Gemini, OpenAI, Grok/xAI, OpenRouter, custom)
  in priority order with automatic switching when a key hits its limit.
