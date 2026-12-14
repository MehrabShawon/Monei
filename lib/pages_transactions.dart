import 'package:flutter/material.dart';
import 'icons.dart';
import 'models.dart';
import 'state.dart';
import 'voice_parse.dart';
import 'widgets.dart';

class TransactionsPage extends StatelessWidget {
  final AppState state;
  const TransactionsPage(this.state, {super.key});
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Transactions'), actions: [
        IconButton(
            icon: const Icon(Icons.search),
            onPressed: () => Navigator.push(
                context,
                MaterialPageRoute(
                    builder: (_) => SearchTransactionsPage(state)))),
        IconButton(
            icon: const Icon(Icons.date_range_outlined),
            onPressed: () => Navigator.push(
                context,
                MaterialPageRoute(
                    builder: (_) => TransactionsWithPeriodPage(state)))),
      ]),
      body: state.transactions.isEmpty
          ? const Center(child: Text('No transactions yet'))
          : ListView(children: [
              ...groupedTransactions(
                  context,
                  state,
                  state.transactions,
                  (t) => Navigator.push(
                      context,
                      MaterialPageRoute(
                          builder: (_) => TransactionDetailPage(state, t)))),
              const SizedBox(height: 76)
            ]),
      floatingActionButton: xFab(context, () => Navigator.push(context,
          MaterialPageRoute(builder: (_) => AddTransactionPage(state)))),
    );
  }
}

class SearchTransactionsPage extends StatefulWidget {
  final AppState state;
  const SearchTransactionsPage(this.state, {super.key});
  @override
  State<SearchTransactionsPage> createState() => _SearchState();
}

class _SearchState extends State<SearchTransactionsPage> {
  String q = '';
  final c = TextEditingController();
  @override
  Widget build(BuildContext context) {
    final results = widget.state.transactions
        .where((t) =>
            t.description.toLowerCase().contains(q.toLowerCase()) ||
            (t.category.value?.name.toLowerCase().contains(q.toLowerCase()) ??
                false))
        .toList();
    return Scaffold(
        appBar: AppBar(
            title: TextField(
                controller: c,
                autofocus: true,
                style: const TextStyle(fontSize: 17),
                decoration: InputDecoration(
                    hintText: 'Search transactions',
                    border: InputBorder.none,
                    hintStyle: TextStyle(color: xMuted(context), fontSize: 17)),
                onChanged: (v) => setState(() => q = v)),
            actions: [
              IconButton(
                  icon: const Icon(Icons.close),
                  onPressed: () {
                    if (q.isEmpty) {
                      Navigator.pop(context);
                    } else {
                      c.clear();
                      setState(() => q = '');
                    }
                  })
            ]),
        body: ListView.builder(
            padding: const EdgeInsets.only(top: 8),
            itemCount: results.length,
            itemBuilder: (_, i) => TransactionTile(
                state: widget.state,
                t: results[i],
                onTap: () => Navigator.push(
                    context,
                    MaterialPageRoute(
                        builder: (_) => TransactionDetailPage(
                            widget.state, results[i]))))));
  }
}

class TransactionsWithPeriodPage extends StatefulWidget {
  final AppState state;
  const TransactionsWithPeriodPage(this.state, {super.key});
  @override
  State<TransactionsWithPeriodPage> createState() => _PeriodState();
}

class _PeriodState extends State<TransactionsWithPeriodPage> {
  String period = 'Monthly';
  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    DateTime start;
    if (period == 'Weekly') {
      start = DateTime(now.year, now.month, now.day)
          .subtract(Duration(days: now.weekday - 1));
    } else if (period == 'Yearly') {
      start = DateTime(now.year);
    } else {
      start = DateTime(now.year, now.month);
    }
    final list = widget.state.transactions
        .where((t) => !t.creationDate.isBefore(start))
        .toList();
    final inc =
        list.where((t) => t.type == 'income').fold(0.0, (s, t) => s + t.amount);
    final exp = list
        .where((t) => t.type == 'expense')
        .fold(0.0, (s, t) => s + t.amount);
    return Scaffold(
        appBar: AppBar(title: const Text('Transactions by period')),
        body: Column(children: [
          Padding(
              padding: const EdgeInsets.fromLTRB(18, 8, 18, 16),
              child: SegmentedPill(
                  options: const [
                    ('Weekly', 'Weekly'),
                    ('Monthly', 'Monthly'),
                    ('Yearly', 'Yearly')
                  ],
                  selected: period,
                  onChanged: (v) => setState(() => period = v))),
          Padding(
              padding: const EdgeInsets.symmetric(horizontal: 18),
              child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text('Income ${widget.state.money(inc).trim()}',
                        style: const TextStyle(
                            color: Color(0xFF4CAF50),
                            fontWeight: FontWeight.w500,
                            fontSize: 13.5)),
                    Text('Expense ${widget.state.money(exp).trim()}',
                        style: const TextStyle(
                            color: Color(0xFFEA1E63),
                            fontWeight: FontWeight.w500,
                            fontSize: 13.5)),
                  ])),
          const SizedBox(height: 8),
          Expanded(
              child: ListView.builder(
                  itemCount: list.length,
                  itemBuilder: (_, i) => TransactionTile(
                      state: widget.state,
                      t: list[i],
                      onTap: () => Navigator.push(
                          context,
                          MaterialPageRoute(
                              builder: (_) => TransactionDetailPage(
                                  widget.state, list[i])))))),
        ]));
  }
}

class TransactionDetailPage extends StatelessWidget {
  final AppState state;
  final Transaction t;
  const TransactionDetailPage(this.state, this.t, {super.key});
  @override
  Widget build(BuildContext context) {
    final dark = xDark(context);
    return Scaffold(
        appBar: AppBar(actions: [
          IconButton(
              icon: const XIcon('trash', size: 24, color: Color(0xFFFF8A80)),
              onPressed: () {
                // Optimistic (v1.0.12): sync DB write + in-memory
                // removal + notify + pop all in the tap's frame.
                // With the dialog up, doDelete's pop removes the
                // dialog and confirmDialog's pop removes this page.
                void doDelete() {
                  state.deleteTransaction(t);
                  Navigator.pop(context);
                }
                if (state.featDeleteConfirmation) {
                  confirmDialog(context, 'Delete transaction',
                      'This cannot be undone.', onConfirm: doDelete);
                } else {
                  doDelete();
                }
              }),
        ]),
        body: Padding(
            padding: const EdgeInsets.fromLTRB(18, 8, 18, 18),
            child: Column(children: [
              Expanded(
                  child: ListView(children: [
                const SizedBox(height: 14),
                Center(
                    child: IconAvatar(t.category.value?.icon ?? 'transfer',
                        size: 90)),
                const SizedBox(height: 15),
                Center(
                    child: Text(
                        t.description.isEmpty
                            ? (t.category.value?.name ?? 'Transaction')
                            : t.description,
                        textAlign: TextAlign.center,
                        style: const TextStyle(fontSize: 23))),
                const SizedBox(height: 10),
                Center(
                    child: Text(state.money(t.amount).trim(),
                        style: TextStyle(
                            fontSize: 33, color: xAccent(context)))),
                const SizedBox(height: 26),
                Container(
                    padding: const EdgeInsets.fromLTRB(18, 8, 18, 8),
                    decoration: BoxDecoration(
                        color:
                            dark ? XColors.detailCard : const Color(0xFFF0F2F8),
                        borderRadius: BorderRadius.circular(16)),
                    child: Column(children: [
                      _row(context, 'Account:', t.account.value?.name ?? '-'),
                      _row(context, 'Category:', t.category.value?.name ?? '-'),
                      _row(context, 'Date:',
                          '${dateLabel(t.creationDate) == 'Today' || dateLabel(t.creationDate) == 'Yesterday' ? _fullDate(t.creationDate) : dateLabel(t.creationDate)} ${timeLabel(t.creationDate)}'),
                    ])),
              ])),
              Row(children: [
                Expanded(
                    child: SizedBox(
                        height: 50,
                        child: OutlinedButton(
                            onPressed: () => Navigator.push(
                                context,
                                MaterialPageRoute(
                                    builder: (_) => AddTransactionPage(state,
                                        existing: t))),
                            style: OutlinedButton.styleFrom(
                                foregroundColor: xAccent(context),
                                side:
                                    BorderSide(color: xAccent(context)),
                                shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(10))),
                            child: const Text('Edit',
                                style: TextStyle(fontSize: 15.5))))),
                const SizedBox(width: 14),
                Expanded(
                    child: FormButton('Close', () => Navigator.pop(context))),
              ]),
            ])));
  }

  String _fullDate(DateTime d) {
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

  Widget _row(BuildContext context, String k, String v) => Padding(
      padding: const EdgeInsets.symmetric(vertical: 11),
      child: Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
        Text(k,
            style: TextStyle(
                fontSize: 15,
                color: xDark(context) ? const Color(0xFFC9D4EE) : null)),
        const SizedBox(width: 16),
        Flexible(
            child: Text(v,
                textAlign: TextAlign.right,
                style: const TextStyle(fontSize: 15))),
      ]));
}

class AddTransactionPage extends StatefulWidget {
  final AppState state;
  final Transaction? existing;
  /// Voice-entry draft (v1.0.8): prefilled for review, never auto-saved.
  final VoiceParse? voice;
  final String? presetType, presetDescription, presetCategory;
  const AddTransactionPage(this.state,
      {super.key, this.existing, this.voice,
       this.presetType, this.presetDescription, this.presetCategory});
  @override
  State<AddTransactionPage> createState() => _AddTxState();
}

class _AddTxState extends State<AddTransactionPage> {
  String type = 'expense';
  final amountC = TextEditingController();
  final descC = TextEditingController();
  Account? account;
  Account? toAccount;
  Category? category;
  DateTime date = DateTime.now();

  @override
  void initState() {
    super.initState();
    final e = widget.existing;
    if (e != null) {
      type = e.type;
      amountC.text = e.amount == e.amount.roundToDouble() ? e.amount.toInt().toString() : e.amount.toString();
      descC.text = e.description;
      account = e.account.value;
      category = e.category.value;
      date = e.creationDate;
    } else {
      // Feature 1: pre-select default account (graceful if deleted/none)
      account = widget.state.defaultAccount ??
          (widget.state.accounts.isNotEmpty
              ? widget.state.accounts.first
              : null);
      if (widget.presetType != null) type = widget.presetType!;
      if (widget.presetDescription != null) descC.text = widget.presetDescription!;
      if (widget.presetCategory != null) {
        for (final c in widget.state.categories) {
          if (c.name == widget.presetCategory && c.type == type) category = c;
        }
      }
      final v = widget.voice;
      if (v != null) {
        if (v.dateTime != null) date = v.dateTime!;
        type = v.type;
        descC.text = v.description;
        if (v.amount != null) {
          amountC.text = v.amount == v.amount!.roundToDouble()
              ? v.amount!.toInt().toString()
              : v.amount.toString();
        }
        for (final c in widget.state.categories) {
          if (c.name == v.categoryName && c.type == v.type) category = c;
        }
        for (final a in widget.state.accounts) {
          if (a.name == v.accountName) account = a;
        }
      }
    }
  }

  void save() {
    final amount = double.tryParse(amountC.text.trim());
    if (amount == null || amount <= 0) {
      snack(context, 'Enter a valid amount');
      return;
    }
    if (account == null) {
      snack(context, 'Select a valid account');
      return;
    }
    if (type != 'transfer' && category == null) {
      snack(context, 'Select a valid category');
      return;
    }
    if (type == 'transfer' &&
        (toAccount == null || toAccount!.id == account!.id)) {
      snack(context, 'Select a valid account');
      return;
    }
    if (widget.existing != null &&
        widget.state.transferTxIds.contains(widget.existing!.id) &&
        type == 'transfer') {
      snack(context, 'Delete this transfer and add a new one to change it');
      return;
    }
    final desc = descC.text.trim().isEmpty
        ? (type == 'transfer' ? 'Transfer' : category!.name)
        : descC.text.trim();
    if (type == 'transfer') {
      final batch = DateTime.now().microsecondsSinceEpoch.toString();
      final exp = Transaction()
        ..description = desc
        ..amount = amount
        ..type = 'expense'
        ..creationDate = date
        ..batchId = batch;
      final inc = Transaction()
        ..description = desc
        ..amount = amount
        ..type = 'income'
        ..creationDate = date
        ..batchId = batch;
      widget.state.saveTransfer(
          expense: exp,
          income: inc,
          from: account!,
          to: toAccount!,
          transfer: Transfer()..batchId = batch);
    } else {
      final t = widget.existing ?? Transaction();
      t
        ..description = desc
        ..amount = amount
        ..type = type
        ..creationDate = date;
      widget.state
          .saveTransaction(t, account: account, category: category);
    }
    Navigator.pop(context);
  }

  String get _dateText {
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
    return '${date.day.toString().padLeft(2, '0')}-${months[date.month - 1]}-${date.year}';
  }

  @override
  Widget build(BuildContext context) {
    final state = widget.state;
    return Scaffold(
        appBar: AppBar(
            title: Text(widget.voice != null
                ? 'Confirm voice entry'
                : widget.existing == null
                    ? 'Add transaction'
                    : 'Edit transaction')),
        body: ListView(
            padding: const EdgeInsets.fromLTRB(18, 10, 18, 24),
            children: [
              if (widget.voice != null)
                Padding(
                    padding: const EdgeInsets.only(bottom: 16),
                    child: Text(
                        'Heard: “${widget.voice!.raw}”\n'
                        'Check everything — nothing is added until '
                        'you tap Save.',
                        style: TextStyle(
                            fontSize: 13.5, height: 1.4,
                            color: xMuted(context)))),
              SegmentedPill(
                  options: const [
                    ('income', 'Income'),
                    ('expense', 'Expense'),
                    ('transfer', 'Transfer')
                  ],
                  selected: type,
                  onChanged: (v) => setState(() {
                        type = v;
                        category = null;
                      })),
              const SizedBox(height: 18),
              AppTextField(
                  controller: descC,
                  label: 'Description',
                  hint: 'Enter a description'),
              // Feature 2: quick description chips under Description
              if (state.descriptionChips.isNotEmpty)
                Padding(
                    padding: const EdgeInsets.only(bottom: 18),
                    child: Wrap(spacing: 8, runSpacing: 8, children: [
                      for (final chip in state.descriptionChips)
                        ActionChip(
                            label: Text(chip.label),
                            onPressed: () => setState(() {
                                  descC.text = chip.label;
                                  descC.selection = TextSelection.collapsed(
                                      offset: chip.label.length);
                                  // Chip carries its category (v1.0.10):
                                  // fill it too, type follows category.
                                  final cat = state.categoryForChip(chip);
                                  if (cat != null) {
                                    category = cat;
                                    type = cat.type;
                                  }
                                })),
                    ])),
              Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Expanded(
                    child: SelectorField(
                        label: 'Date',
                        value: _dateText,
                        hint: 'Select date',
                        onTap: () async {
                          final d = await showDatePicker(
                              context: context,
                              initialDate: date,
                              firstDate: DateTime(2000),
                              lastDate: DateTime(2100));
                          if (d != null)
                            setState(() => date = DateTime(d.year, d.month,
                                d.day, date.hour, date.minute));
                        })),
                const SizedBox(width: 14),
                Expanded(
                    child: SelectorField(
                        label: 'Time',
                        value: timeLabel(date),
                        hint: 'Select time',
                        onTap: () async {
                          final tm = await showTimePicker(
                              context: context,
                              initialTime: TimeOfDay.fromDateTime(date));
                          if (tm != null)
                            setState(() => date = DateTime(date.year,
                                date.month, date.day, tm.hour, tm.minute));
                        })),
              ]),
              if (type != 'transfer')
                SelectorField(
                    label: 'Category',
                    value: category?.name,
                    hint: 'Select a category',
                    onTap: () async {
                      final c = await selectCategoryModal(context, state, type);
                      if (c != null) setState(() => category = c);
                    }),
              SelectorField(
                  label: type == 'transfer' ? 'From account' : 'Account',
                  value: account?.name,
                  hint: 'Select an account',
                  onTap: () async {
                    final a = await selectAccountModal(context, state,
                        selectedId: account?.id);
                    if (a != null) setState(() => account = a);
                  }),
              if (type == 'transfer')
                SelectorField(
                    label: 'To account',
                    value: toAccount?.name,
                    hint: 'Select an account',
                    onTap: () async {
                      final a = await selectAccountModal(context, state,
                          title: 'To account', selectedId: toAccount?.id);
                      if (a != null) setState(() => toAccount = a);
                    }),
              AppTextField(
                  controller: amountC,
                  label: 'Amount',
                  hint: 'Enter transaction amount',
                  keyboard:
                      const TextInputType.numberWithOptions(decimal: true)),
              const SizedBox(height: 6),
              FormButton('Save transaction', save),
            ]));
  }
}
