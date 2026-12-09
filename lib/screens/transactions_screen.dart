import 'package:flutter/material.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter/services.dart';
import 'package:hive_flutter/hive_flutter.dart';
import 'package:intl/intl.dart';
import '../main.dart';
import '../l10n/labels.dart';
import '../market.dart';
import '../theme/app_theme.dart';

class TransactionsScreen extends StatefulWidget {
  const TransactionsScreen({super.key});

  @override
  State<TransactionsScreen> createState() => _TransactionsScreenState();
}

class _TransactionsScreenState extends State<TransactionsScreen> {
  late Box spendingBox;
  int _selectedYear = DateTime.now().year;
  int _selectedMonth = DateTime.now().month;

  VColors get c => context.vc;
  Color get primaryBlue => c.accent;

  MarketSettings get _m => MarketSettings.instance;

  @override
  void initState() {
    super.initState();
    spendingBox = Hive.box('spending');
  }

  void _showMonthPicker() {
    showModalBottomSheet(
      context: context,
      builder: (context) => Container(
        height: 360,
        padding: const EdgeInsets.only(top: 12, bottom: 8),
        child: Column(
          children: [
            const VSheetHandle(),
            Text(context.l10n.selectPeriod, style: VText.title(c, size: 18)),
            const SizedBox(height: 8),
            Expanded(
              child: CupertinoTheme(
                data: CupertinoThemeData(brightness: c.isDark ? Brightness.dark : Brightness.light),
                child: CupertinoDatePicker(
                mode: CupertinoDatePickerMode.monthYear,
                initialDateTime: DateTime(_selectedYear, _selectedMonth),
                onDateTimeChanged: (DateTime newDate) {
                  setState(() {
                    _selectedMonth = newDate.month;
                    _selectedYear = newDate.year;
                  });
                },
              ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.all(20),
              child: SizedBox(
                width: double.infinity,
                child: ElevatedButton(
                  onPressed: () => Navigator.pop(context),
                  child: Text(context.l10n.ok),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  void _showExpenseEditor({Map? existingItem, int? index}) {
    final l = context.l10n;
    TextEditingController amountCtrl = TextEditingController(
      text: existingItem != null ? _m.plain((existingItem['amount'] as num).round()) : ""
    );
    TextEditingController noteCtrl = TextEditingController(text: existingItem?['note'] ?? "");
    Map<String, dynamic>? selectedCategory;

    if (existingItem != null) {
      try {
        selectedCategory = AppData.categories.firstWhere((cat) => cat['name'] == existingItem['category']);
      } catch (_) {}
    }

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      builder: (context) => StatefulBuilder(
        builder: (context, setModalState) => Container(
          padding: EdgeInsets.fromLTRB(24, 12, 24, MediaQuery.of(context).viewInsets.bottom + 30),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const VSheetHandle(),
              Text(existingItem == null ? l.newExpense : l.editTransaction, style: VText.title(c)),
              const SizedBox(height: 20),
              
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                decoration: c.inset(radius: VRadius.card),
                child: CupertinoTextField(
                  controller: amountCtrl,
                  autofocus: existingItem == null,
                  placeholder: "0",
                  prefix: Padding(
                    padding: const EdgeInsets.only(right: 6),
                    child: Text(_m.symbol, style: VText.display(c, size: 30).copyWith(color: c.textSubtle)),
                  ),
                  placeholderStyle: VText.display(c, size: 36).copyWith(color: c.textSubtle),
                  style: VText.display(c, size: 36),
                  cursorColor: c.accent,
                  keyboardType: TextInputType.number,
                  inputFormatters: [FilteringTextInputFormatter.digitsOnly, GroupedAmountFormatter()],
                  decoration: null,
                ),
              ),
              const SizedBox(height: 16),

              CupertinoTextField(
                controller: noteCtrl,
                placeholder: l.noteHint,
                padding: const EdgeInsets.all(14),
                style: VText.body(c),
                placeholderStyle: VText.body(c, color: c.textSubtle),
                cursorColor: c.accent,
                decoration: c.inset(),
              ),
              const SizedBox(height: 24),

              Text(l.selectCategory.toUpperCase(), style: VText.overline(c)),
              const SizedBox(height: 12),
              
              SizedBox(
                height: 40,
                child: ListView.builder(
                  scrollDirection: Axis.horizontal,
                  itemCount: AppData.categories.length + 1,
                  itemBuilder: (context, i) {
                    final bool isOther = i == AppData.categories.length;
                    final cat = isOther ? {'name': 'Diğer', 'icon': Icons.grid_view_rounded, 'color': Colors.blueGrey} : AppData.categories[i];
                    bool isSelected = selectedCategory?['name'] == cat['name'];

                    return GestureDetector(
                      onTap: () => setModalState(() => selectedCategory = cat),
                      child: Container(
                        margin: const EdgeInsets.only(right: 8),
                        padding: const EdgeInsets.symmetric(horizontal: 14),
                        decoration: BoxDecoration(
                          color: isSelected ? c.accentSoft : c.surface,
                          borderRadius: BorderRadius.circular(c.isDark ? VRadius.sm : 999),
                          border: Border.all(color: isSelected ? c.accent : c.border),
                        ),
                        child: Row(
                          children: [
                            Icon(cat['icon'] as IconData, size: 16, color: isSelected ? c.accent : c.textSubtle),
                            const SizedBox(width: 6),
                            Text(categoryLabel(l, cat['name'] as String), style: VText.label(c, color: isSelected ? c.accent : c.text)),
                          ],
                        ),
                      ),
                    );
                  },
                ),
              ),
              const SizedBox(height: 30),

              SizedBox(
                width: double.infinity,
                child: ElevatedButton(
                  onPressed: () {
                    final double amount = MarketSettings.parseWhole(amountCtrl.text);
                    if (amount <= 0) return;
                    final data = {
                      'category': selectedCategory?['name'] ?? "Diğer",
                      'note': noteCtrl.text.trim(),
                      'amount': amount,
                      'date': existingItem?['date'] ?? DateTime.now().toIso8601String(),
                      'icon': selectedCategory?['icon'] is IconData ? (selectedCategory?['icon'] as IconData).codePoint : 58823,
                      'color': (selectedCategory?['color'] as Color? ?? primaryBlue).toARGB32(),
                    };
                    if (index != null) { spendingBox.putAt(index, data); } 
                    else { spendingBox.add(data); }
                    Navigator.pop(context);
                    setState(() {});
                  },
                  child: Text(existingItem == null ? l.saveTransaction : l.update),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    return Scaffold(
      body: SafeArea(
        bottom: false,
        child: ValueListenableBuilder(
          valueListenable: spendingBox.listenable(),
          builder: (context, Box box, _) {
            final List<MapEntry<int, dynamic>> filteredList = [];
            for (int i = 0; i < box.length; i++) {
              var item = box.getAt(i);
              DateTime d = DateTime.parse(item['date']);
              if (d.month == _selectedMonth && d.year == _selectedYear) filteredList.add(MapEntry(i, item));
            }
            final expenses = filteredList.reversed.toList();
            double total = expenses.fold(0.0, (prev, e) => prev + (e.value['amount'] as num));

            return CustomScrollView(
              slivers: [
                SliverToBoxAdapter(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(20, 16, 20, 8),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(l.periodLabel.toUpperCase(), style: VText.overline(c)),
                        const SizedBox(height: 4),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Text(l.mySpending, style: VText.display(c, size: 30)),
                            IconButton.filled(
                              onPressed: () => _showExpenseEditor(),
                              icon: const Icon(Icons.add_rounded),
                            ),
                          ],
                        ),
                        const SizedBox(height: 8),
                        GestureDetector(
                          onTap: _showMonthPicker,
                          child: Row(
                            children: [
                              Text(DateFormat('MMMM yyyy', context.dateLocale).format(DateTime(_selectedYear, _selectedMonth)), 
                                style: VText.label(c, color: c.accent)),
                              Icon(Icons.keyboard_arrow_down_rounded, color: c.accent, size: 18),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),

                SliverToBoxAdapter(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
                    child: VCard(
                      padding: const EdgeInsets.all(20),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(l.totalSpending, style: VText.caption(c)),
                                const SizedBox(height: 6),
                                FittedBox(
                                  fit: BoxFit.scaleDown,
                                  child: Text(_m.money(total), style: VText.display(c, size: 34)),
                                ),
                              ],
                            ),
                          ),
                          VBadge(l.transactionCount(expenses.length)),
                        ],
                      ),
                    ),
                  ),
                ),

                SliverToBoxAdapter(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(20, 8, 20, 8),
                    child: Text(l.transactionsHeader.toUpperCase(), style: VText.overline(c)),
                  ),
                ),

                expenses.isEmpty 
                ? SliverToBoxAdapter(
                    child: Padding(
                      padding: const EdgeInsets.only(top: 80),
                      child: Center(child: Text(l.noTransactionsYet, style: VText.body(c, color: c.textSubtle))),
                    ),
                  )
                : SliverPadding(
                    padding: const EdgeInsets.fromLTRB(16, 0, 16, 110),
                    sliver: SliverList(
                      delegate: SliverChildBuilderDelegate(
                        (context, index) {
                          final entry = expenses[index];
                          return _buildDismissibleItem(entry.value, entry.key);
                        },
                        childCount: expenses.length,
                      ),
                    ),
                  ),
              ],
            );
          },
        ),
      ),
    );
  }

  // --- SOLA ÇEKİNCE SİLME ÖZELLİKLİ İTEM ---
  Widget _buildDismissibleItem(Map e, int originalIndex) {
    final l = context.l10n;
    return Dismissible(
      key: Key(e['date'] + originalIndex.toString()), // Eşsiz anahtar
      direction: DismissDirection.endToStart, // Sadece sola çekince
      background: Container(
        margin: const EdgeInsets.only(bottom: 8),
        decoration: BoxDecoration(
          color: c.danger,
          borderRadius: BorderRadius.circular(VRadius.card),
        ),
        alignment: Alignment.centerRight,
        padding: const EdgeInsets.only(right: 20),
        child: const Icon(Icons.delete_outline_rounded, color: Colors.white, size: 24),
      ),
      onDismissed: (direction) async {
        final messenger = ScaffoldMessenger.of(context);
        await spendingBox.deleteAt(originalIndex);
        if (!mounted) return;
        setState(() {});
        messenger.showSnackBar(
          SnackBar(
            content: Text(l.transactionDeleted),
          ),
        );
      },
      child: Container(
        margin: const EdgeInsets.only(bottom: 8),
        decoration: c.card(),
        child: ListTile(
          onTap: () => _showExpenseEditor(existingItem: e, index: originalIndex),
          leading: VIconBox(_iconFor(e['icon'] as int?), color: e['color'] != null ? Color(e['color']) : c.accent),
          title: Text(e['note']?.isNotEmpty == true ? e['note'] : categoryLabel(l, e['category'] as String)),
          subtitle: Text(DateFormat('d MMMM', context.dateLocale).format(DateTime.parse(e['date']))),
          trailing: Text("−${_m.money(e['amount'] as num)}", style: VText.amount(c)),
        ),
      ),
    );
  }
}

// Kayıtlarda simge sayısal kod olarak tutuluyor. IconData'yı çalışma anında
// üretmek iOS release derlemesindeki simge küçültmeyi (tree shaking) bozar;
// bu yüzden kod, sabit kategori simgelerinden birine eşlenir.
IconData _iconFor(int? codePoint) {
  if (codePoint != null) {
    for (final c in AppData.categories) {
      final IconData icon = c['icon'] as IconData;
      if (icon.codePoint == codePoint) return icon;
    }
  }
  return Icons.grid_view_rounded;
}
