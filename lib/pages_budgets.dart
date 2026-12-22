import 'package:flutter/material.dart';
import 'icons.dart';
import 'models.dart';
import 'pages_accounts.dart';
import 'state.dart';
import 'widgets.dart';

class BudgetListPage extends StatelessWidget {
  final AppState state; const BudgetListPage(this.state, {super.key});
  @override Widget build(BuildContext context) => Scaffold(
    body: SafeArea(child: Column(children: [
      Padding(padding: EdgeInsets.fromLTRB(18, 10, 8, 6),
        child: Row(children: [
          Expanded(child: Text('Budgets',
              style: TextStyle(fontFamily: XFonts.heading, fontFamilyFallback: [XFonts.base], fontSize: 19, fontWeight: FontWeight.w500, color: xLabel(context)))),
          IconButton(icon: const Icon(Icons.add, size: 24),
            onPressed: () => Navigator.push(context,
                MaterialPageRoute(builder: (_) => AddBudgetPage(state)))),
        ])),
      Expanded(child: state.budgets.isEmpty
        ? const Center(child: Text('No budgets yet'))
        : ListView.builder(padding: const EdgeInsets.fromLTRB(18, 8, 18, 24),
            itemCount: state.budgets.length,
            itemBuilder: (_, i) { final b = state.budgets[i]; final spent = state.budgetSpent(b);
              final ratio = b.limit > 0 ? (spent / b.limit).clamp(0.0, 1.0) : 0.0;
              return Container(margin: const EdgeInsets.only(bottom: 12),
                decoration: BoxDecoration(color: xCardGrey(context), borderRadius: BorderRadius.circular(16)),
                child: ListTile(contentPadding: const EdgeInsets.fromLTRB(18, 12, 8, 12),
                  title: Text(b.name, style: const TextStyle(fontSize: 16)),
                  subtitle: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    const SizedBox(height: 4),
                    Text('${b.period} • ${b.categories.map((c) => c.name).join(', ')}',
                        style: TextStyle(color: xMuted(context))),
                    const SizedBox(height: 10),
                    LinearProgressIndicator(value: ratio, minHeight: 6,
                        borderRadius: BorderRadius.circular(4),
                        backgroundColor: xDark(context) ? XColors.iconCircle : const Color(0xFFDCE6FF),
                        color: spent > b.limit ? const Color(0xFFEA1E63) : xAccent(context)),
                    const SizedBox(height: 8),
                    Text('${state.money(spent).trim()} of ${state.money(b.limit).trim()}',
                        style: TextStyle(color: xLabel(context))),
                  ]),
                  trailing: IconButton(icon: const XIcon('trash', size: 24, color: Color(0xFFFF8A80)),
                      onPressed: () async {
                    if (!await confirmDialog(context, 'Delete budget', 'Delete "${b.name}"?')) return;
                    await state.deleteBudget(b);
                  }),
                  onTap: () => Navigator.push(context,
                      MaterialPageRoute(builder: (_) => AddBudgetPage(state, existing: b))),
                )); })),
    ])));
}

class AddBudgetPage extends StatefulWidget {
  final AppState state; final Budget? existing;
  const AddBudgetPage(this.state, {super.key, this.existing});
  @override State<AddBudgetPage> createState() => _AddBudgetState();
}
class _AddBudgetState extends State<AddBudgetPage> {
  final nameC = TextEditingController(); final limitC = TextEditingController();
  String period = 'Monthly'; final Set<int> selected = {};
  @override void initState() { super.initState();
    final e = widget.existing;
    if (e != null) { nameC.text = e.name; limitC.text = e.limit.toString(); period = e.period;
      selected.addAll(e.categories.map((c) => c.id)); } }
  Future<void> save() async {
    if (nameC.text.trim().isEmpty) { snack(context, 'Enter a valid budget title'); return; }
    final limit = double.tryParse(limitC.text.trim());
    if (limit == null || limit <= 0) { snack(context, 'Enter a valid value'); return; }
    final b = widget.existing ?? Budget();
    b..name = nameC.text.trim()..limit = limit..period = period;
    if (widget.existing == null) b.creationDate = DateTime.now();
    await widget.state.saveBudget(b,
        widget.state.categories.where((c) => selected.contains(c.id)).toList());
    if (mounted) Navigator.pop(context);
  }
  @override Widget build(BuildContext context) {
    final cats = widget.state.categories.where((c) => c.type == 'expense').toList();
    return Scaffold(appBar: AppBar(title: Text(widget.existing == null ? 'Add budget' : 'Edit budget')),
      body: ListView(padding: const EdgeInsets.fromLTRB(18, 10, 18, 24), children: [
        AppTextField(controller: nameC, label: 'Budget title', hint: 'Enter a budget title'),
        AppTextField(controller: limitC, label: 'Limit', hint: 'Enter limit amount',
            keyboard: const TextInputType.numberWithOptions(decimal: true)),
        SegmentedPill(
          options: const [('Weekly', 'Weekly'), ('Monthly', 'Monthly'), ('Yearly', 'Yearly')],
          selected: period, onChanged: (v) => setState(() => period = v)),
        const Padding(padding: EdgeInsets.fromLTRB(0, 22, 0, 12),
          child: Text('Categories', style: TextStyle(fontSize: 15.5))),
        Wrap(spacing: 8, runSpacing: 8, children: [for (final c in cats)
          FilterChip(avatar: XIcon(c.icon, size: 18,
                color: selected.contains(c.id) ? xOnPrimaryFill(context) : xAccent(context)),
            label: Text(c.name),
            selected: selected.contains(c.id),
            selectedColor: xPrimaryFill(context),
            labelStyle: TextStyle(color: selected.contains(c.id)
                ? xOnPrimaryFill(context) : xAccent(context)),
            onSelected: (v) => setState(() => v ? selected.add(c.id) : selected.remove(c.id)))]),
        const SizedBox(height: 20),
        FormButton(widget.existing == null ? 'Save' : 'Save changes', save),
      ]));
  }
}

class ManageCategoriesPage extends StatefulWidget {
  final AppState state; const ManageCategoriesPage(this.state, {super.key});
  @override State<ManageCategoriesPage> createState() => _ManageCategoriesState();
}
class _ManageCategoriesState extends State<ManageCategoriesPage> {
  String type = 'income'; // original opens on Income tab
  @override Widget build(BuildContext context) {
    final items = widget.state.categories.where((c) => c.type == type).toList();
    return Scaffold(
      appBar: AppBar(title: const Text('Manage categories'), actions: [
        IconButton(icon: const Icon(Icons.add, size: 24),
          onPressed: () => Navigator.push(context,
              MaterialPageRoute(builder: (_) => AddCategoryPage(widget.state, initialType: type)))),
      ]),
      body: Column(children: [
        Padding(padding: const EdgeInsets.fromLTRB(18, 8, 18, 16),
          child: SegmentedPill(
            options: const [('income', 'Income'), ('expense', 'Expense')],
            selected: type, onChanged: (v) => setState(() => type = v))),
        Expanded(child: ReorderableListView.builder(
          padding: const EdgeInsets.fromLTRB(18, 0, 18, 24),
          buildDefaultDragHandles: false, // long-press drag, as original
          itemCount: items.length,
          onReorder: (oldI, newI) async {
            final reordered = List<Category>.of(items);
            if (newI > oldI) newI--;
            final it = reordered.removeAt(oldI); reordered.insert(newI, it);
            final others = widget.state.categories.where((c) => c.type != type).toList();
            await widget.state.reorderCategories([...reordered, ...others]);
            setState(() {});
          },
          itemBuilder: (_, i) => ReorderableDelayedDragStartListener(
            key: ValueKey(items[i].id), index: i,
            child: Container(margin: const EdgeInsets.only(bottom: 12),
              decoration: BoxDecoration(color: xCardGrey(context), borderRadius: BorderRadius.circular(16)),
              child: InkWell(borderRadius: BorderRadius.circular(16),
                onTap: () => Navigator.push(context,
                    MaterialPageRoute(builder: (_) => AddCategoryPage(widget.state, existing: items[i]))),
                child: Padding(padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 20),
                  child: Row(children: [
                    XIcon(items[i].icon, color: xAccent(context), size: 24),
                    const SizedBox(width: 16),
                    Expanded(child: Text(items[i].name, maxLines: 1,
                        overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 16))),
                    Icon(Icons.chevron_right, color: xNavInactive(context)),
                  ]))))))),
      ]));
  }
}

class AddCategoryPage extends StatefulWidget {
  final AppState state; final Category? existing; final String initialType;
  const AddCategoryPage(this.state, {super.key, this.existing, this.initialType = 'expense'});
  @override State<AddCategoryPage> createState() => _AddCategoryState();
}
class _AddCategoryState extends State<AddCategoryPage> {
  final nameC = TextEditingController(); String type = 'expense'; String icon = 'other';
  @override void initState() { super.initState();
    type = widget.initialType;
    final e = widget.existing;
    if (e != null) { nameC.text = e.name; type = e.type; icon = normalizeIcon(e.icon); } }
  Future<void> save() async {
    if (nameC.text.trim().isEmpty) { snack(context, 'Enter a valid category name'); return; }
    final c = widget.existing ?? Category();
    c..name = nameC.text.trim()..type = type..icon = icon;
    if (widget.existing == null) { c.position = widget.state.categories.length; c.creationDate = DateTime.now(); }
    await widget.state.saveCategory(c);
    if (mounted) Navigator.pop(context);
  }
  @override Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: Text(widget.existing == null ? 'Add category' : 'Edit category'), actions: [
      if (widget.existing != null)
        IconButton(icon: const XIcon('trash', size: 24, color: Color(0xFFFF8A80)), onPressed: () async {
          if (!await confirmDialog(context, 'Delete category', 'Transactions keep their data but lose this category.')) return;
          await widget.state.deleteCategory(widget.existing!);
          if (mounted) Navigator.pop(context);
        }),
    ]),
    body: ListView(padding: const EdgeInsets.fromLTRB(18, 10, 18, 24), children: [
      AppTextField(controller: nameC, label: 'Title', hint: 'Enter a title'),
      Row(children: [
        Text('Type:', style: TextStyle(fontSize: 15,
            color: xDark(context) ? XColors.labelBlue : XColors.onPeriwinkle)),
        const SizedBox(width: 18),
        Expanded(child: SegmentedPill(
          options: const [('expense', 'Expense'), ('income', 'Income')],
          selected: type, onChanged: (v) => setState(() => type = v))),
      ]),
      const SizedBox(height: 16),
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
      const SizedBox(height: 16),
      FormButton('Save', save),
    ]));
}
