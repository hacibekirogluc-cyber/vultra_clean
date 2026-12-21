import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:hive_flutter/hive_flutter.dart';
import 'package:intl/intl.dart';

import '../categories.dart';
import '../statement/statement_reader.dart';
import '../statement/merchants.dart' show fold;
import '../widgets/statement_sheet.dart';
import '../finance.dart';
import '../l10n/labels.dart';
import '../theme/app_theme.dart';
import '../theme/vultra.dart';
import '../widgets/expense_sheet.dart';
import '../widgets/spend_ring.dart';
import 'quick_setup_screen.dart';

/// Harcamalar: seçili ayın gün gün defteri ve kategori dağılımı.
class TransactionsScreen extends StatefulWidget {
  const TransactionsScreen({super.key});

  @override
  State<TransactionsScreen> createState() => _TransactionsScreenState();
}

class _TransactionsScreenState extends State<TransactionsScreen> {
  final Box spendingBox = Hive.box('spending');
  String _query = '';
  int _selectedYear = DateTime.now().year;
  int _selectedMonth = DateTime.now().month;

  VColors get c => context.vc;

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
                  data: CupertinoThemeData(brightness: c.isDark ? Brightness.dark : Brightness.light),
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

        final matches = entries.where((e) => fold('${spendTitle(l, e.value)} ${e.value["note"]} ${e.value["category"]} ${e.value["amount"]}').contains(_query)).toList();
        // Önceki ay karşılaştırması
        final prev = DateTime(_selectedYear, _selectedMonth - 1);
        final double prevTotal = Finance.monthSpending(box, prev.year, prev.month);

        return VPage(
          editorial: true, branded: true,
          title: l.mySpending,
          overline: l.periodLabel,
          trailing: VGlassIconButton(icon: VIcons.plus, onTap: () => showExpenseSheet(context)),
          header: _hero(l, total, prevTotal, entries.length),
          slivers: [

            if (entries.isEmpty) SliverToBoxAdapter(child: VSectionHeader(l.transactionsHeader)),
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
              ..._ledger(l, matches),
            if (entries.isNotEmpty && matches.isEmpty)
              VSliverBox(child: Center(child: Text(context.dateLocale == 'tr' ? 'İşlem bulunamadı' : 'No matches'))),
            if (matches.isNotEmpty) VSliverBox(child: _breakdown(l, matches, total)),
          ],
        );
      },
    );
  }

  Widget _hero(AppLocalizations l, double total, double prevTotal, int count) {
    final String month = capFirst(DateFormat('MMMM yyyy', context.dateLocale).format(DateTime(_selectedYear, _selectedMonth)), context.dateLocale);
    final double change = prevTotal > 0 ? (total - prevTotal) / prevTotal : 0;
    final c = context.vc;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        GestureDetector(
          onTap: _showMonthPicker,
          child: VChip(children: [
            Icon(VIcons.calendarBlank, size: 14, color: c.accent),
            const SizedBox(width: 6),
            Text(month, style: VText.label(c, color: c.text).copyWith(fontWeight: FontWeight.w600)),
            const SizedBox(width: 4),
            Icon(VIcons.caretDown, size: 12, color: c.textMuted),
          ]),
        ),
        const SizedBox(height: 16),
        Text(l.totalSpending, style: VText.body(c, color: c.textMuted, weight: FontWeight.w500)),
        const SizedBox(height: 4),
        MoneyFocus(total),
        const SizedBox(height: 16),
        TextField(key: const Key('entry-search'), onChanged: (v) => setState(() => _query = fold(v.trim())),
          decoration: InputDecoration(
            hintText: context.dateLocale == 'tr' ? 'İşlem ara' : 'Search transactions',
            filled: true, fillColor: c.surface.withValues(alpha: .67), isDense: true,
            prefixIcon: Icon(VIconsLine.magnifyingGlass, color: c.textMuted, size: 19),
            border: OutlineInputBorder(borderRadius: BorderRadius.circular(19), borderSide: BorderSide(color: c.glassEdge)))),
        if (StatementReader.isAvailable) ...[
          const SizedBox(height: 12),
          Material(color: charcoal, borderRadius: BorderRadius.circular(17), child: InkWell(
            borderRadius: BorderRadius.circular(17), onTap: () => uploadStatement(context),
            child: Padding(padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14), child: Row(children: [
              const Icon(VIconsLine.filePdf, color: lime), const SizedBox(width: 10),
              Expanded(child: Text(l.statementUpload, style: VText.body(c, color: Colors.white, weight: FontWeight.w600))),
              const Icon(VIconsLine.arrowRight, color: lime),
            ])))),
        ],
        if (prevTotal > 0) const SizedBox(height: 10),
        if (prevTotal > 0) Wrap(spacing: 8, runSpacing: 8, children: [
          VChip(children: [Text(l.transactionCount(count), style: VText.label(c, color: c.text))]),
          VChip(children: [
              Icon(change > 0 ? VIcons.trendUp : VIcons.trendDown, size: 14, color: change > 0 ? c.danger : c.success),
              const SizedBox(width: 6),
              Text(l.vsLastMonth(NumberFormat.percentPattern(context.dateLocale).format(change.abs())),
                  style: VText.label(c, color: c.text)),
            ]),
        ]),
      ],
    );
  }

  /// Kategori dağılımı: halka ve en büyük kategoriler.
  Widget _breakdown(AppLocalizations l, List<MapEntry<dynamic, Map>> entries, double total) {
    return VBoldTile(
      color: c.surface,
      height: null,
      padding: const EdgeInsets.fromLTRB(16, 18, 14, 18),
      child: SpendRing(spendByCategory(entries.map((e) => e.value))),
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
            Expanded(child: Text(label, style: VText.title(c, size: 19))),
            Flexible(child: FittedBox(fit: BoxFit.scaleDown, child: Text(ledgerMoney(dayTotal), style: VText.label(c)))),
          ]),
        ),
      ));
      out.add(VSliverBox(
        child: Column(children: [for (final e in items) _row(l, e)]),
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
      child: VLedgerRow(featured: true, inset: 4,
        leading: LedgerIcon(SpendCategories.of((item['category'] ?? 'Diğer').toString()).icon, purple: item['category'] == 'Giyim', mint: item['category'] == 'Kahve'),
        title: spendTitle(l, item),
        subtitle: '${categoryLabel(l, (item['category'] ?? 'Diğer').toString())}, ${DateFormat.Hm(context.dateLocale).format(d)}',
        amount: ledgerMoney(-(item['amount'] as num)),
        amountColor: (item['amount'] as num) < 0 ? c.success : null,
        onTap: () => showExpenseSheet(context, existingKey: e.key, existing: item),
      ),
    );
  }
}
