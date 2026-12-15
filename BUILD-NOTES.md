# Xpense Clone v1.0.0 — Build Notes (2026-12-13)

APK: `~/workspace/your_files/xpense-clone-v1.0.0.apk`
- Size: 22,128,385 bytes (22.1 MB), SHA-256 `f89e2ac2f5ce7ccd2ec8147fa8c09f99841ed50cac3c7a5dcc4be86d9e4d7b2d`
- Package `com.shawon.xpense`, versionName 1.0.0, versionCode 1, label "Xpense"
- minSdk 24, targetSdk 36, compileSdk 37, arm64 release (libapp/libflutter/libisar arm64-v8a present; a few small plugin libs for other ABIs also packaged)
- Signed with the Flutter template debug key (release buildType default) — installable, not Play-store signed.

## Schema decisions
- Exact Isar schema JSON was extracted from strings inside the real backup
  `xpense-merged-08_Nov_2026.isar` (authoritative, schema version 2, no indexes):
  Account, Category (accessor `categorys`), Transaction, Transfer, Budget, User,
  embedded Currency — property names/types/links exactly as in the original.
- Nullability: most fields non-nullable with defaults; `Transaction.batchId String?`,
  `User.lastBackup DateTime?`, `User.currency Currency?`, `Currency.flag String?`.
- LINK DIRECTION (fixed 2026-12-13, was backwards in the first build):
  Account.transactions and Category.transactions are the FORWARD IsarLinks;
  Transaction.account / Transaction.category are @Backlink(to: 'transactions').
  Evidence: schema JSON inside the real backup lists `links:[{transactions ->
  Transaction}]` on Account and Category, and the Nov 7 2026 merge work proved
  empirically that links resolve only this way (with the reversed model every
  transaction link in both real backups read null). Budget.categories ->
  Category and Transfer.expense/income -> Transaction are forward links with
  no backlink on the target side (schema JSON lists them only on Budget /
  Transfer; Category and Transaction have no budget/transfer link). All app
  writes go through the AppState data layer (saveTransaction / saveTransfer /
  deleteTransaction / deleteAccount / deleteCategory / saveBudget), which
  adds/removes the transaction on the account/category side and saves those
  links inside the write transaction. saveBudget also explicitly unlinks
  deselected categories (IsarLinks.clear() alone never unlinks in the DB).
- Schema purity kept: default-account id + description chips live in SharedPreferences,
  NOT in Isar, so .isar import cannot be broken by the new features.
- DB behaviour matches original: `db/xpense-db.isar` in app documents; backup copies to
  external storage as `backup/xpense-backup-<stamp>.isar`; restore via file picker
  requiring `.isar` (original error message kept), then DB reopened in place with the
  original restart message shown.

## Shawon's three features
1. Default account — Profile → Default account (radio list incl. None). Add Transaction
   pre-selects it (transfer: From account); manual change works per entry; next entry
   returns to default; deleted default falls back to first account / none, no crash.
   Deleting the default account also clears the setting.
2. Quick description chips — row under Description on Add Transaction, one tap fills it.
   Seeded Food / Rickshaw / Groceries. Editable in Profile → Quick description chips
   (add, delete, drag-reorder), persisted in SharedPreferences.
3. Reorder bug fix — Manage Accounts / Manage Categories write positions 0..n-1 in a
   single Isar write transaction on reorder; all lists sort by position. Verified across
   DB close/reopen in tests (original reverted after ~10 s).

## Test results (`flutter test -j 1 test/import_test.dart`, all 4 passed)
- Import of a copy of the real merged backup (original file never modified):
  accounts=8, categories=13, transactions=496, transfers=0, budgets=0, users=1.
  Sample transactions, account/category names, icons, positions, user currency (BDT,
  symbol " Tk"), theme=dark, lastBackup 2026-11-08 all read correctly. Balances computed
  from initialBalance + income − expense (e.g. Bkash −412, Shemonti 1985).
- Links: 496/496 transactions resolve an account and 496/496 resolve a
  category. Forward counts sum to 496 on both sides (all 496 on account
  "Shan" in this merged file; categories e.g. Bills 93, Shopping 76, Extra 72,
  Education 64, Food 30; only the two Adjustment categories are empty).
  CORRECTION: an earlier build had the link direction reversed and wrongly
  concluded this merged file contains no links (0/496). The links were always
  there, stored from the Account/Category side. Balances now include linked
  transactions (e.g. Shan -3290; other accounts in this file hold only their
  initialBalance, e.g. Bkash -412, Shemonti 1985).
- Write path: create/move/transfer/delete through the AppState data layer
  (not raw link manipulation), close/reopen after each phase: backlinks
  resolve, moving a transaction relinks it, transfer legs + Transfer record
  link correctly and delete as a pair, deleting a category unlinks it but
  keeps the transaction, deleting an account removes its transactions.
  Budget category deselection unlinks persistently. This proves backups
  written by the clone keep their links.
- Reorder persistence: accounts A2,A0,A1 and categories C1,C2,C0 survive close/reopen.
- Prefs: default chips, adding a chip persists, default account resolves, deleted
  default id falls back to null. Widget-level pre-selection/chip-tap were verified at
  code level only, not with a widget test.
- `flutter analyze`: no errors; 39 info-level lints (deprecated APIs, print in tests); no errors or warnings.

## Deviations from original
- Material icons mapped by the original icon-name strings instead of the proprietary
  SVG set; onboarding uses Material icons instead of Lottie animations.
- Reports pie chart is a custom painter instead of Syncfusion.
- Theme: Material 3 seed colour #5F5A93 (sampled brand indigo), dark/light/system.
  dynamic_color (Material You) and share_plus were dropped to get the build through;
  backup dialog has OK instead of Share.
- Russian language option is stored as a preference; UI strings remain English.
- Currency list is ~40 common currencies (BDT first), not the full ISO list.
- Restore reopens the DB in place instead of restarting the app process.
- Transfer editing as a pair is not supported (delete removes the pair + Transfer record).

## Build environment (for reproducibility)
Flutter 3.50.3 / Dart 3.14.3 at `~/workspace/tools/flutter` (its gradle plugin kotlin
version locally edited to 2.5.0), Gradle 9.5.0, AGP 9.3.1, Kotlin 2.5.0, JDK 21,
Android SDK `~/workspace/tools/android-sdk` (platforms 34–37, NDK 28.2.13676358,
CMake 3.22.1). Gradle cannot reach the network through the VM proxy, so dependencies
resolve from a curl-populated local Maven repo `~/workspace/tools/local-maven/`
(first in repositories). `build_loop.sh` + `populate_flutter_maven.py` automate
fetching missing artifacts. isar_community pinned 3.3.2.

## Known gaps / untested
- Not yet tested on a real device. First install + restore on Shawon's Redmi K20 Pro
  is the real test; crashes to be reported via LogFox.
- Credit-card limit/available semantics inferred from analysis (limit in initialBalance).
- Backup writes to the app external-files dir; on Android 17 the file may need the
  system file manager / Files app to locate for sharing.

## v1.0.1 design-fidelity pass (2026-12-14)
APK: `~/workspace/your_files/xpense-clone-v1.0.1.apk`, 22,211,553 bytes,
SHA-256 `a6c4a9aaa6f2d2ff818d7cd5d30a6710f1290175c06ff0f7b2fe28d3a2e78312`,
com.shawon.xpense, versionName 1.0.1, versionCode 2, minSdk 24, arm64.
Reference: 15 screenshots of the original app sent by Shawon (Dec 14).
Colours sampled programmatically (PIL dominant colours, 982px screenshots):
AMOLED black #000000 body/scaffold/appbar/nav; header navy #0C1B38;
periwinkle #B0C6FF cards/buttons/selected pills; on-periwinkle text #062C6B;
FAB blue #1E448D; icon circle navy #0E2245; manage-card/segment track #131419;
statistics total cards #3B4662; transaction-detail card #060E1B;
input border #303645; label light-blue ~#A8BEEB; muted subtitle ~#8E9BB8;
donut palette #FEC107/#4CAF50/#FF9700/#EA1E63/#9C27B0/...
Structure matched screen by screen: home navy header (Total balance, big
number no decimals, search, horizontal periwinkle account cards peeking,
Transactions grouped by date with divider + daily net, blue rounded-square
FAB); 4-tab bottom nav (Home, Statistics, Accounts, Profile — budget tab
removed per Shawon; Budget schema/data layer kept for import); Statistics
MONTHLY (current month default, Dec-2026 pill, arrows step months, right
arrow capped at current month, totals/donut/legend/rows month-only, discreet
filter menu This month/All time); account detail all-time per-category rows
(position order) + all-time Total income/expense cards (transfer legs
excluded) between Adjust balance and navy stats card; add transaction field
order Description(+chips)/Date+Time/Category/Account/Amount, Income/Expense/
Transfer pill; profile plain list original order + Default account and Quick
description chips after Manage accounts, no language picker (English only);
manage categories Income-first, grey cards, chevron, long-press drag reorder;
manage accounts grey cards with drag handle, long names ellipsis (original
overflow bug not replicated); add category Title/Type pill/icon square/Save;
currency picker ONLY BDT/USD/JPY with flag emoji, code+name+symbol rows,
BDT symbol " Tk" preserved; backup: grey description, Create backup ->
"Please wait" -> share sheet (share_plus 10.1.4 now builds) with filename
xpense-backup-DD_Mon_YYYY.isar, Restore from backup second periwinkle button;
theme picker Light/Dark/System with sun/moon/phone icons and filled/outline
radio circles (Shawon's improvement; same treatment on Default account).
Schema/models/data layer untouched; three features preserved.
Tests: 5/5 pass (import 496/496 links, reorder, write-path, prefs, stats
month filter). flutter analyze: no errors/warnings (info lints only).
No emulator screenshot harness used — Shawon compares on his phone.

### Remaining deltas vs screenshots (honest list)
- Category/account icons: Material outline icons, not original's custom SVG
  line set (asset licensing/recreation cost). Same icon-name strings, similar
  glyphs. Option: extract/recreate SVGs later if Shawon wants pixel icons.
- Currency flags: emoji flags, not original flag images (no flag assets in
  clone; only 3 currencies now). Option: bundle flag PNGs.
- Donut % callouts: custom painter approximation of Syncfusion labels;
  placement may differ slightly on small slices.
- Exact font metrics/spacing estimated from 982px screenshots (density
  assumed ~2.73); sizes may differ by 1-2dp from original.
- Light theme derived from blue palette, no reference screenshots.
- Onboarding kept from v1.0.0 restyled AMOLED/blue (no reference yet).
- Icon picker simple grid (no reference; original location is icon square).
- Telegram row shows URL dialog instead of opening Telegram (no url_launcher).
- Restore reopens DB in place (original restarts process); transfer pair-edit
  still unsupported. Budget screens unreachable (tab removed) but code/schema
  retained.

## v1.0.2 (2026-12-14)
Statistics month navigation bounded: earliest selectable month = month of
earliest transaction, latest = current month; arrows dim/disable at bounds,
selected month clamped into range on every rebuild (restore/deletion safe).
No transactions -> current month only. Empty months inside range still
show "No data". All-time filter unaffected.

Density/font pass from side-by-side Home screenshots (original vs v1.0.1,
both 982x2048): measured with OCR/pixel analysis — clone header block ~77px
taller (card top y353 vs y276), text glyphs ~5-20% larger (Transactions
heading 39px vs 31px, subtitle 23px vs 18px), icon circles wider
(row text x202 vs x171). Applied explicit global scale-down (~0.88 fonts,
headings w500/w400 not bold, icon circles 48->40, card 152->136, FAB
58->52, nav 62->50, fields/buttons 56->50, segmented 52->46, vertical
spacers ~0.75x, tighter row/profile paddings) across all screens, not
MediaQuery textScaler. Roboto already the theme fontFamily (system Roboto).
Money: symbol attached everywhere ("- Tk76", "- Tk4,830"; stored BDT
symbol " Tk" trimmed, spaceBetweenAmountAndSymbol ignored), and NO
decimals unless the amount is fractional (76 -> Tk76, 76.5 -> Tk76.50,
0 -> Tk0; no settings toggle).

Account totals bug: original sets a batchId (uuid) on EVERY transaction,
not just transfers. v1.0.1 treated batchId!=null as transfer leg, so
account detail showed Total income/expense Tk0 and Transfer = all txs.
Fixed: transfer legs identified via Transfer collection links
(state.transferTxIds); delete-pair logic only pairs when a Transfer
record carries the batchId or >=2 txs share it. Verified on real merged
backup copy: 496/496 txs carry batchId, 0 transfers; Shan summary
nInc=70 nExp=426 nTr=0 totInc=336,605 totExp=339,895, initial 0,
reconciled balance -3,290.

Picker sheets (Shawon's improvements): Select category = 3 per row,
64dp icon circles, 14sp labels, grid shifted down 56dp into thumb reach.
Select account stays a list: bigger bold money (18sp w700, right-aligned
fixed width, no-decimal format), smaller regular names (15sp, max 2 lines
ellipsis), small muted type subtitle, shifted down 40dp.
Statistics chart: fixed 176dp chart area, donut 168dp fixed position,
legend centred as a block against donut centre (scrolls inside fixed
area if many items), category rows start at consistent offset; empty
month reserves same height. Singular/plural: "1 transaction".
Nov-2026 counts of 1 per category confirmed correct by Shawon (he merged
multiple transactions into 1 entry per category for November); count
logic unchanged. (Merged-backup Nov-2026 differs: Food n=5 etc. — that
file predates his merging.)
Donut % labels: all outside, leader lines, same-side collision spacing,
labels clamped inside 192dp chart column (never over legend), consistent
11sp w500 light blue-white, one decimal. Geometry unit-tested (Dec 6
slices incl 2.3%, Nov 7, 10 equal slices).
Add/Edit account: type selector moved to top, equal-width 3x2 grid
(Cash/Debit card/Credit card/Wallet/Bank/Investment), selected
periwinkle+check, unselected navy; rest of page unchanged.
Profile: Telegram row removed, GitHub row (Source code and releases)
opens https://github.com/MehrabShawon/xpense-clone/releases via small
platform-channel ACTION_VIEW intent in MainActivity (url_launcher not in
local cache; no new dependency). Fallback snackbar shows URL.
Data fix: "Transportaion" -> "Transportation" one-time migration on
every DB load/restore (fixTransportaionCategory in state.dart, called in
reload). Rename if no same-type Transportation; merge links + delete if
both exist. Idempotent. Tested on merged copy: 28 linked tx preserved,
13 categories; merge case unit-tested.
SVG icons: original 81-icon set copied to assets/icons/, flutter_svg
2.6.0 (resolved via pub). XIcon widget tints via ColorFilter.srcIn;
IconAvatar + all category/account icon sites + bottom nav
(home/chart/bank/profile-circle) use SVG. Aliases for non-file stored
names (food->coffee etc.); Material fallback only unknown names.
Merged DB icon values (11) all direct SVG names; seeds resolve.
Chrome without SVG glyph (search/filter/back/edit/chevrons/plus etc.)
stays Material.
v1.0.2 delivered: ~/workspace/your_files/xpense-clone-v1.0.2.apk
22,792,119 bytes, SHA-256
73a9c8f0e3cbb87710ea19f0434cb1c4cdcd992caf0014667c855c8e279f37a1
com.shawon.xpense 1.0.2 (3), minSdk 24, targetSdk 36, 81 SVG assets
inside. Tests 16/16, analyze 0 errors/warnings.

## v1.0.3 (built/delivered Dec 14 ~5:09 AM)
Item 1: space between currency symbol and amount EVERYWHERE ("Tk 50",
"- Tk 76", "$ 50", "¥ 50"), reversing v1.0.2 no-space rule. money() in
state.dart joins with a space (trailing symbol too); attachStatsSymbol
removed from Statistics; account-sheet negative sign spaced. No-decimals-
unless-fractional kept. Formatter tests updated + USD/JPY cases.
Item 2: bottom nav Home/Statistics restored to original look (Material
home_outlined / bar_chart, 24dp, same tint behaviour) — SVG home/chart
glyphs had changed them. Accounts tab icon bank -> wallet.svg.
Profile unchanged.
Item 3: month pill fixed width 116x40, text centred — Oct-2024/Mar-2025/
All time same size, arrows in fixed positions.
Item 4: donut leader lines removed entirely; % labels stay outside with
same-side collision spacing, clamped in chart column (never over legend).
Item 5a: tapping a Statistics category row OR legend item opens
CategoryTransactionsPage (category + type + selected month, all-time when
filter=all; transfer legs excluded — also now excluded from Statistics
totals/entries for consistency). Header: icon, period + count, signed
total; rows grouped Home-style; tap opens transaction detail; empty state.
Item 5b: comma rule in money() — no comma below 10000 (1000, 9764, 9999);
from 10000 up, western groups of 3 (10,000, 100,000, 123,456, 336,605);
header balance inherits. Lakh grouping (1,23,456) was implemented then
REVERSED by Shawon Dec 14 4:59 AM in favour of western. Tests cover
boundary/western/fractional/negative cases.
Item 6: Income/Expense non-selected = outline chip (transparent bg,
periwinkle 1.4 border, labelBlue text), selected filled periwinkle,
equal widths with 10dp gap.
Item 7: Total income/expense cards thinner (vertical padding 16/18 ->
11/12, label gap 6 -> 3), both equal.
Item 8: Account-detail category rows tappable -> CategoryTransactionsPage
with optional account filter (category + this account, all-time, header
account name + count + signed net matching summary row exactly).
"All transactions >" verified working (account transactions page).
Item 9: Select account sheet — 40dp void under title removed, sheet
height fits content (max 85% screen, list right below title, scrolls
if many accounts).
Item 10: each account row on its own background card (headerNavy dark /
light grey light, radius 16, 10dp gap, no overlap; long Batch Fund name
wraps inside card, bold amount right with scale-down, name 15sp regular,
type muted). Same selectAccountModal reused Add/Edit + transfer From/To;
selected account now passed in and shown with periwinkle border.
Default account picker is a separate page (radio dots), unchanged.
Item 11: Select category sheet compact — fixed 70% height + 56dp spacer
removed; height fits content, title close above 3-per-row grid, 18dp
bottom padding, scrolls only if many categories.
Item 12: Profile rows get leading icons in navy circles (40dp, periwinkle
glyph, chevrons kept, padding tightened 13 -> 11 vertical): Manage
categories=other.svg (4-square grid), Manage accounts=wallet.svg, Default
account=Material star_border, Quick chips=tag.svg, App theme=Material
dark_mode_outlined, Currency=coins.svg, Backup & restore=cloud-change.svg,
GitHub=Material code (no GitHub mark in SVG set).
Tests: full suite 20/20 (incl. category-page widget tests, account-detail
row tap, select-account sheet tight-title/cards/tap, select-category
sheet compact/tap, profile icon circles), analyze 0 errors/warnings
(info lints only).
Built Dec 14: version 1.0.3+4, tests 20/20, analyze 0 errors/warnings,
APK ~/workspace/your_files/xpense-clone-v1.0.3.apk 22,792,251 bytes,
SHA-256 8d8192e7e146438a4e36f03d4ed66ad9b79a2444eeab4952734698d36e9d4163,
aapt2 com.shawon.xpense 1.0.3/4 minSdk 24 targetSdk 36.
Source zip xpense-clone-v1.0.3-source.zip delivered alongside (README added).

## v1.0.4 (built Dec 14 ~5:35 AM)
Item 1: donut % labels still overlapped the ring in v1.0.3 (Shawon
Dec 14 5:18 AM screenshots Dec/Nov-2026: 2.3% on the green slice,
20.3%/38.4% touching the yellow edge). Root cause: outer radius 70dp
in the 192dp chart column left no room for a side label, so bounds
clamping pulled label rects back onto the ring; the old test only
checked label centres. Fix in donutLabelLayout: donut sized from the
label box (outer radius 54dp, stroke 28, centre fixed in the same
176dp area), labels anchored beyond outer+gap+half-diagonal, and after
same-side vertical collision spacing each rect is pushed horizontally
outward if needed so the rect's closest point stays >= outer+4dp from
the centre. No leader lines, labels stay inside the chart column
(never over legend), legend centring unchanged. Geometry test now
asserts closest-point clearance >= outer+4, in-bounds, and zero
pairwise rect overlap for the exact Dec (20.3/2.3/43.5/18.9/3.6/11.4)
and Nov (38.4/2.7/5.1/13.7/9.4/21.5/9.2) distributions plus 10-equal,
single-slice and 99.7/0.3 cases.
Ideas 1/3/7/9/11 (Shawon picked from app-ideas list Dec 14 5:25 AM),
ALL with on/off switches in Profile -> Features (default ON, prefs
feat_csv/feat_autocomplete/feat_hide_balances/feat_undo_delete/
feat_accent; schema untouched):
1. CSV export: Profile row (hidden when off) -> scope sheet All
   transactions / This month -> xpense-transactions-YYYY-MM-DD.csv
   (month: -YYYY-MM) via share sheet. Columns date,description,
   amount,type,account,category, oldest first, RFC4180 quoting.
3. Description autocomplete + auto-category: typing in Add/Edit
   shows history suggestion chips (distinct descriptions, prefix
   first then frequency/recency, transfer legs excluded); tap fills
   description + most-frequent category + type when consistent.
   Quick chips unchanged.
7. Hide balances: eye toggle beside Total balance; total, account
   cards (incl. credit limit), account-detail balance and select-
   account sheet masked "••••"; eye state persists; feature off =
   eye hidden, balances always visible.
9. Undo delete: delete shows 5s snackbar with Undo restoring exact
   ids/fields/batchId/links, transfer pair + Transfer record
   included (DeletedSnapshot in state.dart; restore puts then links
   from account/category side — fresh object with explicit id is not
   Isar-managed, backlink load throws). Feature off = immediate
   delete, no snackbar, confirm text reverts to cannot-be-undone.
11. Accent colour picker: Profile row (hidden when off) -> 8 pastel
   presets (Blue default periwinkle, Teal, Green, Purple, Pink,
   Orange, Yellow, Coral) with dark on-accent text; XAccent static
   in state.dart replaces periwinkle const app-wide (selected chips/
   pills, FormButton, month pill, toggles, account cards, FAB via
   derived dark shade, nav selected, theme primary). Feature off =
   default blue, picker row hidden; chosen colour remembered.
Tests: 28/28 (8 new in test/features_test.dart: toggle defaults/
persistence, CSV quoting/order, autocomplete ranking/auto-category/
mixed-type, mask + feature-off override, accent persistence/off,
undo single + transfer pair in real Isar, Features page 5 switches
+ profile rows hide/show, home eye mask widget). Import 496/496
still passing. Analyze 0 errors/warnings (41 info lints).
APK ~/workspace/your_files/xpense-clone-v1.0.4.apk 22,858,611 bytes,
SHA-256 44b8015fac58a5532655f2286e9dea16835bdad45a00d1d62ed9a6bb6536cbea,
aapt2 com.shawon.xpense 1.0.4/5 minSdk 24 targetSdk 36. Source zip
xpense-clone-v1.0.4-source.zip alongside.
Planned v1.0.5 (Shawon Dec 14): local auto backup daily 11:55 PM
with settings on/off toggle. Idea 24 Google Drive sync SKIPPED
entirely by Shawon — do not implement.

## v1.0.5 (built Dec 14)
Item 1 (Shawon Dec 14 5:38 AM): negative amounts "Tk -4000" instead of
"- Tk 4000" everywhere, no confusion. money() puts the sign on the
number after the symbol ("Tk -4,000", "Tk -76", "Tk -76.50",
"$ -50", "¥ -50"; trailing-symbol currencies "-50 ¥"). New
signedMoneyValue() for net rows: negative "Tk -76", positive keeps
"+ Tk 500". All manual "- " prepend sites audited/removed: Statistics
category rows, category page header net, daily net, transaction rows
(signedMoney), account cards, select-account sheet, account detail
balance + category summary, Home total balance (small "Tk" then big
"-4,000"). Positive unchanged ("Tk 4000", comma from 10000).
Tests updated + USD/JPY negative + signedMoneyValue cases: 28/28,
analyze 0 errors/warnings (41 info). Build held: v1.0.5 also gets
local auto backup daily 11:55 PM with toggle when Shawon says build.
Item 2 (Shawon Dec 14 5:41 AM): Home money hidden vs visible must
take the same space — hidden dots shrank the navy header, cards and
transactions jumped up vs visible big number. Fix: total-balance
amount in fixed-height 56dp block (key home-balance-amount), both
states bottom-aligned in it, dots letter-spaced at same 45sp;
account-card amount line fixed 30dp (credit Limit line 14dp) so
nothing shifts inside cards either (card height already fixed 136).
Widget test measures balance-block size + account-cards top Y +
Transactions heading top Y hidden vs visible: identical. 28/28,
analyze 0 errors/warnings (41 info). Build still held.
Item 3 (Shawon Dec 14 5:44 AM): CSV export and accent colour
features REMOVED entirely. Profile Export CSV + Accent colour rows,
CSV scope sheet + transactionsCsv/csvField generation, accent picker
page + accentPresets/XAccent, and both Features switches deleted;
Features page now has 3 switches (autocomplete, hide balances, undo
delete). All former XAccent sites use the fixed palette again:
XColors.periwinkle / onPeriwinkle, and XColors.deepBlue #0032B5
(the exact shade XAccent.dark derived for the default preset, so
the default look — FAB, light-theme primary/nav — is unchanged).
Stale prefs feat_csv/feat_accent/accent_index are removed on init
(cleanRemovedFeaturePrefs), so a previously chosen non-default
accent returns to default blue and cannot resurface. Tests: CSV +
accent tests deleted, stale-prefs cleanup test added, Features
widget test now 3 switches + no CSV/accent rows, profile chevrons
11 -> 9: 27/27, analyze 0 errors/warnings (41 info). Build still
held for auto backup.
Item 4 (Shawon Dec 14 5:46 AM): description autocomplete and undo
delete features REMOVED entirely. Autocomplete suggestion chips +
descriptionSuggestions/DescriptionSuggestion logic + auto-category in
Add/Edit deleted (quick description chips STAY — separate feature,
untouched); undo snackbar + DeletedSnapshot/restoreDeleted deleted,
deleteTransaction now returns void and delete is immediate after the
confirm dialog ("This cannot be undone."), transfer pair + Transfer
record still deleted together. Both Features switches deleted;
Features page now has only Hide balances. Stale prefs
feat_autocomplete/feat_undo_delete removed on init
(cleanRemovedFeaturePrefs). Tests: autocomplete test deleted, undo
test converted to delete test (single tx delete leaves others;
transfer pair + record deleted together), stale-prefs test extended,
Features widget test now 1 switch + removed names absent: 26/26,
analyze 0 errors/warnings (40 info). Build still held for auto
backup daily 11:55 PM with toggle.

Item 5 (Shawon Dec 14 5:48 AM): Home account cards slightly smaller —
too much empty space in the middle. AccountCardView height 136 -> 116
(shared with Accounts list, same component), padding 13 -> 11, gaps
tightened (amount line 30 -> 28, credit Limit line 14 -> 13, fixed
heights kept so hidden/visible never shifts). Width/icon/fonts
unchanged; Transactions move up 20dp. Widget test asserts 116dp card
height + credit-card Limit line fits.
Item 6 (Shawon Dec 14 5:50 AM): GitHub row removed from Settings
entirely; open_url MethodChannel deleted from MainActivity (unused).
"Profile & settings" renamed to "Settings" (page title; bottom nav is
icon-only, profile-circle icon kept). ProfilePage -> SettingsPage,
lib/pages_profile.dart -> lib/pages_settings.dart. Tests updated:
no GitHub row, title Settings, 8 chevrons.
Auto backup (planned v1.0.5, built): local only, no Drive. Daily
11:55 PM copy of xpense-db.isar to Android/data/com.shawon.xpense/
files/Xpense backups/xpense-auto-backup-YYYY-MM-DD.isar. NO
auto-deletion/pruning (Shawon correction Dec 14 5:52 AM): every daily
file kept indefinitely, manual delete only. Native: AlarmManager
(exact when canScheduleExactAlarms, else inexact allow-while-idle;
SCHEDULE_EXACT_ALARM + RECEIVE_BOOT_COMPLETED declared, boot receiver
reschedules), AutoBackupReceiver copies + reschedules next night.
Dart: lib/auto_backup.dart naming/slot/due logic, catch-up on app open
if last run predates most recent 23:55 slot, toggle in Settings >
Features (feat_auto_backup, default ON; off cancels alarm), last auto
backup time shown on Backup & restore page. Paths + last-run ms shared
via FlutterSharedPreferences. Limitations: exact-alarm grant not
requested in-app, so on Android 17 the alarm is likely inexact and may
fire some minutes late in doze (catch-up covers missed nights);
aggressive battery optimisation/force-stop can stop alarms until the
app is opened again; backups live in app external-files, so
uninstalling deletes them (manual Create backup share-sheet flow
unchanged for keeping a copy elsewhere). Tests: auto_backup_test
(naming, slot, due, perform keeps all files) + Features 2 switches +
toggle persistence: 30/30, analyze 0 errors/warnings (40 info).
pubspec 1.0.5+6, arm64 release xpense-clone-v1.0.5.apk + source zip.

## v1.0.6 (in progress, build held)
Item 1 (Shawon Dec 14 6:01 AM): negative amounts use an en dash
with spaces: "Tk – 4,000" instead of "Tk -4,000", everywhere.
Central money() in lib/state.dart ("$ – 50", "¥ – 50", trailing
symbol "– 50 ¥"); signedMoneyValue inherits it, net-positive keeps
"+ Tk 500"; Home big-number span renders "Tk – 4,000" (dash in the
big span). Positives unchanged. Tests updated (formatter USD/JPY/
fractional/signed + widget rows): 30/30, analyze 0 errors/warnings
(40 info). Build held for more items.
Item 2 (Shawon Dec 14 6:03 AM): account card "smaller, not thinner"
— v1.0.5 only cut height 136 -> 116 at full 78%-of-screen width, so
the Home card read thin/wide with an empty right side. Fix: Home
carousel card width cut to fixed 248dp (AccountCardView.homeWidth;
next card peeks more), height restored slightly 116 -> 120 for
proportion. Type/icon/amount/name fit, long names ellipsis as before,
hidden/visible fixed heights unchanged. Accounts list keeps
full-width rows (shared widget, height 120 there too) — Shawon's
screenshot was Home. Widget test asserts 248x120 card size.
Item 3 (Shawon Dec 14 6:05 AM): Settings rows serial-ordered by
title length small to big, Backup & restore forced last: Currency,
Features, App theme, Default account, Manage accounts, Manage
categories, Quick description chips, Backup & restore. Widget test
asserts row Y order.
Item 4 (Shawon Dec 14 6:08 AM): Home header — gap between "Total
balance" label and amount narrowed (eye/search IconButtons 48 ->
40dp constraints), amount line slightly bigger (big number/dots
45 -> 50sp, small "Tk" 19 -> 21sp), fixed balance block 56 -> 58dp
so hidden/visible still occupy identical space, no jump. Test
asserts 58dp block + equal Y positions both states.
Item 5 (Shawon Dec 14 6:13 AM, 9 light-theme screenshots): light
theme contrast fix. Periwinkle #B0C6FF as foreground on white is
1.70:1 and labelBlue #A8BEEB 1.87:1 — unreadable. New
XColors.lightAccent #1E448D (9.26:1 white, 8.28:1 #F0F2F8,
7.41:1 #DCE6FF) via xAccent()/xLabel() helpers (dark returns
periwinkle/labelBlue, dark theme unchanged); xNavInactive light
#5A6B8C (5.36:1 vs 4.31:1). Applied: Statistics/Accounts/
Settings/Budgets titles, Statistics + category-page amounts,
account-detail balance/link/category amounts, transaction-detail
amount + Edit outline, currency selected + search focus border,
manage categories/accounts icons, select-account selected border,
add/edit account+category icon-picker glyph, theme-picker icons +
radio ring, input focus borders, outline toggle chip border,
budget chips/progress, Features switch track (light: dark track,
white thumb), nav unselected + chevrons/drag handle, setup muted
text. Periwinkle remains filled background (cards, pills, buttons,
month pill, segmented) with onPeriwinkle text. Donut labels and
icon-circle glyphs already conditional. Contrast unit test +
light Statistics title widget test added.
Verification items 2-5: full flutter test 32/32 (30 + contrast +
light-title), analyze 0 errors/warnings (40 info). Note: killed
test runs left /tmp/xpense_test_* dirs filling the 512MB tmpfs,
causing 3 import-test copy failures; cleaned, reran green.
Build still held (pubspec 1.0.5+6).

Item 6 (Shawon Dec 14 6:14 AM): Home account cards were flush with
the bottom edge of the navy header; added 16dp space below the card
row inside the header so cards float inside the blue background
(both themes, header navy is same in light/dark).

Item 7 URGENT data-loss bug (Shawon Dec 14 6:23-6:24 AM): deleting
ONE transaction wiped ALL transactions (from Statistics Food page
and from Home; accounts remained). ROOT CAUSE: real original-app
data carries batchId == '' (EMPTY STRING) on every normal
transaction — verified on the merged backup: 496 txs, 1 distinct
batchId, the empty string shared by all. Earlier notes wrongly
called it a per-transaction uuid. _transferPair treated ">=2 txs
share a batchId" as a transfer pair, so the pair was the entire
database and deleteTransaction deleted all of it. Reproduced on a
backup copy: delete one -> count 0. FIX: a pair exists ONLY via a
Transfer record linking the transaction (empty/null batchId =
normal single tx; legs taken from the record's expense/income
links, hard-capped at 2). Shared-batchId inference removed forever.
New test/delete_regression_test.dart (4 tests): delete 1 of 30
empty-batchId txs across accounts/categories/months removes exactly
1, survivor links intact; real backup copy 496 -> 495; transfer
pair removes exactly 2 legs + record; deleteAccount removes only
its txs, deleteCategory keeps txs unlinked.
Verification items 6-7: full flutter test 36/36, analyze 0
errors/warnings (40 info). Build still held (pubspec 1.0.5+6).
Shawon's wiped data must be restored from his latest backup file
after installing the fixed build; do NOT delete anything in the
current v1.0.5 build.

## v1.0.6 (built Dec 14 morning)
Built without waiting for a second go-ahead: Shawon had asked for the delete-wipe fix (item 7) plus items 1-6. pubspec 1.0.6+7, flutter test 36/36, arm64 release xpense-clone-v1.0.6.apk + source zip in ~/workspace/your_files/. SHA-256 282b9e4add32f317f8263d5dc0687cc3e51277304c1f52c48d83655038cfbc35. After installing, restore latest backup to recover wiped data; verify delete-one on phone.

## v1.0.7 (built Dec 14 afternoon)
Item 1 (Shawon Dec 14 1:51 PM): Home header amount centred between
"Total balance" label and account cards — Align bottomLeft ->
centerLeft in the fixed 58dp block, spacer below 14 -> 13dp.
Measured gaps equal: label->amount 17dp == amount->cards 17dp
(widget test asserts within 1dp, visible + hidden states; keys
home-balance-label / home-balance-text added). Fonts, card size,
16dp floating bottom space unchanged; hidden/visible no jump.
Items 2-3 + corrections (Dec 14 1:53-1:55 PM): negative format
split by place. Central money() negative is now "Tk –4830" (en
dash attached to number, space after symbol; trailing symbol
"–50 ¥") — account cards, daily net totals ("Tk –663"),
select-account sheet, account detail balance + category amounts,
total balance big number ("Tk" + "–192"). Transaction rows use
new rowMoney(): "–76 Tk" expense, "+500 Tk" income (plus kept,
attached like the dash) — home/search/category/account
all-transactions via TransactionTile. Statistics category rows
also rowMoney ("–3289 Tk"). Statistics Total expense card
negative "Tk –16,185", Total income "Tk 11,355"; same applied to
account-detail Total income/expense cards for consistency.
Comma/decimal rules unchanged. NOT specified, kept Tk-first:
account-detail category amounts, category-page header total,
transaction detail amount ("Tk 76").
Item 4 (Dec 14 1:56 PM): two Home account cards fully visible, no
scrolling. Width computed from screen: (width - 18 left - 14 gap -
18 right) / 2 via AccountCardView.homeWidthFor (393dp -> 171.5dp),
height kept 120, carousel still scrolls for more accounts, Accounts
page full-width unchanged. Amount stays 24sp, FittedBox scaleDown
only for very large balances; account name one line ellipsis.
Widget test at 393dp asserts both cards inside viewport, second
card right edge at 375 (18dp right margin).
Item 5 (Dec 14 ~1:58 PM): Select currency light theme — selected
code (BDT) primary/black like USD/JPY, not blue; selection visible
via bolder weight (w600 vs w500). Dark theme keeps periwinkle.
Item 6 (Dec 14 1:58 PM): original light theme palette sampled
programmatically from 6 screenshots: card/primary blue #3A5CA4
(dominant colour, white text 6.47:1 AA), Home header + counts/total
cards pale lavender #F0F2FF, FAB #DDE2FF dark plus. Applied via
xPrimaryFill/xOnPrimaryFill: account cards (Home + Accounts),
FormButtons (Adjust balance, Close, Save...), SegmentedPill,
Statistics month pill + Expense pill (Income plain blue text, no
outline in light), type chips, theme radio, budget chips, light
ColorScheme primary. Home header pale with dark navy label/amount/
eye/search, cards float with pale space below. Dark theme unchanged;
amount formats unchanged (Tk –4830 / –76 Tk, not original decimals).
Build: pubspec 1.0.7+8, arm64 release to
~/workspace/your_files/xpense-clone-v1.0.7.apk + source zip.
Verified: flutter test 38/38, analyze 0 errors/warnings (40 info), APK 22,792,823 bytes SHA-256 3ebc1babcd21685bf6116f933bb782ebc8154df55536f023c199ff5d37d299d6, aapt2 com.shawon.xpense 1.0.7 versionCode 8 minSdk 24 targetSdk 36.

## v1.0.8 (built Dec 14 afternoon) — VOICE ENTRY EXPERIMENT
Shawon Dec 14 2:05 PM: speak "lunch category food expense fifty
taka" / "rickshaw category transportation expense fifty" and have
the transaction added. v1.0.7 is his everyday build; v1.0.8 is the
experiment on top of it (installs over, same data).
Design: mic button on Home above the + FAB, Settings -> Features
"Voice entry" toggle default ON (off removes the mic). Android
speech recognizer via speech_to_text 7.5.0 (RECORD_AUDIO permission
+ RecognitionService queries in manifest). Listening sheet shows
partial transcript live, English/Bangla toggle (remembered in
prefs); Bangla locale bn_BD/bn_IN used only if the phone's speech
service offers it, else a clear note + English fallback.
Parser lib/voice_parse.dart, pure Dart, 11 tests: amount digits
(incl. 50tk/tk50, commas, Bangla digits), English number words
(fifty, one hundred twenty, two thousand five hundred, 1.5
thousand, half lakh, fifty point five), Bangla transliteration
(ponchash, dui sho, pach hajar, ek hajar pach sho, khoroch, pelam),
type keywords (expense/spent/khoroch, income/received/pelam),
explicit "category X", fuzzy category match against the user's own
categories (transport -> Transportation), named/bare account match
else default account, description = remaining words. Currency-
adjacent amount wins over other numbers; no amount heard -> field
left empty for the user.
SAFETY: never auto-saves. Transcript opens "Confirm voice entry"
(the normal Add screen prefilled, banner shows what was heard);
nothing writes until Save. Recognizer unavailable / permission
denied -> clear message + Add manually / Try again. Schema
untouched, prefs only (feat_voice_entry, voice_locale).
Verification: flutter test 49/49 (38 + 11 parser), analyze 0
errors/warnings (41 info, same deprecated-material class).
DEVICE-UNTESTED: recognizer quality, Bangla locale availability
and permission flow on Shawon's phone are unverified; first mic
tap asks RECORD_AUDIO.

## Next build (unbuilt, held)
Item (Dec 14 3:45 PM, Statistics Aug-2026 screenshot): Total
expense card drops the – sign, label already says expense:
"Tk 10,289" positive. Same account-detail Total expense card.
Category rows keep "–5712 Tk". Build held for more points.
Item (Dec 14 3:46 PM, account-detail screenshot): Categories
amounts "Tk +600" / "Tk –600" (sign attached to number after
Tk+space), not "+ Tk 600" — new categorySignedMoney(). Applied
also to category-page header total for consistency. Daily net
totals unchanged ("+ Tk 500" positive / "Tk –663" negative).
Total expense card positive confirmed already done above.

## v1.0.9 (built Dec 14 afternoon)
Natural voice parsing (Shawon 3:48-3:50 PM): no robotic structure,
order-independent, Bangla script + mixed. Filler stripping, type
from verbs (paid/spent/khoroch/dilam vs received/pelam), category
inference dictionary (rickshaw->Transportation, lunch/tea->Food,
bazaar->Groceries, medicine->Health...) only when that category
exists in the user's list; explicit "category X" wins. Bangla
dictionary translates items/verbs to English description (চা ->
Tea), Bangla number words incl. glued hundreds (পাঁচশো=500,
দুইশো=200, বারোশো=1200 — glued forms were the failing Bangla test,
fixed Dec 14 resume). Confirm screen unchanged, never auto-saves.
Held items included: Total expense positive (Statistics +
account-detail), Categories "Tk +600"/"Tk –600" incl. category-page
header; daily totals unchanged.
Home cards (Shawon 3:52 PM): third card peeked 4dp because right
margin 18 > gap 14. Now left 18 / gap 14 / right 14, width from
LayoutBuilder available width: (available-28)/2, 173.5dp at 393dp.
Card 3 left edge == screen edge on any width; widget tests at
360/393/430 assert only two cards built at rest, card2 right ==
width-14, third start >= width, fling reveals third.
Verification: flutter test 54/54, analyze 0 errors/warnings (41 info).
APK ~/workspace/your_files/xpense-clone-v1.0.9.apk 22,858,999 bytes
SHA-256 caaf66be59172be92d47be0171f22ab9d2884c1363fdb452d1231f6eb24d8851,
aapt2 com.shawon.xpense 1.0.9 versionCode 10 minSdk 24 targetSdk 36.

## v1.0.10 (built Dec 14, 2026)
Quick chips carry a category (Shawon Dec 14 4:04 PM): tap fills
Description + Category, type follows category. Manage screen shows
each chip's category, tap to pick (None + expense/income lists),
new-chip flow has optional category selector. Storage prefs JSON
'descriptionChipsV2' [{label, categoryId}], legacy label list still
written/read (backward compatible), schema untouched. Legacy chips
auto-match: exact name (Food->Food, Tuition->Tuition), else voice
inference dictionary (Rickshaw->Transportation); unmatched none;
explicit None persists; deleted category resolves null, chip kept.
Account-detail Categories + category-page header flipped to row
style "+239,519 Tk" / "–119,432 Tk" (4:06 PM, replacing Tk +600).
Daily net totals flipped amount-first "–663 Tk" / "+500 Tk"
(4:06 PM) everywhere DateGroupHeader appears.
Comma rule reversed (4:07 PM): lakh/Indian grouping from 1,000 up
(1,000 / 4,860 / 10,000 / 1,10,000 / 3,51,605 / 1,19,432) in the
central money() formatter, so cards/rows/daily/statistics all match.

## v1.0.11 (built Dec 14, 2026)
URGENT voice regression fix: v1.0.10 sheet stuck on "wait for speak
now", nothing transcribed on Shawon's phone (status callback never
fires there). Fix: never gate on status — listen starts immediately
on sheet open, "Listening… speak now" cue after max ~800ms timer
regardless, onStatus only optional confirmation. initialize() and
locales() get timeouts (3s/2s) so neither can block listen().
mergeTranscript, pauseFor 5s, one auto-retry kept. Fallback: no
result/error within ~8s -> hint + Try again / Add manually.
Performance (Shawon 4:38 PM: startup 2-4s, save/delete lag):
root causes found — reload() did 6 sequential queries + TWO
sequential backlink loads PER transaction (~1000 awaits at 500 tx)
and ran after every save/delete; Home built ALL transaction
widgets/SVGs up front; balanceOf rescanned all transactions per
account per build; auto-backup setup blocked init. No google_fonts
(system Roboto already). Fixes: parallel queries, links resolved
from forward side (~20 loads, backlink values set in memory),
incremental in-memory save/delete/transfer/reorder (no reload),
cached balances, lazy SliverList Home rows, SVG precache of used
icons, backup/pref-cleanup deferred after load, prefs+dbDir parallel.
Delete confirmation toggle (Settings > Features, default ON):
OFF deletes a transaction immediately without dialog. Account,
category, budget and restore warnings always show.

## v1.0.12 (built Dec 14, 2026) — SYNCHRONOUS ISAR WRITES
Shawon's standing task: decrease lag to original Xpense 1.4.7 level.
Research proved the original uses synchronous Isar writes
(writeTxnSync/putSync/deleteSync/loadSync throughout its controllers),
in-memory lists mutated in place, lazy per-day ListView.builder, no
watch streams. v1.0.11 already matched in-memory incremental updates,
lazy rows, cached balances and parallel startup; the remaining gap was
async mutations (await db.writeTxn/put/delete + await link loads)
landing a frame+ after the tap.
Change: every mutation path now runs synchronously in the tap handler —
writeTxnSync/putSync/deleteSync/loadSync/saveSync/findAllSync/countSync
(isar_community 3.3.2). Data-layer methods keep their Future signatures
(callers/tests unchanged) but bodies complete before returning, so DB
write + in-memory update + notifyListeners land in the same frame.
Paths converted: saveTransaction/_putTxLinked, saveTransfer,
deleteTransaction/_transferPair/_unlinkTx, deleteAccount,
deleteCategory, saveBudget, reorderAccounts, reorderCategories,
seedIfEmpty, fixTransportaionCategory, plus new saveAccount/
saveCategory/saveUser/deleteBudget state methods replacing direct
async writes in pages (add/edit account, adjust-balance initial
balance, add/edit category, delete budget, theme, currency,
lastBackup, onboarding Cash account). Account/category/budget/user
edits and account/category deletes now also update in memory
incrementally — their full reload() calls were removed.
Stayed async (genuinely must): Isar.open, reload() full re-read
(startup/restore/seed), backup/restore/auto-backup file copies,
SharedPreferences, file picker/share, speech recognition.
Schema/link direction untouched (Account/Category.transactions forward,
Transaction backlinks). No UI/format/feature changes.
Delete-wipe fix preserved exactly: pair only via a Transfer record,
capped at 2 legs, empty batchId never grouped.
New test test/sync_write_test.dart pins the behaviour: save/edit-move/
transfer/reorder/delete/category-delete/account-delete are all visible
in DB + in-memory lists + balances + notify BEFORE the returned Future
is awaited.
Verification: flutter analyze 0 errors/warnings (39 info lints, same
deprecated-API class); flutter test -j 1: 63/63 passed (62 previous +
1 new), including import 496/496 links on a copy of the real merged
backup and delete regression 496 -> 495 on a copy (original backup
never modified).
APK ~/workspace/your_files/xpense-clone-v1.0.12.apk 22,990,111 bytes
SHA-256 4a71018d5f9908309cf0b4f622c86845d8d3ada696d4e2cf3e44d7cc6a695c3e,
aapt2 com.shawon.xpense versionName 1.0.12 versionCode 13 minSdk 24
targetSdk 36, arm64 release.
DEVICE-UNTESTED: whether save/delete now feels original-fast is
Shawon's phone test verdict (cold start, save, delete, mic from
v1.0.11 still to confirm too).

## v1.0.12 (built Dec 14, 2026) — two variants, same 1.0.12+13
Sync Isar writes like original (writeTxnSync/putSync/deleteSync/
loadSync; async only restore/backup/import/startup reload).
Voice cleanup (Shawon 5:00 PM screenshot): partials are cumulative
revisions, mergeTranscript now prefers longer single result, strips
uh/um + repeated-phrase stutter; parser consumes every category
marker incl fragments (cate/categ/trans/transport), last complete
wins, fuzzy title (riekshavara -> Rickshaw). Exact transcript test:
Rickshaw/Transportation/15 expense.
Delete-lag audit (v1.0.11 device: save <1s, delete 1-1.5s): causes
were dialog exit animation awaited before delete, async write, then
detail-page pop animation in series. Now optimistic: Confirm tap
runs sync delete + in-memory removal + notify + pops (dialog+page)
same frame; save pops without awaiting. Balance recompute O(500)
and transfer lookup (empty-batchId shortcut) were not costs; only
current tab builds (no IndexedStack); themes cached.
Size audit: v1.0.11 22.99MB vs original splits ~11.9MB total.
Clone libflutter 11.35MB + libapp 6.95MB uncompressed (original
11.1/7.9 — clone libapp smaller); extra ABIs libisar/libdartjni
armeabi+x86_64 ~2.5MB packaged despite arm64 target; classes.dex
0.91MB unminified; MaterialIcons already tree-shaken (16KB).
Shrink: ndk abiFilters arm64-v8a only, R8 minify + shrinkResources,
--obfuscate --split-debug-info. Irreducible: Flutter engine
libflutter ~11.3MB uncompressed (~4.5MB in APK) + libapp + libisar.
Variants (install over each other, same package/version):
-voice: voice cleanup included, speech_to_text, RECORD_AUDIO.
-novoice: voice_entry stub (voiceEnabled=false, no mic/toggle),
speech_to_text dep removed, RECORD_AUDIO + RecognitionService
queries removed from manifest. Built from a stripped copy of tree.

## v1.0.13 (built Dec 14, 2026) — fonts + heading alignment + voice reliability
Base font Google Sans (OFL) bundled subset woff2 Regular/Medium/Bold
(~80KB each), Roboto removed everywhere. Nothing NDot57 headings
only (~27KB subset, letters/punctuation only — no digits, so digits
fall back to Google Sans): account names (cards/list/detail/sheet),
Total balance label, AppBar titles, Statistics/Accounts/Settings/
Budgets/Transactions/Categories headings, sheet/dialog titles.
Never numbers/amounts, body, rows, buttons, inputs.
NDot is proprietary — personal use only, not for distribution.
Statistics/Accounts/Settings headings unified via TabHeading:
same inset (18,10,8,6), 48dp row, NDot 22sp (was 19, misaligned).
Voice variant: Bangla toggle removed (English only UI; parser
Bangla words remain). System English locale first, else en_US;
ListenMode.dictation, contextual phrases (categories/accounts/
taka...), partials + live sound-level bar, Done always usable,
empty final never finalizes, auto-retry x3 (no-match/timeout/busy/
client/network/silence) with cancel+backoff+reinitialize, error
shows actual error code. Novoise unchanged except fonts/headings.
Tests 66/66 both variants (incl. import 496/496, delete regression,
heading alignment), analyze 0 errors/warnings.

## v1.0.14 (built Dec 14, 2026) — Michroma headings + font import
Heading font Michroma (OFL, ~10KB subset, no digits) replaces
NDot everywhere headings were; NDot file removed. Google Sans
base stays; numbers Google Sans. Settings > Fonts: import
TTF/OTF for heading and/or body slot (copied to docs/fonts/,
FontLoader dynamic, paths in prefs, loaded before first frame,
invalid file keeps old font with error), reset each slot to
Michroma/Google Sans. Imported single weight serves all weights.
Statistics/Accounts/Settings TabHeading 22sp -> 25sp Michroma,
same aligned inset/row. Tests 66/66 both, analyze clean.

## v1.0.15 (built Dec 14, 2026) — Audiowide headings, novoice only
Heading font Audiowide Regular (OFL, Shawon's TTF subset to
letters/punctuation, no digits, ~6KB woff2) replaces Michroma;
Michroma file/refs removed, no other heading fonts. Google Sans
base stays; numbers Google Sans. Settings > Fonts import TTF/OTF
heading/body + reset kept (heading reset = Audiowide, body =
Google Sans). Novoice variant only this release.

## v1.0.16 (built Dec 14, 2026) — Audiowide actually renders + icon centered
Bug (Shawon): headings showed Google Sans, not Audiowide. Root
cause: bundled Audiowide subset was real WOFF2 (brotli), which
Flutter/Android cannot parse — silent fallback to Google Sans.
GoogleSans files were plain TTF despite .woff2 names, so body
worked. (NDot/Michroma subsets in v1.0.13/14 were also woff2,
so those headings likely never rendered either; old test only
checked the style string.) Fix: Audiowide subset from Shawon's
TTF as assets/fonts/Audiowide.ttf (letters/punctuation, no
digits), registered weights 400/500/700; GoogleSans renamed
.woff2 -> .ttf. Stale heading/body prefs naming old defaults
(Michroma/NDot/Roboto) or missing files are cleared on load.
Proof: glyph test loads shipped TTFs, "Statistics" width
Audiowide 134.4 vs GoogleSans 105.6 at 25sp; golden
test/goldens/heading_audiowide.png visually Audiowide.
Launcher icon: was default Flutter glyph, off-center
(margins 21/21/4/4 at xxxhdpi), no adaptive icon. Regenerated
all densities with glyph bbox centered (L=R, T=B within 1px),
legacy height 66% canvas, adaptive foreground (108dp base,
all densities) height 58% inside safe zone, black background,
mipmap-anydpi-v26 + roundIcon. Tests 68/68, analyze 0
errors/warnings. Novoice only.

## v1.0.17 (1.0.17+18)
- Old on-device voice gone (no speech_to_text remnants). API voice:
  Settings > Voice API (Gemini default gemini-2.5-flash, or
  OpenAI-compatible base URL + chat model, whisper-1 transcription),
  key stored locally masked, Test connection. Native MediaRecorder
  (AAC m4a) -> API with his categories/accounts -> JSON -> confirm
  screen, never auto-save. Bangla+English via API.
- Home-screen widget: balance + big mic, tap opens voice sheet.
  Balance synced on every state change.
- Audit fixes: edit amount no longer "24.0"; transfer-leg edit to
  Transfer blocked with guidance (delete + re-add).


## v1.0.18
- Widget: balance removed; mic, Add expense/income, Food/Rickshaw buttons.
- Voice API: date/time from speech (Bangla/English), multiple entries in one recording with Save-all confirm.

## v1.0.19
- Widget redesign: navy 24dp card, periwinkle circular mic with vector icon (no emoji), rounded-rectangle Add expense/income buttons (no stretched ovals), Food/Rickshaw chips with category vector icons.

## v1.0.20 (2026-12-14)
- Widget: rows/buttons use layout_weight so content fills the widget
  evenly at any height (no blank bottom); minHeight 176dp,
  targetCellHeight 2, maxResizeHeight 220dp. Remove/re-add existing
  widget if launcher kept the old tall size.
- Voice API profiles: ordered list (add/edit/delete/reorder) with
  presets Gemini, OpenAI, Grok/xAI (api.x.ai/v1), OpenRouter
  (openrouter.ai/api/v1, audio inline, needs audio-capable model),
  Custom OpenAI-compatible. Auto-switch on 401/403/404/408/429/5xx/
  network/timeout/quota; UI shows which API is used; all-fail summary.
  Old single config migrates to profile 1. Tests 74/74.
