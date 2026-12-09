import 'dart:math';

import 'package:flutter/material.dart';
import 'package:hive_flutter/hive_flutter.dart';
import 'package:intl/intl.dart';

import '../categories.dart';
import '../finance.dart';
import '../l10n/labels.dart';
import '../market.dart';
import '../premium.dart';
import '../theme/app_theme.dart';
import '../widgets/premium_gate.dart';

class AnalysisScreen extends StatefulWidget {
  const AnalysisScreen({super.key});

  @override
  State<AnalysisScreen> createState() => _AnalysisScreenState();
}

class _AnalysisScreenState extends State<AnalysisScreen> {
  // 0: Özet, 1: Raporlar
  int _mainTab = 0;

  // 0: Harcamalar, 1: Kredi kartı, 2: Kredi
  int _reportSubTab = 0;

  DateTime _selectedDate = DateTime.now();
  DateTime _startDate = DateTime(DateTime.now().year, DateTime.now().month, 1);
  DateTime _endDate = DateTime(DateTime.now().year, DateTime.now().month + 1, 0);

  final Box incomeBox = Hive.box('incomes');
  final Box spendingBox = Hive.box('spending');
  List<Map<String, dynamic>> _allDebts = [];

  VColors get c => context.vc;
  MarketSettings get _m => MarketSettings.instance;

  @override
  void initState() {
    super.initState();
    PremiumService.instance.addListener(_onPremiumChanged);
    Finance.debtsRevision.addListener(_loadData);
    _loadData();
  }

  @override
  void dispose() {
    PremiumService.instance.removeListener(_onPremiumChanged);
    Finance.debtsRevision.removeListener(_loadData);
    super.dispose();
  }

  void _onPremiumChanged() {
    if (!mounted) return;
    setState(() {
      // Premium bitince sınır dışındaki görünümden bu aya / harcama raporuna dön.
      if (!FreeLimits.isPremium) {
        final now = DateTime.now();
        _selectedDate = now;
        _startDate = DateTime(now.year, now.month, 1);
        _endDate = DateTime(now.year, now.month + 1, 0);
        if (_reportSubTab == 1) _reportSubTab = 0;
      }
    });
  }

  /// Ücretsiz sürümde yalnızca bu ay; başka bir aya geçmek Premium ister.
  void _changeMonth(DateTime d) {
    if (!FreeLimits.canViewMonth(d)) {
      showPremiumGate(context, context.l10n.limitAnalysisHistory);
      return;
    }
    setState(() => _selectedDate = d);
  }

  void _pickRangeDate(DateTime d, ValueChanged<DateTime> apply) {
    if (!FreeLimits.canViewMonth(d)) {
      showPremiumGate(context, context.l10n.limitAnalysisHistory);
      return;
    }
    setState(() => apply(d));
  }

  Future<void> _loadData() async {
    final debts = await Finance.loadDebtMaps();
    if (mounted) setState(() => _allDebts = debts);
  }

  // --- HESAPLAR ------------------------------------------------------------

  double get totalIncome => Finance.monthlyNetIncome(incomeBox, _selectedDate.year, _selectedDate.month);

  double get totalSpending => Finance.monthSpending(spendingBox, _selectedDate.year, _selectedDate.month);

  /// Kredi taksitleri ve ek hesap faizi (kart harcamaları zaten harcamalarda).
  double get debtCosts => _allDebts
      .where((d) => d['type'] == DebtType.loan || d['type'] == DebtType.overdraft)
      .fold(0.0, (s, d) => s + Finance.monthlyDue(d));

  double get totalPaidLoans {
    double paid = 0;
    for (final item in spendingBox.values) {
      final String cat = (item['category'] ?? "").toString().toLowerCase();
      if (cat.contains("kredi") || cat.contains("banka") || cat.contains("borç") || cat.contains("loan") || cat.contains("debt")) {
        paid += ((item['amount'] ?? 0) as num).toDouble();
      }
    }
    return paid;
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    return ListenableBuilder(
      listenable: Listenable.merge([incomeBox.listenable(), spendingBox.listenable()]),
      builder: (context, _) => VPage(
        title: l.navAnalysis,
        overline: l.analysisOverline,
        header: VSegmented<int>(
          values: const [0, 1],
          labels: [l.tabSummary, l.tabReports],
          selected: _mainTab,
          onChanged: (v) => setState(() => _mainTab = v),
        ),
        heroHeight: 300,
        slivers: _mainTab == 0 ? _summarySlivers() : _reportSlivers(),
      ),
    );
  }

  // --- 1. ÖZET -------------------------------------------------------------

  List<Widget> _summarySlivers() {
    final l = context.l10n;
    final double inc = totalIncome;
    final double spend = totalSpending;
    final double debt = debtCosts;
    final double exp = spend + debt;
    final int days = DateTime(_selectedDate.year, _selectedDate.month + 1, 0).day;
    final double net = inc - exp;
    final double savingRate = inc > 0 ? (net / inc).clamp(-1.0, 1.0) : 0;

    // Kategori dağılımı
    final Map<String, double> byCat = {};
    for (final item in spendingBox.values) {
      final d = Finance.dateOf(item);
      if (d == null || d.month != _selectedDate.month || d.year != _selectedDate.year) continue;
      final id = (item['category'] ?? 'Diğer').toString();
      byCat[id] = (byCat[id] ?? 0) + ((item['amount'] ?? 0) as num).toDouble();
    }
    final cats = byCat.entries.toList()..sort((a, b) => b.value.compareTo(a.value));
    final pct = NumberFormat.percentPattern(context.dateLocale);

    return [
      VSliverBox(child: _monthNavigator()),
      VSliverBox(
        padding: const EdgeInsets.fromLTRB(16, 10, 16, 0),
        child: VCard(
          padding: const EdgeInsets.all(20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(l.netFlow, style: VText.caption(c)),
              const SizedBox(height: 6),
              FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(_m.money(net), style: VText.display(c, size: 38).copyWith(color: net >= 0 ? c.text : c.danger)),
              ),
              if (inc > 0) ...[
                const SizedBox(height: 4),
                Text(l.savingRate(pct.format(savingRate)), style: VText.caption(c, color: savingRate >= 0 ? c.success : c.danger)),
              ],
              const SizedBox(height: 16),
              if (inc > 0) ...[
                VMeter(parts: [(spend / inc, c.accent), (debt / inc, c.warning)]),
                const SizedBox(height: 16),
              ],
              Row(children: [
                Expanded(child: _miniStat(l.income, inc, c.success, VIcons.arrowCircleDown)),
                const SizedBox(width: 10),
                Expanded(child: _miniStat(l.expense, exp, c.danger, VIcons.receipt)),
              ]),
            ],
          ),
        ),
      ),
      VSliverBox(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
        child: VGroup(children: [
          VLedgerRow(
            leading: VTile(icon: VIcons.trendUp, colors: [c.success, const Color(0xFF0E8A5A)], size: 36),
            title: l.dailyAvgIncome,
            amount: _m.money(inc / days),
          ),
          VLedgerRow(
            leading: VTile(icon: VIcons.trendDown, colors: [const Color(0xFFFCA5A5), c.danger], size: 36),
            title: l.dailyAvgExpense,
            amount: _m.money(exp / days),
          ),
        ]),
      ),
      if (cats.isNotEmpty) ...[
        SliverToBoxAdapter(child: VSectionHeader(l.byCategory)),
        VSliverBox(
          child: VGroup(children: [
            for (final e in cats)
              VLedgerRow(
                leading: VTile(icon: SpendCategories.of(e.key).icon, colors: SpendCategories.of(e.key).colors),
                title: categoryLabel(l, e.key),
                subtitle: pct.format(spend > 0 ? e.value / spend : 0),
                amount: _m.money(e.value),
              ),
          ]),
        ),
      ],
    ];
  }

  // --- 2. RAPORLAR ---------------------------------------------------------

  List<Widget> _reportSlivers() {
    final l = context.l10n;
    final bool cardLocked = !FreeLimits.isPremium;
    return [
      VSliverBox(
        child: Row(
          children: [
            Expanded(child: _datePill(_startDate, (d) => _pickRangeDate(d, (v) => _startDate = v))),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 8),
              child: Icon(VIcons.arrowRight, color: c.textSubtle, size: 16),
            ),
            Expanded(child: _datePill(_endDate, (d) => _pickRangeDate(d, (v) => _endDate = v))),
          ],
        ),
      ),
      VSliverBox(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
        child: VSegmented<int>(
          values: const [0, 1, 2],
          labels: [l.reportSpending, l.reportCreditCards, l.reportLoans],
          selected: _reportSubTab,
          locked: cardLocked ? {1} : const {},
          onChanged: (v) {
            if (v == 1 && cardLocked) {
              showPremiumGate(context, l.limitCardReport);
              return;
            }
            setState(() => _reportSubTab = v);
          },
        ),
      ),
      if (_reportSubTab == 0) ..._spendingReport(),
      if (_reportSubTab == 1) VSliverBox(padding: const EdgeInsets.fromLTRB(16, 12, 16, 0), child: _cardReport()),
      if (_reportSubTab == 2) VSliverBox(padding: const EdgeInsets.fromLTRB(16, 12, 16, 0), child: _loanReport()),
    ];
  }

  List<Widget> _spendingReport() {
    final l = context.l10n;
    final filtered = spendingBox.values.where((item) {
      final d = Finance.dateOf(item);
      if (d == null) return false;
      return d.isAfter(_startDate.subtract(const Duration(days: 1))) && d.isBefore(_endDate.add(const Duration(days: 1)));
    }).toList();

    if (filtered.isEmpty) {
      return [
        VSliverBox(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
          child: VEmptyState(icon: VIcons.chartPieSlice, title: l.noSpendingInRange),
        ),
      ];
    }

    final Map<String, List<dynamic>> grouped = {};
    for (final item in filtered) {
      grouped.putIfAbsent((item['category'] ?? 'Diğer').toString(), () => []).add(item);
    }
    final keys = grouped.keys.toList()
      ..sort((a, b) => _sum(grouped[b]!).compareTo(_sum(grouped[a]!)));

    return [
      for (final cat in keys)
        VSliverBox(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
          child: VCard(
            padding: EdgeInsets.zero,
            child: Theme(
              data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
              child: ExpansionTile(
                shape: const Border(),
                collapsedShape: const Border(),
                tilePadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
                leading: VTile(icon: SpendCategories.of(cat).icon, colors: SpendCategories.of(cat).colors),
                title: Text(categoryLabel(l, cat), style: VText.body(c, weight: FontWeight.w600)),
                subtitle: Text(l.transactionCount(grouped[cat]!.length), style: VText.caption(c)),
                trailing: Text(_m.money(_sum(grouped[cat]!)), style: VText.amount(c)),
                children: [
                  for (final item in grouped[cat]!)
                    Container(
                      padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
                      decoration: BoxDecoration(border: Border(top: BorderSide(color: c.border, width: 0.5))),
                      child: Row(children: [
                        Expanded(
                          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                            Text(DateFormat('d MMMM, HH:mm', context.dateLocale).format(Finance.dateOf(item)!), style: VText.caption(c)),
                            if ((item['note'] ?? '').toString().isNotEmpty)
                              Padding(padding: const EdgeInsets.only(top: 2), child: Text(item['note'].toString(), style: VText.body(c))),
                          ]),
                        ),
                        Text("−${_m.money(item['amount'] as num)}", style: VText.amount(c, size: 14, weight: FontWeight.w500)),
                      ]),
                    ),
                ],
              ),
            ),
          ),
        ),
    ];
  }

  double _sum(List<dynamic> items) => items.fold(0.0, (s, i) => s + ((i['amount'] ?? 0) as num).toDouble());

  Widget _reportHeader(String label, double amount, double ratio, String ratioText, Color barColor) {
    return VCard(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: VText.caption(c)),
          const SizedBox(height: 6),
          FittedBox(fit: BoxFit.scaleDown, child: Text(_m.money(amount), style: VText.display(c, size: 32))),
          const SizedBox(height: 16),
          VProgress(value: ratio, color: barColor, height: 6),
          const SizedBox(height: 8),
          Align(alignment: Alignment.centerRight, child: Text(ratioText, style: VText.amount(c, size: 12, color: barColor))),
        ],
      ),
    );
  }

  Widget _noteStrip(IconData icon, String title, String value, List<Color> colors) {
    return VCard(
      padding: const EdgeInsets.all(14),
      child: Row(children: [
        VTile(icon: icon, colors: colors, size: 36),
        const SizedBox(width: 12),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(title, style: VText.caption(c)),
            const SizedBox(height: 2),
            Text(value, style: VText.amount(c, size: 14)),
          ]),
        ),
      ]),
    );
  }

  Widget _cardReport() {
    final l = context.l10n;
    final cards = _allDebts.where((d) => d['type'] == DebtType.creditCard).toList();

    final double totalDebt = cards.fold(0.0, (s, d) => s + ((d['amount'] ?? 0) as num).toDouble());
    final double totalLimit = cards.fold(0.0, (s, d) => s + ((d['limit'] ?? 0) as num).toDouble());
    final double usage = totalLimit > 0 ? (totalDebt / totalLimit).clamp(0.0, 1.0) : 0.0;
    double maxDebt = 0;
    String maxDebtBank = "-";
    for (final card in cards) {
      final double amt = ((card['amount'] ?? 0) as num).toDouble();
      if (amt > maxDebt) {
        maxDebt = amt;
        maxDebtBank = card['bankName'].toString();
      }
    }

    // Asgari ödeme banka ekranındaki kuralla aynı: TR %20/%40, ABD %2 (en az 25$).
    double minPayment = 0;
    for (final card in cards) {
      final double amt = ((card['amount'] ?? 0) as num).toDouble();
      if (_m.isUS) {
        minPayment += max(amt * 0.02, min(amt, 25.0));
      } else {
        minPayment += amt * ((((card['limit'] ?? 0) as num) > 100000) ? 0.40 : 0.20);
      }
    }
    final List<int> statementDays = cards
        .where((card) => card['statementDay'] != null)
        .map((card) => card['statementDay'] as int)
        .toSet()
        .toList()
      ..sort();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _reportHeader(l.totalCardDebt, totalDebt, usage,
            l.limitUsage(NumberFormat.percentPattern(context.dateLocale).format(usage)), c.warning),
        const SizedBox(height: 12),
        _infoGrid([
          _infoBox(VIcons.creditCard, "${cards.length}", l.activeCards, const [Color(0xFF93C5FD), Color(0xFF2563EB)]),
          _infoBox(VIcons.trendUp, _m.money(maxDebt), l.highestDebt(maxDebtBank), const [Color(0xFFFCA5A5), Color(0xFFDC2626)]),
          _infoBox(VIcons.coins, _m.money(minPayment), l.estimatedMinimum, const [Color(0xFFFCD34D), Color(0xFFD97706)]),
          _infoBox(VIcons.wallet, _m.money(totalDebt), l.homeTotalDebt, const [Color(0xFF94A3B8), Color(0xFF475569)]),
        ]),
        const SizedBox(height: 12),
        _noteStrip(VIcons.calendarCheck, l.statementDays, statementDays.isEmpty ? "-" : statementDays.join(", "),
            const [Color(0xFFFCD34D), Color(0xFFD97706)]),
      ],
    );
  }

  Widget _loanReport() {
    final l = context.l10n;
    final loans = _allDebts.where((d) => d['type'] == DebtType.loan).toList();
    final double total = loans.fold(0.0, (s, d) => s + ((d['amount'] ?? 0) as num).toDouble());
    final double monthly = loans.fold(0.0, (s, d) => s + ((d['monthlyInstallment'] ?? 0) as num).toDouble());
    final double paidTotal = totalPaidLoans;
    final double paidRatio = (total + paidTotal) > 0 ? paidTotal / (total + paidTotal) : 0.0;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _reportHeader(l.totalLoanStatus, total, paidRatio,
            l.percentPaid(NumberFormat.percentPattern(context.dateLocale).format(paidRatio)), c.success),
        const SizedBox(height: 12),
        _infoGrid([
          _infoBox(VIcons.bank, "${loans.length}", l.activeLoans, const [Color(0xFFA5B4FC), Color(0xFF4F46E5)]),
          _infoBox(VIcons.calendarBlank, _m.money(monthly), l.monthlyInstallment, const [Color(0xFFFCD34D), Color(0xFFD97706)]),
          _infoBox(VIcons.checkCircle, _m.money(paidTotal), l.totalPaid, const [Color(0xFF6EE7B7), Color(0xFF047857)]),
          _infoBox(VIcons.hourglass, _m.money(total), l.remainingDebt, const [Color(0xFFFCA5A5), Color(0xFFDC2626)]),
        ]),
        const SizedBox(height: 12),
        _noteStrip(VIcons.calendarCheck, l.estimatedEndDate, _calcEndDate(total, monthly), const [Color(0xFF6EE7B7), Color(0xFF047857)]),
      ],
    );
  }

  // --- YARDIMCILAR ---------------------------------------------------------

  Widget _monthNavigator() {
    final String label = capFirst(DateFormat('MMMM yyyy', context.dateLocale).format(_selectedDate), context.dateLocale);
    return Row(mainAxisAlignment: MainAxisAlignment.center, children: [
      IconButton(
        icon: Icon(VIcons.caretLeft, color: c.textMuted, size: 18),
        onPressed: () => _changeMonth(DateTime(_selectedDate.year, _selectedDate.month - 1)),
      ),
      Text(label, style: VText.heading(c)),
      IconButton(
        icon: Icon(VIcons.caretRight, color: c.textMuted, size: 18),
        onPressed: () => _changeMonth(DateTime(_selectedDate.year, _selectedDate.month + 1)),
      ),
    ]);
  }

  Widget _datePill(DateTime date, ValueChanged<DateTime> onPick) {
    return GestureDetector(
      onTap: () async {
        final int y = DateTime.now().year;
        final DateTime? picked = await showDatePicker(context: context, initialDate: date, firstDate: DateTime(y - 5), lastDate: DateTime(y + 5));
        if (picked != null) onPick(picked);
      },
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        decoration: c.card(radius: VRadius.md),
        child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
          Icon(VIcons.calendarBlank, size: 14, color: c.textSubtle),
          const SizedBox(width: 6),
          Text(DateFormat('d MMM yyyy', context.dateLocale).format(date), style: VText.label(c, color: c.text)),
        ]),
      ),
    );
  }

  Widget _miniStat(String label, double val, Color col, IconData icon) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: c.inset(radius: VRadius.md),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Icon(icon, size: 14, color: col),
          const SizedBox(width: 6),
          Text(label, style: VText.caption(c)),
        ]),
        const SizedBox(height: 6),
        FittedBox(fit: BoxFit.scaleDown, child: Text(_m.money(val), style: VText.amount(c, size: 17))),
      ]),
    );
  }

  Widget _infoGrid(List<Widget> children) => GridView.count(
        padding: EdgeInsets.zero,
        shrinkWrap: true,
        physics: const NeverScrollableScrollPhysics(),
        crossAxisCount: 2,
        crossAxisSpacing: 10,
        mainAxisSpacing: 10,
        childAspectRatio: 1.45,
        children: children,
      );

  Widget _infoBox(IconData icon, String val, String label, List<Color> colors) {
    return VCard(
      padding: const EdgeInsets.all(14),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
        VTile(icon: icon, colors: colors, size: 30),
        Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          FittedBox(fit: BoxFit.scaleDown, child: Text(val, style: VText.amount(c, size: 17))),
          const SizedBox(height: 2),
          Text(label, maxLines: 1, overflow: TextOverflow.ellipsis, style: VText.caption(c)),
        ]),
      ]),
    );
  }

  String _calcEndDate(double total, double monthly) {
    if (monthly <= 0) return context.l10n.unknown;
    final int months = (total / monthly).ceil();
    final DateTime now = DateTime.now();
    return capFirst(DateFormat('MMMM yyyy', context.dateLocale).format(DateTime(now.year, now.month + months)), context.dateLocale);
  }
}
