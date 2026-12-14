import 'dart:math';
import 'package:flutter/material.dart';
import 'models.dart';
import 'pages_accounts.dart';
import 'pages_transactions.dart';
import 'state.dart';
import 'voice_entry.dart';
import 'widgets.dart';

class DashboardPage extends StatelessWidget {
  final AppState state; const DashboardPage(this.state, {super.key});
  @override Widget build(BuildContext context) =>
      AnimatedBuilder(animation: state, builder: (context, _) => _build(context));
  Widget _build(BuildContext context) {
    final dark = xDark(context);
    final total = state.totalBalance;
    final sym = state.currencySymbol.trim();
    final num = state.money(total.abs()).replaceAll(sym, '').trim();
    return Scaffold(
      body: CustomScrollView(slivers: [
        SliverToBoxAdapter(child: Column(children: [
        // Navy header band: total balance + horizontal account cards
        Container(color: dark ? XColors.headerNavy : XColors.lightHeader,
          padding: EdgeInsets.fromLTRB(18, MediaQuery.of(context).padding.top + 2, 0, 0),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              Expanded(child: Text('Total balance',
                  key: const Key('home-balance-label'),
                  style: TextStyle(fontFamily: XFonts.heading, fontFamilyFallback: [XFonts.base], fontSize: 15.5,
                      color: dark ? const Color(0xFFD6E0F5) : XColors.headerNavy))),
              // Privacy eye (idea 7): only when the feature is on.
              if (state.featHideBalances)
                IconButton(
                  padding: EdgeInsets.zero,
                  constraints: const BoxConstraints(minWidth: 40, minHeight: 40),
                  icon: Icon(state.balancesHidden
                      ? Icons.visibility_off_outlined
                      : Icons.visibility_outlined,
                      color: dark ? Colors.white : XColors.headerNavy, size: 23),
                  tooltip: state.balancesHidden ? 'Show balances' : 'Hide balances',
                  onPressed: () =>
                      state.setBalancesHidden(!state.balancesHidden)),
              IconButton(padding: EdgeInsets.zero,
                constraints: const BoxConstraints(minWidth: 40, minHeight: 40),
                icon: Icon(Icons.search,
                    color: dark ? Colors.white : XColors.headerNavy, size: 24),
                onPressed: () => Navigator.push(context,
                    MaterialPageRoute(builder: (_) => SearchTransactionsPage(state)))),
              const SizedBox(width: 6),
            ]),
            // Fixed-height balance block: hidden dots and the visible big
            // number occupy exactly the same space, so the account cards
            // and transactions below never jump when toggling the eye.
            // Amount is centred in the block so the gap above it (to the
            // "Total balance" label) equals the gap below it (to the
            // account cards) — v1.0.7 item 1.
            Padding(padding: const EdgeInsets.only(right: 18),
              child: SizedBox(
                key: const Key('home-balance-amount'),
                height: 58,
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: state.balancesHidden
                    ? Text('••••',
                        key: Key('home-balance-text'),
                        style: TextStyle(fontSize: 50, height: 1.0,
                            letterSpacing: 2,
                            fontWeight: FontWeight.w400,
                            color: dark ? const Color(0xFFD6E0F5) : XColors.headerNavy))
                    : RichText(key: const Key('home-balance-text'),
                        text: TextSpan(children: [
                        TextSpan(text: '$sym ',
                            style: TextStyle(fontSize: 21,
                                color: dark ? const Color(0xFFD6E0F5) : XColors.headerNavy)),
                        TextSpan(text: '${total < 0 ? '–' : ''}${num.replaceAll(RegExp(r'\.\d+$'), '')}',
                            style: TextStyle(fontSize: 50, height: 1.0,
                                fontWeight: FontWeight.w400,
                                color: dark ? const Color(0xFFD6E0F5) : XColors.headerNavy)),
                      ])),
                ),
              )),
            // Tuned so label->amount gap == amount->cards gap.
            const SizedBox(height: 13),
            SizedBox(key: const Key('home-account-cards'),
              height: AccountCardView.height, child: state.accounts.isEmpty
              ? Center(child: Text('No accounts yet', style: TextStyle(color: dark ? Colors.white70 : XColors.headerNavy)))
              // LayoutBuilder: card width derives from the carousel's
              // actual available width on this device, so exactly two
              // cards fill it and the third starts off-screen (v1.0.9).
              : LayoutBuilder(builder: (context, constraints) =>
                  ListView.builder(scrollDirection: Axis.horizontal,
                  // End padding 4 + last item's 14 gap = 18 end margin
                  // when scrolled fully to the last card.
                  padding: const EdgeInsets.only(right: 4),
                  itemCount: state.accounts.length,
                  itemBuilder: (_, i) => Padding(
                    padding: const EdgeInsets.only(
                        right: AccountCardView.homeGap),
                    child: SizedBox(
                      width: AccountCardView.homeWidthForAvailable(
                          constraints.maxWidth),
                      child: AccountCardView(state: state, account: state.accounts[i],
                        onTap: () => Navigator.push(context,
                            MaterialPageRoute(builder: (_) => AccountDetailPage(state, state.accounts[i]))))))))),
            // Breathing room below the cards so they float inside the
            // navy header instead of sitting flush on its bottom edge.
            const SizedBox(height: 16),
          ])),
        Padding(padding: EdgeInsets.fromLTRB(18, 14, 18, 0),
          child: Align(alignment: Alignment.centerLeft,
            child: Text('Transactions', style: TextStyle(fontFamily: XFonts.heading, fontFamilyFallback: [XFonts.base], fontSize: 18, fontWeight: FontWeight.w400)))),
        if (state.transactions.isEmpty)
          const Padding(padding: EdgeInsets.all(32), child: Center(child: Text('No transactions yet'))),
        ])),
        // Lazy rows (v1.0.11): only visible transactions/SVGs build.
        Builder(builder: (context) {
          final rows = groupedRows(state.transactions);
          return SliverList.builder(
            itemCount: rows.length,
            itemBuilder: (context, i) {
              final r = rows[i];
              if (r is (String, double)) {
                return DateGroupHeader(state: state, label: r.$1, net: r.$2);
              }
              final t = r as Transaction;
              return TransactionTile(state: state, t: t,
                  onTap: () => Navigator.push(context,
                      MaterialPageRoute(builder: (_) =>
                          TransactionDetailPage(state, t))));
            },
          );
        }),
        const SliverToBoxAdapter(child: SizedBox(height: 76)),
      ]),
      floatingActionButton: Column(mainAxisSize: MainAxisSize.min, children: [
        // Voice entry (v1.0.8 experiment): mic above the + button,
        // removable in Settings -> Features.
        if (voiceEnabled && state.featVoiceEntry) ...[
          SizedBox(width: 52, height: 52, child: FloatingActionButton(
              heroTag: 'voiceFab',
              onPressed: () => startVoiceEntry(context, state),
              backgroundColor: xDark(context)
                  ? XColors.deepBlue : XColors.lightFab,
              foregroundColor: xDark(context)
                  ? Colors.white : XColors.onPeriwinkle,
              elevation: 4,
              shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(18)),
              child: const Icon(Icons.mic, size: 24))),
          const SizedBox(height: 12),
        ],
        xFab(context, () => Navigator.push(context,
            MaterialPageRoute(builder: (_) => AddTransactionPage(state)))),
      ]),
    );
  }
}

/// Month filter for Statistics: true if [d] falls in [month]'s year+month.
bool inStatsMonth(DateTime d, DateTime month) =>
    d.year == month.year && d.month == month.month;

DateTime _monthOf(DateTime d) => DateTime(d.year, d.month);

/// Earliest month containing a transaction, or null if there are none.
/// Statistics navigation must not go before this month (empty months before
/// the user's data starts are meaningless).
DateTime? statsEarliestMonth(Iterable<DateTime> dates) {
  DateTime? earliest;
  for (final d in dates) {
    final m = _monthOf(d);
    if (earliest == null || m.isBefore(earliest)) earliest = m;
  }
  return earliest;
}

/// Clamp [month] into the navigable Statistics range
/// [earliestMonth]..[currentMonth]. With no transactions
/// ([earliestMonth] null) the only selectable month is the current one.
/// If the earliest transaction is in the future, the current month wins.
DateTime clampStatsMonth(DateTime month, DateTime? earliestMonth, DateTime currentMonth) {
  final current = _monthOf(currentMonth);
  var m = _monthOf(month);
  if (m.isAfter(current)) m = current;
  if (earliestMonth == null) return current;
  final earliest = _monthOf(earliestMonth);
  if (m.isBefore(earliest)) m = earliest.isAfter(current) ? current : earliest;
  return m;
}

class ReportsPage extends StatefulWidget {
  final AppState state; const ReportsPage(this.state, {super.key});
  @override State<ReportsPage> createState() => _ReportsState();
}
class _ReportsState extends State<ReportsPage> {
  String type = 'expense';
  bool allTime = false;
  late DateTime month = DateTime(DateTime.now().year, DateTime.now().month);
  static const _months = ['Jan','Feb','Mar','Apr','May','Jun','Jul','Aug','Sep','Oct','Nov','Dec'];

  @override Widget build(BuildContext context) {
    final state = widget.state;
    // Bound navigation to [earliest transaction month]..[current month] and
    // clamp the selected month into that range on every rebuild, so a
    // restore/deletion that changes the data range can't strand the user
    // in empty months before their history starts.
    final currentMonth = DateTime(DateTime.now().year, DateTime.now().month);
    final earliestMonth =
        statsEarliestMonth(state.transactions.map((t) => t.creationDate));
    final effectiveMonth = clampStatsMonth(month, earliestMonth, currentMonth);
    final canGoBack = !allTime && earliestMonth != null &&
        effectiveMonth.isAfter(earliestMonth);
    final canGoForward = !allTime && effectiveMonth.isBefore(currentMonth);
    final transferIds = state.transferTxIds;
    final inMonth = (allTime
        ? state.transactions
        : state.transactions.where((t) => inStatsMonth(t.creationDate, effectiveMonth)).toList())
        .where((t) => !transferIds.contains(t.id)).toList();
    final inc = inMonth.where((t) => t.type == 'income').fold(0.0, (s, t) => s + t.amount);
    final exp = inMonth.where((t) => t.type == 'expense').fold(0.0, (s, t) => s + t.amount);
    // Category order follows category position (original legend/row order),
    // colours assigned in that order.
    final entries = <(Category, double, int)>[];
    for (final c in state.categories.where((c) => c.type == type)) {
      final txs = inMonth.where((t) => t.type == type && t.category.value?.id == c.id).toList();
      if (txs.isEmpty) continue;
      entries.add((c, txs.fold(0.0, (s, t) => s + t.amount), txs.length));
    }
    return Scaffold(body: SafeArea(child: Column(children: [
      TabHeading('Statistics', trailing: PopupMenuButton<bool>(
            icon: const Icon(Icons.filter_alt_outlined, size: 23),
            onSelected: (v) => setState(() => allTime = v),
            itemBuilder: (_) => [
              PopupMenuItem(value: false,
                  child: Text(allTime ? 'This month' : '✓ This month')),
              PopupMenuItem(value: true,
                  child: Text(allTime ? '✓ All time' : 'All time')),
            ])),
      Expanded(child: ListView(
        padding: const EdgeInsets.fromLTRB(18, 0, 18, 24), children: [
        const SizedBox(height: 6),
        Row(mainAxisAlignment: MainAxisAlignment.center, children: [
          IconButton(icon: const Icon(Icons.chevron_left),
              color: xDark(context) ? Colors.white : XColors.onPeriwinkle,
              disabledColor: xMuted(context).withValues(alpha: 0.35),
              onPressed: canGoBack
                  ? () => setState(() =>
                      month = DateTime(effectiveMonth.year, effectiveMonth.month - 1))
                  : null),
          // Fixed-width pill (Shawon v1.0.3): same size for Oct-2024,
          // Mar-2025, All time; arrows stay in fixed positions.
          Container(width: 116, height: 40, alignment: Alignment.center,
            decoration: BoxDecoration(color: xPrimaryFill(context), borderRadius: BorderRadius.circular(14)),
            child: Text(allTime ? 'All time' : '${_months[effectiveMonth.month - 1]}-${effectiveMonth.year}',
                maxLines: 1, textAlign: TextAlign.center,
                style: TextStyle(fontSize: 15.5, color: xOnPrimaryFill(context)))),
          IconButton(icon: const Icon(Icons.chevron_right),
              color: xDark(context) ? Colors.white : XColors.onPeriwinkle,
              disabledColor: xMuted(context).withValues(alpha: 0.35),
              onPressed: canGoForward
                  ? () => setState(() =>
                      month = DateTime(effectiveMonth.year, effectiveMonth.month + 1))
                  : null),
        ]),
        const SizedBox(height: 14),
        Row(children: [
          Expanded(child: _totalCard('Total income', inc)),
          const SizedBox(width: 14),
          Expanded(child: _totalCard('Total expense', exp)),
        ]),
        const SizedBox(height: 15),
        Row(children: [
          Expanded(child: _toggle('Expense', 'expense')),
          const SizedBox(width: 10),
          Expanded(child: _toggle('Income', 'income')),
        ]),
        const SizedBox(height: 14),
        if (entries.isEmpty)
          const SizedBox(height: 176, child: Center(child: Text('No data')))
        else ...[
          // Fixed-height chart area: donut size/position identical every
          // month and toggle; legend centred as a block against the donut
          // centre, scrolling inside the fixed area if it has many items.
          // Category rows below therefore start at a consistent offset.
          SizedBox(height: 176, child: Row(children: [
            SizedBox(width: 192, height: 176,
              child: CustomPaint(painter: _DonutPainter(
                  entries.map((e) => e.$2).toList(), xDark(context)))),
            const SizedBox(width: 14),
            Expanded(child: SingleChildScrollView(
              child: ConstrainedBox(
                constraints: const BoxConstraints(minHeight: 176),
                child: Column(mainAxisAlignment: MainAxisAlignment.center,
                    crossAxisAlignment: CrossAxisAlignment.start, children: [
                  for (int i = 0; i < entries.length; i++)
                    InkWell(onTap: () => _openCategory(context, entries[i].$1, effectiveMonth),
                      borderRadius: BorderRadius.circular(8),
                      child: Padding(padding: const EdgeInsets.symmetric(vertical: 3),
                      child: Row(children: [
                        Container(width: 14, height: 14,
                          decoration: BoxDecoration(shape: BoxShape.circle,
                            border: Border.all(color: XColors.donut[i % XColors.donut.length], width: 3.5))),
                        const SizedBox(width: 9),
                        Expanded(child: Text(entries[i].$1.name, maxLines: 1,
                            overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 13.5))),
                      ]))),
                ])))),
          ])),
          const SizedBox(height: 14),
          for (int i = 0; i < entries.length; i++)
            InkWell(onTap: () => _openCategory(context, entries[i].$1, effectiveMonth),
              borderRadius: BorderRadius.circular(12),
              child: Padding(padding: const EdgeInsets.symmetric(vertical: 8), child: Row(children: [
              IconAvatar(entries[i].$1.icon, size: 40,
                  bg: XColors.donut[i % XColors.donut.length], fg: const Color(0xFF1A1A1A)),
              const SizedBox(width: 14),
              Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(entries[i].$1.name, maxLines: 1, overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 15.5)),
                Text(txCountLabel(entries[i].$3),
                    style: TextStyle(fontSize: 12, color: xMuted(context))),
              ])),
              Text(state.rowMoney(type == 'income' ? entries[i].$2 : -entries[i].$2),
                  style: TextStyle(fontSize: 15, color: xLabel(context))),
            ]))),
        ],
        ])),
    ])));
  }

  void _openCategory(BuildContext context, Category c, DateTime month) {
    Navigator.push(context, MaterialPageRoute(builder: (_) =>
        CategoryTransactionsPage(widget.state, category: c, type: type,
            month: allTime ? null : month)));
  }

  Widget _totalCard(String label, double v) => Container(
    // Thinner cards (Shawon v1.0.3 item 7): less vertical padding.
    padding: const EdgeInsets.fromLTRB(16, 11, 16, 12),
    decoration: BoxDecoration(
        color: xDark(context) ? XColors.statsCard : XColors.lightHeader,
        borderRadius: BorderRadius.circular(16)),
    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text(label, style: TextStyle(fontSize: 13.5,
          color: xDark(context) ? const Color(0xFFC9D4EE) : XColors.onPeriwinkle)),
      const SizedBox(height: 3),
      Text(widget.state.money(v).trim(), maxLines: 1, overflow: TextOverflow.ellipsis,
          style: TextStyle(fontSize: 17,
              color: xDark(context) ? const Color(0xFFD6E0F5) : XColors.onPeriwinkle)),
    ]));

  Widget _toggle(String label, String value) {
    final sel = type == value;
    return GestureDetector(onTap: () => setState(() => type = value),
      child: Container(height: 46, alignment: Alignment.center,
        decoration: BoxDecoration(
          color: sel ? xPrimaryFill(context) : Colors.transparent,
          // Outline chip for the non-selected option on dark (v1.0.3
          // item 6); light original has plain blue text, no outline.
          border: sel || !xDark(context)
              ? null
              : Border.all(color: xAccent(context), width: 1.4),
          borderRadius: BorderRadius.circular(28)),
        child: Text(label, style: TextStyle(fontSize: 15.5,
            color: sel ? xOnPrimaryFill(context) : (xDark(context) ? XColors.labelBlue : XColors.lightCardBlue)))));
  }
}

/// Geometry for donut percentage labels: every label's full rect sits
/// completely outside the donut's outer circle with a clear gap
/// (Shawon v1.0.4 item 1 — v1.0.3 labels still touched the ring because
/// the 70dp outer radius left no room for side labels in the 192dp
/// chart column, so clamping pulled them back onto the ring). The donut
/// is sized from the label box: outer radius + gap + label width fits
/// in half the column, so a side label can clear the ring AND stay in
/// bounds (never over the legend). No leader lines (v1.0.3 item 4).
/// Same-side labels get minimum vertical spacing; after that spacing
/// pass each label is pushed horizontally outward if needed so the
/// clearance survives collision adjustment.
typedef DonutLabel = ({int index, double pct, Rect rect, bool right});

({Offset center, double radius, double stroke, List<DonutLabel> labels})
    donutLabelLayout(List<double> values, Size size) {
  final total = values.fold(0.0, (sum, v) => sum + v);
  final center = Offset(size.width / 2, size.height / 2);
  const stroke = 28.0;
  const labelW = 38.0, labelH = 15.0, minGap = 16.0, gap = 4.0;
  // Outer edge of the ring. Half the column must hold outer + gap +
  // one label width (plus 2dp slack), same vertically with label height.
  final outer = min(size.width / 2 - labelW - gap - 2,
      size.height / 2 - labelH - gap - 2);
  final radius = outer - stroke / 2;
  if (total <= 0) return (center: center, radius: radius, stroke: stroke, labels: const []);
  // Anchor distance: even the rect corner nearest the centre clears
  // outer + gap before clamping/collision spacing.
  final anchorDist = outer + gap + sqrt(labelW * labelW + labelH * labelH) / 2 + 1;
  final items = <({int index, double pct, double mid, bool right, double x, double y})>[];
  var start = -pi / 2;
  for (int i = 0; i < values.length; i++) {
    final sweep = values[i] / total * 2 * pi;
    final mid = start + sweep / 2;
    start += sweep;
    if (values[i] <= 0) continue;
    final anchor = center + Offset(cos(mid), sin(mid)) * anchorDist;
    items.add((index: i, pct: values[i] / total * 100, mid: mid,
        right: cos(mid) >= 0,
        x: (anchor.dx - labelW / 2).clamp(0, size.width - labelW),
        y: (anchor.dy - labelH / 2).clamp(0, size.height - labelH)));
  }
  // Collision avoidance per side: sort by y, push apart, clamp in bounds.
  final placedY = <int, double>{};
  for (final right in [true, false]) {
    final side = items.where((e) => e.right == right).toList()
      ..sort((a, b) => a.y.compareTo(b.y));
    var nextY = 0.0;
    for (final e in side) {
      final y = max(e.y, nextY);
      placedY[e.index] = y;
      nextY = y + minGap;
    }
    // If pushed past the bottom, walk back up.
    var maxY = size.height - labelH;
    for (final e in side.reversed) {
      final y = min(placedY[e.index]!, maxY);
      placedY[e.index] = y;
      maxY = y - minGap;
    }
  }
  final labels = <DonutLabel>[];
  for (final e in items) {
    var x = e.x;
    final y = placedY[e.index]!;
    // Clearance pass: vertical collision spacing (and bounds clamping)
    // can move a rect toward the ring. The closest point of the rect to
    // the centre must stay at least outer + gap away; if the rect's
    // vertical span comes within that distance of the centre height,
    // its inner edge must sit at least sqrt((outer+gap)^2 - dy^2) from
    // the centre horizontally. Push outward to exactly that if needed.
    // Bounds still hold: outer was sized so centre + outer + gap +
    // labelW fits the column width.
    final dy = (y <= center.dy && center.dy <= y + labelH)
        ? 0.0
        : min((center.dy - y).abs(), (center.dy - (y + labelH)).abs());
    final reach = outer + gap;
    if (dy < reach) {
      final dx = sqrt(reach * reach - dy * dy);
      if (e.right && x < center.dx + dx) x = center.dx + dx;
      if (!e.right && x + labelW > center.dx - dx) x = center.dx - dx - labelW;
    }
    final rect = Rect.fromLTWH(x, y, labelW, labelH);
    labels.add((index: e.index, pct: e.pct, rect: rect, right: e.right));
  }
  return (center: center, radius: radius, stroke: stroke, labels: labels);
}

class _DonutPainter extends CustomPainter {
  final List<double> values; final bool dark;
  _DonutPainter(this.values, this.dark);
  @override void paint(Canvas canvas, Size size) {
    final total = values.fold(0.0, (s, v) => s + v);
    if (total <= 0) return;
    final layout = donutLabelLayout(values, size);
    var start = -pi / 2;
    for (int i = 0; i < values.length; i++) {
      final sweep = values[i] / total * 2 * pi;
      canvas.drawArc(
          Rect.fromCircle(center: layout.center, radius: layout.radius),
          start, sweep, false,
          Paint()..color = XColors.donut[i % XColors.donut.length]
            ..style = PaintingStyle.stroke..strokeWidth = layout.stroke);
      start += sweep;
    }
    for (final l in layout.labels) {
      final tp = TextPainter(
        text: TextSpan(text: '${l.pct.toStringAsFixed(1)}%',
            style: TextStyle(fontSize: 11, fontWeight: FontWeight.w500,
                color: dark ? const Color(0xFFD6E0F5) : XColors.onPeriwinkle)),
        textDirection: TextDirection.ltr)..layout();
      tp.paint(canvas, Offset(
          l.rect.center.dx - tp.width / 2, l.rect.center.dy - tp.height / 2));
    }
  }
  @override bool shouldRepaint(covariant _DonutPainter old) => old.values != values || old.dark != dark;
}

/// Transactions for one category, opened by tapping a Statistics category
/// row or legend item (Shawon v1.0.3 item 5, like the original) or an
/// Account-detail category row (item 8). Statistics mode: category +
/// income/expense type + selected month ([month] null = all time),
/// transfer legs excluded. Account mode ([account] set): category + that
/// account, all-time, matching the account summary row's count/net
/// exactly (every transaction in the row is listed). Rows match Home
/// style; tapping one opens the existing transaction detail.
class CategoryTransactionsPage extends StatelessWidget {
  final AppState state;
  final Category category;
  final String type; // 'income' | 'expense'
  final DateTime? month;
  final Account? account;
  const CategoryTransactionsPage(this.state,
      {super.key, required this.category, required this.type, this.month,
       this.account});

  static const _months = ['Jan','Feb','Mar','Apr','May','Jun','Jul','Aug','Sep','Oct','Nov','Dec'];

  @override Widget build(BuildContext context) {
    final transferIds = state.transferTxIds;
    final txs = state.transactions.where((t) =>
        t.category.value?.id == category.id &&
        (account != null
            ? t.account.value?.id == account!.id
            : t.type == type &&
                !transferIds.contains(t.id) &&
                (month == null || inStatsMonth(t.creationDate, month!)))).toList();
    // Signed net so the header matches the summary row (+ income / - expense).
    final net = txs.fold(0.0,
        (s, t) => s + (t.type == 'income' ? t.amount : -t.amount));
    final period = account != null
        ? account!.name
        : month == null
            ? 'All time'
            : '${_months[month!.month - 1]}-${month!.year}';
    return Scaffold(
      appBar: AppBar(title: Text(category.name)),
      body: ListView(children: [
        Padding(padding: const EdgeInsets.fromLTRB(18, 6, 18, 4),
          child: Row(children: [
            IconAvatar(category.icon, size: 44),
            const SizedBox(width: 14),
            Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('$period · ${txCountLabel(txs.length)}',
                  style: TextStyle(fontSize: 12.5, color: xMuted(context))),
              const SizedBox(height: 2),
              Text(state.categorySignedMoney(net),
                  style: TextStyle(fontSize: 21, fontWeight: FontWeight.w500,
                      color: xLabel(context))),
            ])),
          ])),
        const SizedBox(height: 8),
        if (txs.isEmpty)
          const Padding(padding: EdgeInsets.all(32),
              child: Center(child: Text('No transactions')))
        else
          ...groupedTransactions(context, state, txs,
              (t) => Navigator.push(context,
                  MaterialPageRoute(builder: (_) => TransactionDetailPage(state, t)))),
        const SizedBox(height: 24),
      ]),
    );
  }
}
