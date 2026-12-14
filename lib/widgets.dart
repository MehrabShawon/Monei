import 'dart:io';
import 'dart:typed_data';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show FontLoader;
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'icons.dart';
import 'models.dart';
import 'state.dart';

// v1.0.16 fix: heading font must be TTF — the v1.0.13-15 subsets
// were real WOFF2, which Flutter/Android cannot parse, so headings
// silently fell back to Google Sans. (GoogleSans files were always
// plain TTF despite the old .woff2 names.)
// v1.0.15 fonts (Shawon Dec 14): Google Sans base everywhere,
// Audiowide (OFL) headings-only — account names, Total balance
// label, screen/section titles. Never numbers/amounts (bundled
// Audiowide subset has no digits, so digits fall back to base),
// never body/rows/buttons. Settings > Fonts can import a custom
// TTF/OTF for either slot; imported single weight serves all.
class XFonts {
  static String base = 'GoogleSans';
  static String heading = 'Audiowide';
  static String baseName = 'Google Sans';
  static String headingName = 'Audiowide';
  static final rev = ValueNotifier<int>(0);
  static int _seq = 0;

  static bool _validMagic(Uint8List b) {
    if (b.length < 4) return false;
    final m = String.fromCharCodes(b.sublist(0, 4));
    return m == 'OTTO' || m == 'true' || m == 'ttcf' ||
        (b[0] == 0 && b[1] == 1 && b[2] == 0 && b[3] == 0);
  }

  static Future<String> _load(Uint8List bytes, String slot) async {
    if (!_validMagic(bytes)) throw const FormatException('not a font');
    final family = 'Imported${slot}${_seq++}';
    final loader = FontLoader(family)
      ..addFont(Future.value(ByteData.view(bytes.buffer)));
    await loader.load();
    return family;
  }

  /// Load imported fonts saved from Settings > Fonts, before
  /// first frame. Any failure keeps the bundled default.
  static Future<void> loadSaved() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      for (final slot in ['Heading', 'Body']) {
        final path = prefs.getString('font_${slot.toLowerCase()}_path');
        final name = prefs.getString('font_${slot.toLowerCase()}_name');
        if (path == null) continue;
        // Stale pref naming a previous bundled default (Michroma/
        // NDot era) must not override the current default.
        const staleDefaults = {'Michroma', 'NDot', 'Nothing NDot',
          'NDot57', 'Roboto'};
        final f = File(path);
        if (staleDefaults.contains(name) || !await f.exists()) {
          await prefs.remove('font_${slot.toLowerCase()}_path');
          await prefs.remove('font_${slot.toLowerCase()}_name');
          continue;
        }
        final family = await _load(await f.readAsBytes(), slot);
        if (slot == 'Heading') { heading = family; headingName = name ?? 'Imported'; }
        else { base = family; baseName = name ?? 'Imported'; }
      }
    } catch (_) { /* defaults stay */ }
  }

  /// Pick + import a TTF/OTF for a slot. Returns null on success
  /// or cancel, else an error message (old font kept).
  static Future<String?> importFont(bool headingSlot) async {
    final slot = headingSlot ? 'Heading' : 'Body';
    try {
      final r = await FilePicker.platform.pickFiles(
          type: FileType.custom, allowedExtensions: ['ttf', 'otf']);
      final picked = r?.files.single;
      if (picked?.path == null) return null;
      final bytes = await File(picked!.path!).readAsBytes();
      final family = await _load(bytes, slot);
      final docs = await getApplicationDocumentsDirectory();
      final dir = Directory('${docs.path}/fonts');
      await dir.create(recursive: true);
      final ext = picked.extension?.toLowerCase() ?? 'ttf';
      final dest = File('${dir.path}/${slot.toLowerCase()}.$ext');
      await dest.writeAsBytes(bytes, flush: true);
      final name = picked.name.replaceAll(RegExp(r'\.(ttf|otf)$', caseSensitive: false), '');
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString('font_${slot.toLowerCase()}_path', dest.path);
      await prefs.setString('font_${slot.toLowerCase()}_name', name);
      if (headingSlot) { heading = family; headingName = name; }
      else { base = family; baseName = name; }
      rev.value++;
      return null;
    } catch (_) {
      return 'That file could not be loaded as a font. '
          'Your current font is unchanged.';
    }
  }

  static Future<void> reset(bool headingSlot) async {
    final slot = headingSlot ? 'heading' : 'body';
    final prefs = await SharedPreferences.getInstance();
    final path = prefs.getString('font_${slot}_path');
    await prefs.remove('font_${slot}_path');
    await prefs.remove('font_${slot}_name');
    if (path != null) { try { await File(path).delete(); } catch (_) {} }
    if (headingSlot) { heading = 'Audiowide'; headingName = 'Audiowide'; }
    else { base = 'GoogleSans'; baseName = 'Google Sans'; }
    rev.value++;
  }
}

/// Shared top heading for Statistics/Accounts/Settings (v1.0.13):
/// identical inset, row height, baseline and size on all three tabs
/// (they were misaligned: different paddings, Settings had no icon
/// row). Audiowide 25sp.
class TabHeading extends StatelessWidget {
  final String title; final Widget? trailing;
  const TabHeading(this.title, {super.key, this.trailing});
  @override Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(18, 10, 8, 6),
    child: SizedBox(height: 48, child: Row(children: [
      Expanded(child: Text(title, style: TextStyle(
          fontFamily: XFonts.heading, fontFamilyFallback: [XFonts.base],
          fontSize: 25, height: 1.0, fontWeight: FontWeight.w500,
          color: xLabel(context)))),
      if (trailing != null) trailing!,
    ])));
}

// Palette sampled programmatically from Shawon's screenshots of the original
// app (dark theme, 982px wide): dominant colours per screen.
class XColors {
  static const headerNavy = Color(0xFF0C1B38);
  static const periwinkle = Color(0xFFB0C6FF);
  static const onPeriwinkle = Color(0xFF062C6B);
  static const fabBlue = Color(0xFF1E448D);
  // Fixed deep shade of periwinkle (FAB, light-theme primary/nav).
  static const deepBlue = Color(0xFF0032B5);
  static const iconCircle = Color(0xFF0E2245);
  static const cardGrey = Color(0xFF131419); // manage cards + segment track
  static const statsCard = Color(0xFF3B4662); // statistics income/expense
  static const detailCard = Color(0xFF060E1B); // transaction detail card
  static const inputBorder = Color(0xFF303645);
  static const labelBlue = Color(0xFFA8BEEB);
  static const muted = Color(0xFF8E9BB8); // subtitles, times, daily totals
  static const navInactive = Color(0xFF6B7A99);
  // Light-theme accent TEXT/icon colour (v1.0.6 item 5): periwinkle
  // on white is 1.70:1, unreadable. #1E448D is 9.26:1 on white,
  // 8.28:1 on #F0F2F8, 7.41:1 on #DCE6FF (WCAG AA/AAA). Periwinkle
  // stays a filled background with onPeriwinkle text.
  static const lightAccent = Color(0xFF1E448D);
  // Original light theme, sampled programmatically from Shawon's
  // Dec 14 screenshots (v1.0.7 item 6): account cards / primary fills
  // solid medium-dark blue #3A5CA4 (white text 6.47:1), Home header
  // and counts/total cards pale lavender #F0F2FF, FAB #DDE2FF.
  static const lightCardBlue = Color(0xFF3A5CA4);
  static const lightHeader = Color(0xFFF0F2FF);
  static const lightFab = Color(0xFFDDE2FF);
  static const donut = <Color>[
    Color(0xFFFEC107),
    Color(0xFF4CAF50),
    Color(0xFFFF9700),
    Color(0xFFEA1E63),
    Color(0xFF9C27B0),
    Color(0xFF2196F3),
    Color(0xFF009688),
    Color(0xFFFF5722),
    Color(0xFF795548),
    Color(0xFF607D8B),
    Color(0xFFCDDC39),
    Color(0xFF673AB7),
  ];
}

bool xDark(BuildContext c) => Theme.of(c).brightness == Brightness.dark;
Color xMuted(BuildContext c) =>
    xDark(c) ? XColors.muted : const Color(0xFF5A6B8C);
/// Accent foreground: periwinkle on dark, dark blue on light.
Color xAccent(BuildContext c) =>
    xDark(c) ? XColors.periwinkle : XColors.lightAccent;
/// Label/title foreground: labelBlue on dark, dark blue on light
/// (labelBlue on white is 1.87:1).
Color xLabel(BuildContext c) =>
    xDark(c) ? XColors.labelBlue : XColors.lightAccent;
/// Inactive nav/chevron: navInactive on white is 4.31:1; light uses
/// the muted shade at 5.36:1.
Color xNavInactive(BuildContext c) =>
    xDark(c) ? XColors.navInactive : const Color(0xFF5A6B8C);
/// Primary filled surface (account cards, buttons, selected pills):
/// periwinkle with dark text on dark, sampled dark blue with white
/// text on light (original light theme, v1.0.7 item 6).
Color xPrimaryFill(BuildContext c) =>
    xDark(c) ? XColors.periwinkle : XColors.lightCardBlue;
Color xOnPrimaryFill(BuildContext c) =>
    xDark(c) ? XColors.onPeriwinkle : Colors.white;
Color xCardGrey(BuildContext c) =>
    xDark(c) ? XColors.cardGrey : const Color(0xFFF0F2F8);

class IconAvatar extends StatelessWidget {
  final String icon;
  final double size;
  final Color? bg;
  final Color? fg;
  const IconAvatar(this.icon, {super.key, this.size = 40, this.bg, this.fg});
  @override
  Widget build(BuildContext context) {
    final dark = xDark(context);
    return Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: bg ?? (dark ? XColors.iconCircle : const Color(0xFFDCE6FF))),
        child: Center(
            child: XIcon(icon,
                color: fg ?? (dark ? XColors.periwinkle : XColors.onPeriwinkle),
                size: size * 0.52)));
  }
}

class AppTextField extends StatelessWidget {
  final TextEditingController controller;
  final String label;
  final String? hint;
  final TextInputType? keyboard;
  final String? prefix;
  final int maxLines;
  final ValueChanged<String>? onChanged;
  const AppTextField(
      {super.key,
      required this.controller,
      required this.label,
      this.hint,
      this.keyboard,
      this.prefix,
      this.maxLines = 1,
      this.onChanged});
  @override
  Widget build(BuildContext context) => Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(label,
            style: TextStyle(
                fontSize: 13.5,
                color:
                    xDark(context) ? XColors.labelBlue : XColors.onPeriwinkle)),
        const SizedBox(height: 8),
        TextField(
            controller: controller,
            keyboardType: keyboard,
            maxLines: maxLines,
            onChanged: onChanged,
            style: const TextStyle(fontSize: 15),
            decoration: InputDecoration(
              hintText: hint ?? 'Enter ${label.toLowerCase()}',
              hintStyle: TextStyle(
                  color: xMuted(context).withValues(alpha: 0.75), fontSize: 15),
              prefixText: prefix,
              contentPadding:
                  const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
              enabledBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(10),
                  borderSide: BorderSide(
                      color: xDark(context)
                          ? XColors.inputBorder
                          : const Color(0xFFB9C4DC))),
              focusedBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(10),
                  borderSide:
                      BorderSide(color: xAccent(context), width: 1.4)),
            )),
      ]));
}

/// Outlined selector field styled like the original's Category/Account fields.
class SelectorField extends StatelessWidget {
  final String label;
  final String? value;
  final String hint;
  final VoidCallback onTap;
  const SelectorField(
      {super.key,
      required this.label,
      required this.value,
      required this.hint,
      required this.onTap});
  @override
  Widget build(BuildContext context) => Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(label,
            style: TextStyle(
                fontSize: 13.5,
                color:
                    xDark(context) ? XColors.labelBlue : XColors.onPeriwinkle)),
        const SizedBox(height: 8),
        InkWell(
            onTap: onTap,
            borderRadius: BorderRadius.circular(10),
            child: Container(
                height: 50,
                padding: const EdgeInsets.symmetric(horizontal: 16),
                alignment: Alignment.centerLeft,
                decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(
                        color: xDark(context)
                            ? XColors.inputBorder
                            : const Color(0xFFB9C4DC))),
                child: Text(value ?? hint,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                        fontSize: 15,
                        color: value == null
                            ? xMuted(context).withValues(alpha: 0.75)
                            : null)))),
      ]));
}

class FormButton extends StatelessWidget {
  final String label;
  final VoidCallback? onPressed;
  const FormButton(this.label, this.onPressed, {super.key});
  @override
  Widget build(BuildContext context) => SizedBox(
      width: double.infinity,
      height: 50,
      child: FilledButton(
          onPressed: onPressed,
          style: FilledButton.styleFrom(
              backgroundColor: xPrimaryFill(context),
              foregroundColor: xOnPrimaryFill(context),
              elevation: 0,
              shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(10))),
          child: Text(label,
              style: const TextStyle(
                  fontSize: 15.5, fontWeight: FontWeight.w500))));
}

/// Original segmented pill: dark track, periwinkle selected pill, dark text.
class SegmentedPill extends StatelessWidget {
  final List<(String, String)> options; // (value, label)
  final String selected;
  final ValueChanged<String> onChanged;
  const SegmentedPill(
      {super.key,
      required this.options,
      required this.selected,
      required this.onChanged});
  @override
  Widget build(BuildContext context) => Container(
      height: 46,
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
          color: xCardGrey(context), borderRadius: BorderRadius.circular(28)),
      child: Row(children: [
        for (final o in options)
          Expanded(
              child: GestureDetector(
                  onTap: () => onChanged(o.$1),
                  child: Container(
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                          color: selected == o.$1
                              ? xPrimaryFill(context)
                              : Colors.transparent,
                          borderRadius: BorderRadius.circular(25)),
                      child: Text(o.$2,
                          style: TextStyle(
                              fontSize: 15,
                              color: selected == o.$1
                                  ? xOnPrimaryFill(context)
                                  : (xDark(context)
                                      ? XColors.labelBlue
                                      : XColors.onPeriwinkle))))))
      ]));
}

/// [onConfirm] runs synchronously on the Confirm tap, BEFORE the
/// dialog route pops — so the action (e.g. delete + leaving the
/// detail page) lands in the same frame instead of after the dialog
/// exit animation (v1.0.12 delete-lag audit). If [onConfirm] pops a
/// route itself, that pop removes the dialog and this function's
/// pop then removes the page beneath, both in the same frame.
Future<bool> confirmDialog(BuildContext context, String title, String body,
    {void Function()? onConfirm}) async {
  final r = await showDialog<bool>(
      context: context,
      builder: (_) =>
          AlertDialog(title: Text(title, style: TextStyle(fontFamily: XFonts.heading, fontFamilyFallback: [XFonts.base])), content: Text(body), actions: [
            TextButton(
                onPressed: () => Navigator.pop(context, false),
                child: const Text('Cancel')),
            FilledButton(
                onPressed: () { onConfirm?.call(); Navigator.pop(context, true); },
                child: const Text('Confirm'))
          ]));
  return r ?? false;
}

void snack(BuildContext context, String msg) =>
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));

/// "1 transaction" / "5 transactions".
String txCountLabel(int n) => '$n transaction${n == 1 ? '' : 's'}';

String dateLabel(DateTime d) {
  final now = DateTime.now();
  final today = DateTime(now.year, now.month, now.day);
  final day = DateTime(d.year, d.month, d.day);
  if (day == today) return 'Today';
  if (day == today.subtract(const Duration(days: 1))) return 'Yesterday';
  const months = [
    'Jan',
    'Feb',
    'Mar',
    'Apr',
    'May',
    'Jun',
    'Jul',
    'Aug',
    'Sep',
    'Oct',
    'Nov',
    'Dec'
  ];
  return '${d.day.toString().padLeft(2, '0')}-${months[d.month - 1]}-${d.year}';
}

String timeLabel(DateTime d) {
  final h = d.hour % 12 == 0 ? 12 : d.hour % 12;
  return '$h:${d.minute.toString().padLeft(2, '0')} ${d.hour >= 12 ? 'PM' : 'AM'}';
}

/// Transaction-row amount: "–76 Tk" / "+500 Tk" (v1.0.7 item 3).
String signedMoney(AppState state, Transaction t) =>
    state.rowMoney(t.type == 'income' ? t.amount : -t.amount);

class TransactionTile extends StatelessWidget {
  final AppState state;
  final Transaction t;
  final VoidCallback? onTap;
  const TransactionTile(
      {super.key, required this.state, required this.t, this.onTap});
  @override
  Widget build(BuildContext context) {
    return InkWell(
        onTap: onTap,
        child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 7),
            child: Row(children: [
              IconAvatar(
                  t.category.value?.icon ??
                      (t.type == 'transfer' ? 'transfer' : 'other'),
                  size: 40),
              const SizedBox(width: 14),
              Expanded(
                  child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                    Text(
                        t.description.isEmpty
                            ? (t.category.value?.name ?? 'Transaction')
                            : t.description,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontSize: 15.5)),
                    const SizedBox(height: 2),
                    Text(t.account.value?.name ?? '',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(fontSize: 12, color: xMuted(context))),
                  ])),
              const SizedBox(width: 10),
              Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
                Text(signedMoney(state, t),
                    style: const TextStyle(fontSize: 15.5)),
                const SizedBox(height: 2),
                Text(timeLabel(t.creationDate),
                    style: TextStyle(fontSize: 11, color: xMuted(context))),
              ]),
            ])));
  }
}

/// Date group header: label, divider line, daily net total on the right.
class DateGroupHeader extends StatelessWidget {
  final AppState state;
  final String label;
  final double net;
  const DateGroupHeader(
      {super.key, required this.state, required this.label, required this.net});
  @override
  Widget build(BuildContext context) => Padding(
      padding: const EdgeInsets.fromLTRB(18, 12, 18, 4),
      child: Row(children: [
        Text(label,
            style: TextStyle(
                fontSize: 12,
                color: xDark(context) ? Colors.white70 : Colors.black87)),
        const SizedBox(width: 12),
        Expanded(
            child: Divider(
                color: xDark(context)
                    ? const Color(0xFF2A2E3A)
                    : const Color(0xFFD5DBEA),
                height: 1)),
        const SizedBox(width: 12),
        Text(state.signedMoneyValue(net),
            style: TextStyle(fontSize: 12, color: xMuted(context))),
      ]));
}

/// Flattened grouped rows for lazy SliverList.builder (v1.0.11 perf:
/// Home previously built every transaction widget + SVG up front).
/// Each entry is either a (label, net) header record or a Transaction.
List<Object> groupedRows(List<Transaction> txs) {
  final nets = <String, double>{};
  for (final t in txs) {
    final k = dateLabel(t.creationDate);
    nets[k] = (nets[k] ?? 0) + (t.type == 'income' ? t.amount : -t.amount);
  }
  final out = <Object>[];
  String? last;
  for (final t in txs) {
    final label = dateLabel(t.creationDate);
    if (label != last) {
      last = label;
      out.add((label, nets[label] ?? 0.0));
    }
    out.add(t);
  }
  return out;
}

List<Widget> groupedTransactions(BuildContext context, AppState state,
    List<Transaction> txs, void Function(Transaction) onTap) {
  final out = <Widget>[];
  String? last;
  // daily net totals
  final nets = <String, double>{};
  for (final t in txs) {
    final k = dateLabel(t.creationDate);
    nets[k] = (nets[k] ?? 0) + (t.type == 'income' ? t.amount : -t.amount);
  }
  for (final t in txs) {
    final label = dateLabel(t.creationDate);
    if (label != last) {
      last = label;
      out.add(
          DateGroupHeader(state: state, label: label, net: nets[label] ?? 0));
    }
    out.add(TransactionTile(state: state, t: t, onTap: () => onTap(t)));
  }
  return out;
}

/// Periwinkle account card (home carousel + Accounts list).
class AccountCardView extends StatelessWidget {
  /// Card height: 136 -> 116 (v1.0.5 item 5) read as thin/wide, so
  /// v1.0.6 item 2 cuts the WIDTH instead and restores a little height
  /// for proportion. Home carousel uses both values; the Accounts list
  /// keeps full-width rows at this height.
  static const double height = 120;
  /// Home carousel geometry (v1.0.7 item 4, refined v1.0.9): exactly
  /// two cards fill the screen width, third card NOT visible at rest.
  /// Left margin 18 (aligns with "Total balance"), gap 14, right
  /// margin 14. The right margin must not exceed the gap, otherwise
  /// the third card peeks in by (rightMargin - gap) — that was the
  /// v1.0.7 bug (18 - 14 = 4dp sliver visible). With margin == gap,
  /// card 3's left edge lands exactly on the screen edge on ANY
  /// width: 18 + 2w + 2*14 = screenWidth. Cards are 2dp wider than
  /// v1.0.7 (393dp phone -> 173.5dp). Scrolling right-to-left reveals
  /// further accounts. Accounts list keeps full-width rows.
  static const double homeLeftMargin = 18;
  static const double homeGap = 14;
  static const double homeRightMargin = 14;
  /// Width from the carousel's own available width (LayoutBuilder),
  /// so any device/foldable/window size fits exactly two cards.
  static double homeWidthForAvailable(double availableWidth) =>
      (availableWidth - homeGap - homeRightMargin) / 2;
  static double homeWidthFor(double screenWidth) =>
      homeWidthForAvailable(screenWidth - homeLeftMargin);
  final AppState state;
  final Account account;
  final VoidCallback? onTap;
  const AccountCardView(
      {super.key, required this.state, required this.account, this.onTap});
  @override
  Widget build(BuildContext context) {
    final bal = state.balanceOf(account);
    final isCredit = account.type.toLowerCase().contains('credit');
    return InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(18),
        child: Container(
            height: height,
            padding: const EdgeInsets.fromLTRB(16, 11, 16, 11),
            decoration: BoxDecoration(
                color: xPrimaryFill(context),
                borderRadius: BorderRadius.circular(18)),
            child:
                Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                Expanded(
                    child: Text(account.type,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                            fontSize: 13.5, color: xOnPrimaryFill(context)))),
                XIcon(account.icon, color: xOnPrimaryFill(context), size: 24),
              ]),
              const SizedBox(height: 2),
              // Fixed-height amount line: masked dots take the same space
              // as the visible balance, nothing inside the card shifts.
              SizedBox(
                  height: 28,
                  child: Align(
                      alignment: Alignment.centerLeft,
                      // Scale down only if a large balance would not fit
                      // the narrower two-across home card; typical amounts
                      // (Tk –4830) stay at the full 24sp.
                      child: FittedBox(
                          fit: BoxFit.scaleDown,
                          alignment: Alignment.centerLeft,
                          child: Text(
                              state.balanceText(state.money(bal).trim()),
                              maxLines: 1,
                              style: TextStyle(
                                  fontSize: 24,
                                  height: 1.0,
                                  fontWeight: FontWeight.w400,
                                  color: xOnPrimaryFill(context)))))),
              if (isCredit)
                SizedBox(
                    height: 13,
                    child: Align(
                        alignment: Alignment.centerLeft,
                        child: Text(
                            state.balancesHidden
                                ? 'Limit ••••'
                                : 'Limit ${state.money(account.initialBalance).trim()}',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                                fontSize: 11,
                                height: 1.0,
                                color: xOnPrimaryFill(context))))),
              const Spacer(),
              Text(account.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontFamily: XFonts.heading,
                      fontFamilyFallback: [XFonts.base],
                      fontSize: 15.5, color: xOnPrimaryFill(context))),
            ])));
  }
}

/// Blue rounded-square FAB as on original home.
Widget xFab(BuildContext context, VoidCallback onPressed) => SizedBox(
    width: 52,
    height: 52,
    child: FloatingActionButton(
        onPressed: onPressed,
        // Dark: deep blue/white. Light (original): pale lavender
        // #DDE2FF with dark navy plus (v1.0.7 item 6).
        backgroundColor:
            xDark(context) ? XColors.deepBlue : XColors.lightFab,
        foregroundColor:
            xDark(context) ? Colors.white : XColors.onPeriwinkle,
        elevation: 4,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
        child: const Icon(Icons.add, size: 26)));

/// Picker sheets (Shawon's improvement, Dec 14): 3 options per row, big
/// icon circles, grid shifted down into right-thumb reach instead of
/// hugging the top of the sheet with empty space below.
Future<Account?> selectAccountModal(BuildContext context, AppState state,
    {String title = 'Select account', int? selectedId}) {
  // List format (Shawon, Dec 14): bigger bold money, smaller regular
  // account names, no overlap for long names. Category sheet is the
  // 3-per-row grid; this one stays a list. Items 9-10 (v1.0.3): no
  // wasted space under the title, sheet height fits content, and each
  // account sits on its own background card with a clear gap.
  return showModalBottomSheet<Account>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (sheetContext) {
        final dark = xDark(sheetContext);
        return SafeArea(
            child: ConstrainedBox(
                constraints: BoxConstraints(
                    maxHeight: MediaQuery.of(sheetContext).size.height * 0.85),
                child: Column(mainAxisSize: MainAxisSize.min, children: [
                  Padding(
                      padding: const EdgeInsets.fromLTRB(18, 4, 18, 10),
                      child: Align(
                          alignment: Alignment.centerLeft,
                          child: Text(title,
                              style: TextStyle(fontFamily: XFonts.heading,
                                  fontFamilyFallback: [XFonts.base],
                                  fontSize: 17, fontWeight: FontWeight.w500)))),
                  Flexible(
                      child: ListView.builder(
                          shrinkWrap: true,
                          padding: const EdgeInsets.fromLTRB(18, 0, 18, 18),
                          itemCount: state.accounts.length,
                          itemBuilder: (_, i) {
                            final a = state.accounts[i];
                            final bal = state.balanceOf(a);
                            final selected = a.id == selectedId;
                            return Padding(
                                padding: EdgeInsets.only(
                                    bottom: i == state.accounts.length - 1
                                        ? 0
                                        : 10),
                                child: Material(
                                    color: dark
                                        ? XColors.headerNavy
                                        : const Color(0xFFF0F2F8),
                                    borderRadius: BorderRadius.circular(16),
                                    child: InkWell(
                                        onTap: () => Navigator.pop(context, a),
                                        borderRadius: BorderRadius.circular(16),
                                        child: Container(
                                            padding: const EdgeInsets.symmetric(
                                                horizontal: 14, vertical: 12),
                                            decoration: BoxDecoration(
                                                borderRadius:
                                                    BorderRadius.circular(16),
                                                border: selected
                                                    ? Border.all(
                                                        color: xAccent(sheetContext),
                                                        width: 1.4)
                                                    : null),
                                            child: Row(children: [
                                              IconAvatar(a.icon, size: 44),
                                              const SizedBox(width: 14),
                                              Expanded(
                                                  child: Column(
                                                      crossAxisAlignment:
                                                          CrossAxisAlignment
                                                              .start,
                                                      children: [
                                                    Text(a.name,
                                                        maxLines: 2,
                                                        overflow: TextOverflow
                                                            .ellipsis,
                                                        style: TextStyle(
                                                            fontFamily: XFonts.heading,
                                                            fontFamilyFallback: [XFonts.base],
                                                            fontSize: 15,
                                                            fontWeight:
                                                                FontWeight
                                                                    .w400)),
                                                    const SizedBox(height: 2),
                                                    Text(a.type,
                                                        maxLines: 1,
                                                        overflow: TextOverflow
                                                            .ellipsis,
                                                        style: TextStyle(
                                                            fontSize: 12,
                                                            color: xMuted(
                                                                sheetContext))),
                                                  ])),
                                              const SizedBox(width: 12),
                                              SizedBox(
                                                  width: 118,
                                                  child: FittedBox(
                                                      fit: BoxFit.scaleDown,
                                                      alignment:
                                                          Alignment.centerRight,
                                                      child: Text(
                                                          state.balanceText(state.money(bal).trim()),
                                                          maxLines: 1,
                                                          textAlign:
                                                              TextAlign.right,
                                                          style: const TextStyle(
                                                              fontSize: 18,
                                                              fontWeight:
                                                                  FontWeight
                                                                      .w700)))),
                                            ])))));
                          })),
                ])));
      });
}

Future<Category?> selectCategoryModal(
    BuildContext context, AppState state, String type) {
  final cats = state.categories.where((c) => c.type == type).toList();
  // Item 11 (v1.0.3): compact sheet — height fits content, title close
  // above the grid, small bottom padding, no dead space top/bottom.
  // 3-per-row big icons kept; scrolls only if many categories.
  return showModalBottomSheet<Category>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (sheetContext) => SafeArea(
          child: ConstrainedBox(
              constraints: BoxConstraints(
                  maxHeight: MediaQuery.of(sheetContext).size.height * 0.85),
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                Padding(
                    padding: EdgeInsets.fromLTRB(18, 4, 18, 10),
                    child: Align(
                        alignment: Alignment.centerLeft,
                        child: Text('Select category',
                            style: TextStyle(fontFamily: XFonts.heading,
                                fontFamilyFallback: [XFonts.base],
                                fontSize: 17, fontWeight: FontWeight.w500)))),
                Flexible(
                    child: GridView.builder(
                        shrinkWrap: true,
                        padding: const EdgeInsets.fromLTRB(18, 0, 18, 18),
                        gridDelegate:
                            const SliverGridDelegateWithFixedCrossAxisCount(
                                crossAxisCount: 3,
                                mainAxisSpacing: 18,
                                crossAxisSpacing: 12,
                                childAspectRatio: 0.9),
                        itemCount: cats.length,
                        itemBuilder: (_, i) => InkWell(
                            onTap: () => Navigator.pop(context, cats[i]),
                            borderRadius: BorderRadius.circular(16),
                            child: Column(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  IconAvatar(cats[i].icon, size: 64),
                                  const SizedBox(height: 8),
                                  Text(cats[i].name,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      textAlign: TextAlign.center,
                                      style: const TextStyle(fontSize: 14)),
                                ])))),
              ]))));
}
