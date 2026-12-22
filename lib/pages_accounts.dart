import 'package:flutter/material.dart';
import 'icons.dart';
import 'models.dart';
import 'pages_home.dart';
import 'pages_transactions.dart';
import 'state.dart';
import 'widgets.dart';

const accountTypes = ['Cash', 'Debit card', 'Credit card', 'Wallet', 'Bank', 'Investment'];

class AccountsPage extends StatelessWidget {
  final AppState state; const AccountsPage(this.state, {super.key});
  @override Widget build(BuildContext context) {
    return Scaffold(body: SafeArea(child: Column(children: [
      TabHeading('Accounts', trailing: IconButton(
          icon: const Icon(Icons.add, size: 24),
          onPressed: () => Navigator.push(context,
              MaterialPageRoute(builder: (_) => AddAccountPage(state))))),
      Expanded(child: state.accounts.isEmpty
        ? const Center(child: Text('No accounts yet'))
        : ListView.builder(padding: const EdgeInsets.fromLTRB(18, 8, 18, 24),
            itemCount: state.accounts.length,
            itemBuilder: (_, i) => Padding(padding: const EdgeInsets.only(bottom: 16),
              child: AccountCardView(state: state, account: state.accounts[i],
                onTap: () => Navigator.push(context,
                    MaterialPageRoute(builder: (_) => AccountDetailPage(state, state.accounts[i]))))))),
    ])));
  }
}

class AccountDetailPage extends StatelessWidget {
  final AppState state; final Account account;
  const AccountDetailPage(this.state, this.account, {super.key});
  @override Widget build(BuildContext context) {
    final dark = xDark(context);
    final txs = state.transactions.where((t) => t.account.value?.id == account.id).toList();
    final bal = state.balanceOf(account);
    final isCredit = account.type.toLowerCase().contains('credit');
    final used = isCredit ? (account.initialBalance - bal).clamp(0, double.infinity) : 0.0;
    // All-time totals for this account. Real transfer legs come from the
    // Transfer collection — the original sets a batchId on EVERY
    // transaction, so batchId presence does not mean "transfer".
    final summary = summarizeAccountTxs(txs, state.transferTxIds);
    final nInc = summary.nInc, nExp = summary.nExp, nTr = summary.nTr;
    final totInc = summary.totInc, totExp = summary.totExp;
    // category aggregates in category-position order
    final catRows = <(Category, int, double)>[];
    for (final c in state.categories) {
      final ct = txs.where((t) => t.category.value?.id == c.id).toList();
      if (ct.isEmpty) continue;
      final net = ct.fold(0.0, (s, t) => s + (t.type == 'income' ? t.amount : -t.amount));
      catRows.add((c, ct.length, net));
    }
    return Scaffold(
      appBar: AppBar(actions: [
        IconButton(icon: const Icon(Icons.edit_outlined),
          onPressed: () => Navigator.push(context,
              MaterialPageRoute(builder: (_) => AddAccountPage(state, existing: account)))),
      ]),
      body: ListView(padding: const EdgeInsets.fromLTRB(18, 6, 18, 24), children: [
        const SizedBox(height: 10),
        Center(child: IconAvatar(account.icon, size: 64)),
        const SizedBox(height: 12),
        Center(child: Text(account.name, textAlign: TextAlign.center,
            style: TextStyle(fontFamily: XFonts.heading, fontFamilyFallback: [XFonts.base], fontSize: 21))),
        const SizedBox(height: 10),
        Center(child: Text(state.balanceText(state.money(bal).trim()),
            style: TextStyle(fontSize: 28, color: xAccent(context)))),
        const SizedBox(height: 16),
        FormButton('Adjust balance', () => _adjust(context)),
        const SizedBox(height: 12),
        Row(children: [
          Expanded(child: _totalCard(context, 'Total income', totInc)),
          const SizedBox(width: 14),
          Expanded(child: _totalCard(context, 'Total expense', totExp)),
        ]),
        const SizedBox(height: 12),
        Container(padding: const EdgeInsets.fromLTRB(18, 10, 18, 10),
          decoration: BoxDecoration(
              color: dark ? XColors.headerNavy : XColors.lightHeader,
              borderRadius: BorderRadius.circular(16)),
          child: Column(children: [
            _stat(context, 'Initial amount', state.money(account.initialBalance).trim()),
            _stat(context, 'Income', txCountLabel(nInc)),
            _stat(context, 'Expense', txCountLabel(nExp)),
            _stat(context, 'Transfer', txCountLabel(nTr)),
            if (isCredit) ...[
              _stat(context, 'Credit limit', state.money(account.initialBalance).trim()),
              _stat(context, 'Available limit', state.money(account.initialBalance - used).trim()),
              _stat(context, 'Credit utilisation',
                  '${account.initialBalance > 0 ? (used / account.initialBalance * 100).toStringAsFixed(1) : '0'}%'),
            ],
            if (account.ignoreBalance) _stat(context, 'Total balance', 'Ignored'),
          ])),
        const SizedBox(height: 18),
        Row(children: [
          Expanded(child: Text('Categories', style: TextStyle(fontFamily: XFonts.heading, fontFamilyFallback: [XFonts.base], fontSize: 18))),
          InkWell(onTap: () => Navigator.push(context,
              MaterialPageRoute(builder: (_) => _AccountTransactionsPage(state, account))),
            child: Text('All transactions >',
                style: TextStyle(fontSize: 15, color: xAccent(context)))),
        ]),
        const SizedBox(height: 10),
        if (catRows.isEmpty) const Padding(padding: EdgeInsets.all(24),
            child: Center(child: Text('No transactions'))),
        for (final r in catRows)
          InkWell(
            // Category row opens its transactions for this account,
            // all-time (Shawon v1.0.3 item 8).
            onTap: () => Navigator.push(context, MaterialPageRoute(
                builder: (_) => CategoryTransactionsPage(state,
                    category: r.$1, type: r.$1.type, account: account))),
            borderRadius: BorderRadius.circular(12),
            child: Padding(padding: const EdgeInsets.symmetric(vertical: 8), child: Row(children: [
            IconAvatar(r.$1.icon, size: 40),
            const SizedBox(width: 14),
            Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(r.$1.name, maxLines: 1, overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 15.5)),
              Text(txCountLabel(r.$2), style: TextStyle(fontSize: 12, color: xMuted(context))),
            ])),
            Text(state.categorySignedMoney(r.$3),
                style: TextStyle(fontSize: 15, color: xLabel(context))),
          ]))),
      ]));
  }
  Widget _totalCard(BuildContext context, String label, double v) => Container(
    padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
    decoration: BoxDecoration(
        color: xDark(context) ? XColors.statsCard : XColors.lightHeader,
        borderRadius: BorderRadius.circular(16)),
    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text(label, style: TextStyle(fontSize: 13.5,
          color: xDark(context) ? const Color(0xFFC9D4EE) : XColors.onPeriwinkle)),
      const SizedBox(height: 6),
      Text(state.money(v).trim(), maxLines: 1, overflow: TextOverflow.ellipsis,
          style: TextStyle(fontSize: 17,
              color: xDark(context) ? const Color(0xFFD6E0F5) : XColors.onPeriwinkle)),
    ]));
  Widget _stat(BuildContext context, String k, String v) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 9),
    child: Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
      Text(k, style: TextStyle(fontSize: 15,
          color: xDark(context) ? const Color(0xFFD6E0F5) : null)),
      Text(v, style: TextStyle(fontSize: 15,
          color: xDark(context) ? const Color(0xFFD6E0F5) : null)),
    ]));
  Future<void> _adjust(BuildContext context) async {
    final c = TextEditingController();
    bool byTransaction = true;
    final ok = await showModalBottomSheet<bool>(context: context, showDragHandle: true, isScrollControlled: true,
      builder: (ctx) => StatefulBuilder(builder: (ctx, setS) => Padding(
        padding: EdgeInsets.fromLTRB(18, 0, 18, MediaQuery.of(ctx).viewInsets.bottom + 18),
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('Adjust balance', style: TextStyle(fontFamily: XFonts.heading, fontFamilyFallback: [XFonts.base], fontSize: 18, fontWeight: FontWeight.w500)),
          const SizedBox(height: 12),
          AppTextField(controller: c, label: 'New balance', hint: 'Enter new balance',
              keyboard: const TextInputType.numberWithOptions(decimal: true, signed: true)),
          RadioListTile<bool>(value: true, groupValue: byTransaction, title: const Text('By adding a transaction'),
              onChanged: (v) => setS(() => byTransaction = v!)),
          RadioListTile<bool>(value: false, groupValue: byTransaction, title: const Text('By changing initial balance'),
              onChanged: (v) => setS(() => byTransaction = v!)),
          const SizedBox(height: 8),
          FormButton('Adjust', () => Navigator.pop(ctx, true)),
        ]))));
    if (ok != true) return;
    final target = double.tryParse(c.text.trim());
    if (target == null) return;
    final diff = target - state.balanceOf(account);
    if (byTransaction) {
      if (diff != 0) {
        final t = Transaction()..description = 'Adjustment'..amount = diff.abs()
          ..type = diff > 0 ? 'income' : 'expense'..creationDate = DateTime.now();
        final adj = state.categories.where((x) => x.name == 'Adjustment').firstOrNull;
        await state.saveTransaction(t, account: account, category: adj);
      }
    } else {
      account.initialBalance += diff;
      await state.saveAccount(account);
    }
  }
}

class _AccountTransactionsPage extends StatelessWidget {
  final AppState state; final Account account;
  const _AccountTransactionsPage(this.state, this.account);
  @override Widget build(BuildContext context) {
    final txs = state.transactions.where((t) => t.account.value?.id == account.id).toList();
    return Scaffold(appBar: AppBar(title: Text(account.name)),
      body: txs.isEmpty ? const Center(child: Text('No transactions'))
        : ListView(children: groupedTransactions(context, state, txs,
            (t) => Navigator.push(context,
                MaterialPageRoute(builder: (_) => TransactionDetailPage(state, t))))));
  }
}

class AddAccountPage extends StatefulWidget {
  final AppState state; final Account? existing;
  const AddAccountPage(this.state, {super.key, this.existing});
  @override State<AddAccountPage> createState() => _AddAccountState();
}
class _AddAccountState extends State<AddAccountPage> {
  final nameC = TextEditingController(); final balC = TextEditingController();
  String type = 'Cash'; String icon = 'wallet'; bool ignore = false;
  @override void initState() { super.initState();
    final e = widget.existing;
    if (e != null) { nameC.text = e.name; balC.text = e.initialBalance.toString();
      type = accountTypes.contains(e.type) ? e.type : 'Cash'; icon = normalizeIcon(e.icon); ignore = e.ignoreBalance; }
  }
  Future<void> save() async {
    if (nameC.text.trim().isEmpty) { snack(context, 'Enter a valid account name'); return; }
    final a = widget.existing ?? Account();
    a..name = nameC.text.trim()..type = type..icon = icon..ignoreBalance = ignore
      ..initialBalance = double.tryParse(balC.text.trim()) ?? 0;
    if (widget.existing == null) { a.position = widget.state.accounts.length; a.creationDate = DateTime.now(); }
    await widget.state.saveAccount(a);
    if (mounted) Navigator.pop(context);
  }
  @override Widget build(BuildContext context) {
    final isCredit = type == 'Credit card';
    return Scaffold(appBar: AppBar(title: Text(widget.existing == null ? 'Add account' : 'Edit account')),
      body: ListView(padding: const EdgeInsets.fromLTRB(18, 10, 18, 24), children: [
        // Type selector on top like the original, but all six visible in an
        // aligned equal-width 3x2 grid (no horizontal scrolling, Shawon).
        Text('Type', style: TextStyle(fontSize: 13.5,
            color: xDark(context) ? XColors.labelBlue : XColors.onPeriwinkle)),
        const SizedBox(height: 8),
        GridView.builder(shrinkWrap: true, physics: const NeverScrollableScrollPhysics(),
          gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: 3, mainAxisSpacing: 8, crossAxisSpacing: 8,
              mainAxisExtent: 40),
          itemCount: accountTypes.length,
          itemBuilder: (_, i) {
            final t = accountTypes[i];
            final sel = type == t;
            return InkWell(onTap: () => setState(() => type = t),
              borderRadius: BorderRadius.circular(20),
              child: Container(alignment: Alignment.center,
                padding: const EdgeInsets.symmetric(horizontal: 6),
                decoration: BoxDecoration(
                  color: sel ? xPrimaryFill(context)
                      : (xDark(context) ? XColors.iconCircle : const Color(0xFFDCE6FF)),
                  borderRadius: BorderRadius.circular(20)),
                child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                  if (sel) ...[
                    Icon(Icons.check, size: 15, color: xOnPrimaryFill(context)),
                    const SizedBox(width: 3),
                  ],
                  Flexible(child: FittedBox(fit: BoxFit.scaleDown,
                    child: Text(t, maxLines: 1,
                        style: TextStyle(fontSize: 13.5,
                            color: sel ? xOnPrimaryFill(context)
                                : (xDark(context) ? XColors.periwinkle : XColors.onPeriwinkle))))),
                ])));
          }),
        const SizedBox(height: 16),
        AppTextField(controller: nameC, label: 'Account name', hint: 'Enter account name'),
        Row(children: [
          Expanded(child: Text('Select an icon:', style: TextStyle(fontSize: 15,
              color: xDark(context) ? XColors.labelBlue : XColors.onPeriwinkle))),
          InkWell(onTap: () async {
            final picked = await Navigator.push<String>(context,
              MaterialPageRoute(builder: (_) => const SelectIconPage()));
            if (picked != null) setState(() => icon = picked);
          }, child: Container(width: 52, height: 46, alignment: Alignment.center,
            decoration: BoxDecoration(color: xCardGrey(context), borderRadius: BorderRadius.circular(10)),
            child: XIcon(icon, color: xAccent(context), size: 24))),
        ]),
        const SizedBox(height: 14),
        AppTextField(controller: balC, label: isCredit ? 'Credit limit' : 'Initial balance',
            hint: isCredit ? 'Enter credit limit' : 'Enter initial balance',
            keyboard: const TextInputType.numberWithOptions(decimal: true, signed: true)),
        SwitchListTile(contentPadding: EdgeInsets.zero,
            title: const Text('Ignore balance'), subtitle: const Text('Exclude from total balance'),
            value: ignore, onChanged: (v) => setState(() => ignore = v)),
        const SizedBox(height: 12),
        FormButton(widget.existing == null ? 'Save' : 'Save changes', save),
        if (widget.existing != null) ...[
          const SizedBox(height: 10),
          SizedBox(height: 46, child: OutlinedButton(
            onPressed: () async {
              if (!await confirmDialog(context, 'Delete account',
                  'Transactions in this account will also be deleted.')) return;
              await widget.state.deleteAccount(widget.existing!);
              if (mounted) Navigator.popUntil(context, (r) => r.isFirst);
            },
            style: OutlinedButton.styleFrom(foregroundColor: const Color(0xFFFF8A80),
                side: const BorderSide(color: Color(0xFFFF8A80)),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10))),
            child: const Text('Delete account', style: TextStyle(fontSize: 15)))),
        ],
      ]));
  }
}

class SelectIconPage extends StatelessWidget {
  const SelectIconPage({super.key});
  @override Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Select icon')),
    body: GridView.builder(padding: const EdgeInsets.all(18),
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(crossAxisCount: 5, mainAxisSpacing: 12, crossAxisSpacing: 12),
      itemCount: allIconNames.length,
      itemBuilder: (_, i) => InkWell(onTap: () => Navigator.pop(context, allIconNames[i]),
        child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
          IconAvatar(allIconNames[i]), const SizedBox(height: 4),
          Text(allIconNames[i], maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 10)),
        ]))));
}

class ManageAccountsPage extends StatefulWidget {
  final AppState state; const ManageAccountsPage(this.state, {super.key});
  @override State<ManageAccountsPage> createState() => _ManageAccountsState();
}
class _ManageAccountsState extends State<ManageAccountsPage> {
  late List<Account> items;
  @override void initState() { super.initState(); items = List.of(widget.state.accounts); }
  @override Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Manage accounts')),
    body: ReorderableListView.builder(
      padding: const EdgeInsets.fromLTRB(18, 8, 18, 24),
      buildDefaultDragHandles: false,
      itemCount: items.length,
      onReorder: (oldI, newI) async {
        setState(() { if (newI > oldI) newI--; final it = items.removeAt(oldI); items.insert(newI, it); });
        await widget.state.reorderAccounts(List.of(items));
      },
      itemBuilder: (_, i) => Container(key: ValueKey(items[i].id),
        margin: const EdgeInsets.only(bottom: 12),
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 20),
        decoration: BoxDecoration(color: xCardGrey(context), borderRadius: BorderRadius.circular(16)),
        child: Row(children: [
          XIcon(items[i].icon, color: xAccent(context), size: 24),
          const SizedBox(width: 16),
          Expanded(child: Text(items[i].name, maxLines: 1, overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 16))),
          ReorderableDragStartListener(index: i,
            child: Padding(padding: const EdgeInsets.only(left: 12),
                child: Icon(Icons.drag_handle, color: xNavInactive(context)))),
        ]))));
}
