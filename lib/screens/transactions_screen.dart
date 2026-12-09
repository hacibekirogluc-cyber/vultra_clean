import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:hive_flutter/hive_flutter.dart';
import 'package:intl/intl.dart';

import '../categories.dart';
import '../finance.dart';
import '../l10n/labels.dart';
import '../market.dart';
import '../theme/app_theme.dart';
import '../widgets/expense_sheet.dart';
import 'quick_setup_screen.dart';

/// Harcamalar: seçili ayın gün gün defteri ve kategori dağılımı.
class TransactionsScreen extends StatefulWidget {
  const TransactionsScreen({super.key});

  @override
  State<TransactionsScreen> createState() => _TransactionsScreenState();
}

class _TransactionsScreenState extends State<TransactionsScreen> {
  final Box spendingBox = Hive.box('spending');
  int _selectedYear = DateTime.now().year;
  int _selectedMonth = DateTime.now().month;

  VColors get c => context.vc;
  MarketSettings get _m => MarketSettings.instance;

  void _showMonthPicker() {
    showModalBottomSheet(
      context: context,
      builder: (context) => SizedBox(
        height: 360,
        child: Padding(
          padding: const EdgeInsets.only(top: 12, bottom: 8),
          child: Column(
            children: [
              const VSheetHandle(),
              Text(context.l10n.selectPeriod, style: VText.title(c, size: 18)),
              const SizedBox(height: 8),
              Expanded(
                child: CupertinoTheme(
                  data: const CupertinoThemeData(brightness: Brightness.dark),
                  child: CupertinoDatePicker(
                    mode: CupertinoDatePickerMode.monthYear,
                    initialDateTime: DateTime(_selectedYear, _selectedMonth),
                    onDateTimeChanged: (DateTime d) => setState(() {
                      _selectedMonth = d.month;
                      _selectedYear = d.year;
                    }),
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.all(20),
                child: SizedBox(
                  width: double.infinity,
                  child: ElevatedButton(onPressed: () => Navigator.pop(context), child: Text(context.l10n.ok)),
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
    return ValueListenableBuilder(
      valueListenable: spendingBox.listenable(),
      builder: (context, Box box, _) {
        final l = context.l10n;
        final entries = <MapEntry<dynamic, Map>>[];
        for (final key in box.keys) {
          final v = box.get(key);
          if (v is! Map) continue;
          final d = Finance.dateOf(v);
          if (d != null && d.month == _selectedMonth && d.year == _selectedYear) entries.add(MapEntry(key, v));
        }
        entries.sort((a, b) => Finance.dateOf(b.value)!.compareTo(Finance.dateOf(a.value)!));
        final double total = entries.fold(0.0, (s, e) => s + ((e.value['amount'] ?? 0) as num).toDouble());

        // Önceki ay karşılaştırması
        final prev = DateTime(_selectedYear, _selectedMonth - 1);
        final double prevTotal = Finance.monthSpending(box, prev.year, prev.month);

        return VPage(
          title: l.mySpending,
          overline: l.periodLabel,
          trailing: VGlassIconButton(icon: VIcons.plus, onTap: () => showExpenseSheet(context)),
          header: _hero(l, total, prevTotal, entries.length),
          slivers: [
            if (entries.isNotEmpty) VSliverBox(child: _breakdown(l, entries, total)),
            SliverToBoxAdapter(child: VSectionHeader(l.transactionsHeader)),
            if (entries.isEmpty)
              VSliverBox(
                child: VEmptyState(
                  icon: VIcons.receipt,
                  title: l.noTransactionsYet,
                  body: l.homeNoActivityBody,
                  actionLabel: l.homeAddExpense,
                  onAction: () => showExpenseSheet(context),
                ),
              ),
            if (entries.isEmpty)
              VSliverBox(
                padding: const EdgeInsets.fromLTRB(16, 6, 16, 0),
                child: Center(
                  child: TextButton.icon(
                    onPressed: () => openQuickSetup(context),
                    icon: const Icon(VIcons.handTap, size: 18),
                    label: Text(l.emptyQsLink),
                  ),
                ),
              )
            else
              ..._ledger(l, entries),
          ],
        );
      },
    );
  }

  Widget _hero(AppLocalizations l, double total, double prevTotal, int count) {
    const white70 = Color(0xB3FFFFFF);
    final String month = capFirst(DateFormat('MMMM yyyy', context.dateLocale).format(DateTime(_selectedYear, _selectedMonth)), context.dateLocale);
    final double change = prevTotal > 0 ? (total - prevTotal) / prevTotal : 0;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        GestureDetector(
          onTap: _showMonthPicker,
          child: VChip(children: [
            const Icon(VIcons.calendarBlank, size: 14, color: Colors.white),
            const SizedBox(width: 6),
            Text(month, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: Colors.white)),
            const SizedBox(width: 4),
            const Icon(VIcons.caretDown, size: 12, color: Colors.white),
          ]),
        ),
        const SizedBox(height: 16),
        Text(l.totalSpending, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w500, color: white70)),
        const SizedBox(height: 4),
        FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.centerLeft,
          child: Text(_m.money(total), style: VText.display(c, size: 42).copyWith(color: Colors.white)),
        ),
        const SizedBox(height: 10),
        Wrap(spacing: 8, runSpacing: 8, children: [
          VChip(children: [Text(l.transactionCount(count), style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: Colors.white))]),
          if (prevTotal > 0)
            VChip(children: [
              Icon(change > 0 ? VIcons.trendUp : VIcons.trendDown, size: 14, color: change > 0 ? const Color(0xFFFFB3B1) : const Color(0xFF8EF0C4)),
              const SizedBox(width: 6),
              Text(l.vsLastMonth(NumberFormat.percentPattern(context.dateLocale).format(change.abs())),
                  style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: Colors.white)),
            ]),
        ]),
      ],
    );
  }

  /// Kategori dağılımı: renkli şerit + ilk 4 kategori.
  Widget _breakdown(AppLocalizations l, List<MapEntry<dynamic, Map>> entries, double total) {
    final Map<String, double> byCat = {};
    for (final e in entries) {
      final id = (e.value['category'] ?? 'Diğer').toString();
      byCat[id] = (byCat[id] ?? 0) + ((e.value['amount'] ?? 0) as num).toDouble();
    }
    final sorted = byCat.entries.toList()..sort((a, b) => b.value.compareTo(a.value));
    return VCard(
      padding: const EdgeInsets.all(18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(l.byCategory, style: VText.heading(c)),
          const SizedBox(height: 12),
          VMeter(parts: [for (final e in sorted) (e.value / total, SpendCategories.of(e.key).color)]),
          const SizedBox(height: 14),
          for (final e in sorted.take(4))
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: Row(children: [
                VTile(icon: SpendCategories.of(e.key).icon, colors: SpendCategories.of(e.key).colors, size: 28),
                const SizedBox(width: 10),
                Expanded(child: Text(categoryLabel(l, e.key), style: VText.body(c))),
                Text(NumberFormat.percentPattern(context.dateLocale).format(e.value / total), style: VText.caption(c)),
                const SizedBox(width: 12),
                Text(_m.moneyWhole(e.value), style: VText.amount(c)),
              ]),
            ),
        ],
      ),
    );
  }

  List<Widget> _ledger(AppLocalizations l, List<MapEntry<dynamic, Map>> entries) {
    final Map<DateTime, List<MapEntry<dynamic, Map>>> byDay = {};
    for (final e in entries) {
      final d = Finance.dateOf(e.value)!;
      byDay.putIfAbsent(DateTime(d.year, d.month, d.day), () => []).add(e);
    }
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final out = <Widget>[];
    byDay.forEach((day, items) {
      final double dayTotal = items.fold(0.0, (s, e) => s + ((e.value['amount'] ?? 0) as num).toDouble());
      final String label = day == today
          ? l.today
          : day == today.subtract(const Duration(days: 1))
              ? l.yesterday
              : DateFormat('d MMMM, EEEE', context.dateLocale).format(day);
      out.add(SliverToBoxAdapter(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 14, 20, 8),
          child: Row(children: [
            Expanded(child: Text(label.toUpperCase(), style: VText.overline(c))),
            Text('−${_m.moneyWhole(dayTotal)}', style: VText.overline(c)),
          ]),
        ),
      ));
      out.add(VSliverBox(
        child: VGroup(children: [for (final e in items) _row(l, e)]),
      ));
    });
    return out;
  }

  Widget _row(AppLocalizations l, MapEntry<dynamic, Map> e) {
    final item = e.value;
    final d = Finance.dateOf(item)!;
    return Dismissible(
      key: ValueKey(e.key),
      direction: DismissDirection.endToStart,
      background: Container(
        color: c.danger,
        alignment: Alignment.centerRight,
        padding: const EdgeInsets.only(right: 20),
        child: const Icon(VIcons.trash, color: Colors.white, size: 22),
      ),
      onDismissed: (_) async {
        final messenger = ScaffoldMessenger.of(context);
        final String deleted = l.transactionDeleted;
        await spendingBox.delete(e.key);
        messenger.showSnackBar(SnackBar(content: Text(deleted)));
      },
      child: VLedgerRow(
        leading: SpendTile(categoryId: item['category']?.toString(), note: item['note']?.toString()),
        title: spendTitle(l, item),
        subtitle: '${categoryLabel(l, (item['category'] ?? 'Diğer').toString())} · ${DateFormat.Hm(context.dateLocale).format(d)}',
        amount: '−${_m.money(item['amount'] as num)}',
        onTap: () => showExpenseSheet(context, existingKey: e.key, existing: item),
      ),
    );
  }
}
