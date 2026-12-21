import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:hive_flutter/hive_flutter.dart';
import 'package:intl/intl.dart';

import '../categories.dart';
import '../debt.dart';
import '../finance.dart';
import '../l10n/labels.dart';
import '../market.dart';
import '../premium.dart';
import '../payment_plan.dart';
import '../widgets/cash_plan.dart';
import '../widgets/month_summary.dart';
import '../theme/app_theme.dart';
import '../theme/vultra.dart';
import '../widgets/premium_gate.dart';
import '../widgets/spend_ring.dart';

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

  // Harcama özeti yalnızca seçilen dönemin hareketlerinden üretilir.
  double get totalPaidLoans {
    double paid = 0;
    for (final loan in _allDebts.where((d) => d['type'] == DebtType.loan)) {
      final history = loan['paymentHistory'];
      if (history is List) {
        for (final row in history.whereType<Map>()) {
          paid += (row['amount'] as num?)?.toDouble() ?? 0;
        }
      }
    }
    return paid;
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    return ListenableBuilder(
      listenable: Listenable.merge([incomeBox.listenable(), spendingBox.listenable(), Hive.box('settings').listenable()]),
      builder: (context, _) => VPage(
          editorial: true, branded: true,
        title: l.navAnalysis,
        overline: l.analysisOverline,
        trailing: TextButton(onPressed: () => setState(() => _mainTab = 1 - _mainTab),
            child: Text(_mainTab == 0 ? l.tabReports : l.tabSummary, style: VText.body(c, weight: FontWeight.w600))),
        header: _mainTab == 0 ? _monthNavigator(on: context.vc) : null,
        slivers: _mainTab == 0 ? _summarySlivers() : _reportSlivers(),
      ),
    );
  }

  // --- 1. ÖZET -------------------------------------------------------------

  List<Widget> _summarySlivers() {
    final l = context.l10n;
    final double inc = totalIncome;
    final double exp = totalSpending;
    final int days = DateTime(_selectedDate.year, _selectedDate.month + 1, 0).day;
    final double net = inc - exp;
    final now = DateTime.now();
    final current = now.month == _selectedDate.month && now.year == _selectedDate.year;
    final debts = _allDebts.map(Debt.fromJson).toList();
    final split = Finance.monthSpendingSplit(spendingBox, _selectedDate.year, _selectedDate.month);
    final tr = context.dateLocale == 'tr';

    // Kategori dağılımı
    final Map<String, double> byCat = {};
    for (final item in spendingBox.values) {
      final d = Finance.dateOf(item);
      if (d == null || d.month != _selectedDate.month || d.year != _selectedDate.year) continue;
      final id = (item['category'] ?? 'Diğer').toString();
      byCat[id] = (byCat[id] ?? 0) + ((item['amount'] ?? 0) as num).toDouble();
    }
    final cats = byCat.entries.toList()..sort((a, b) => b.value.compareTo(a.value));
    final positive = cats.fold<double>(0, (sum, e) => sum + math.max(0.0, e.value));
    final pct = NumberFormat.percentPattern(context.dateLocale);

    return [
      VSliverBox(padding: const EdgeInsets.fromLTRB(16, 0, 16, 8), child: Column(children: [
        Text(l.totalSpending, style: VText.body(c, color: c.textMuted)),
        const SizedBox(height: 4),
        MoneyFocus(exp),
        const SizedBox(height: 18),
        BudgetBand(dual: true, label: tr ? 'Ödeme yöntemi · Nakit' : 'Payment · Cash', ratio: exp > 0 ? (split.cash / exp).clamp(0.0, 1.0).toDouble() : 0,
          left: "${tr ? 'Nakit' : 'Cash'}  ${ledgerMoney(split.cash)}",
          right: "${tr ? 'Kart' : 'Card'}  ${ledgerMoney(split.card)}"),
      ])),
      if (cats.isNotEmpty) ...[
        SliverToBoxAdapter(child: VSectionHeader(l.byCategory)),
        VSliverBox(
          child: Column(children: [
            for (final e in cats)
              VLedgerRow(featured: true, inset: 4,
                leading: LedgerIcon(SpendCategories.of(e.key).icon, purple: cats.indexOf(e).isOdd, mint: cats.indexOf(e) % 4 == 2),
                title: categoryLabel(l, e.key),
                subtitle: e.value < 0 ? l.stRefunds : pct.format(positive > 0 ? e.value / positive : 0),
                amount: ledgerMoney(e.value),
              ),
          ]),
        ),
      ],
      if (current)
        VSliverBox(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
          child: CashPlan(
            split: MonthSplit.of(opening: Finance.opening(now), income: inc, cashSpending: split.cash,
                debts: debts, now: now),
            months: PaymentPlan.upcoming(now, debts, spendingBox.values),
          ),
        ),
      VSliverBox(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 0),
        child: Builder(builder: (context) {
          final Color tone = net >= 0 ? c.success : c.danger;
          final Color ink = c.text;
          return VBoldTile(
            color: c.surface,
            height: null,
            padding: const EdgeInsets.all(18),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(tr ? 'Gelir − harcamalar' : 'Income − spending', style: VBoldTile.title(ink)),
                FittedBox(fit: BoxFit.scaleDown, child: Text(_m.money(net), style: VBoldTile.figure(tone, size: 36))),
                Text(tr ? 'Kart alışverişleri dahil. Borç ödemeleri hariç.' : 'Includes card purchases. Excludes debt payments.', style: VText.caption(c)),
                const SizedBox(height: 14),
                if (inc > 0) ...[
                  ClipRRect(
                    borderRadius: BorderRadius.circular(5),
                    child: LinearProgressIndicator(value: (exp / inc).clamp(0.0, 1.0), minHeight: 10, color: tone, backgroundColor: c.track),
                  ),
                  const SizedBox(height: 14),
                ],
                Row(children: [
                  Expanded(child: _boldStat(l.income, inc, ink)),
                  Expanded(child: _boldStat(l.expense, exp, ink)),
                ]),
              ],
            ),
          );
        }),
      ),
      VSliverBox(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
        child: Row(children: [
          Expanded(
            child: VBoldTile(
              color: c.surface,
              height: 128,
              child: _dailyTile(l.dailyAvgExpense, _m.money(exp / days), c.text, VIcons.trendDown, c.warning),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: VBoldTile(
              color: c.surface,
              height: 128,
              child: _dailyTile(l.dailyAvgIncome, _m.money(inc / days), c.text, VIcons.trendUp, c.success),
            ),
          ),
        ]),
      ),
      if (cats.isNotEmpty) ...[

        VSliverBox(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
          child: VBoldTile(
            color: c.surface,
            height: null,
            padding: const EdgeInsets.fromLTRB(16, 18, 14, 18),
            child: SpendRing(cats),
          ),
        ),
      ],
    ];
  }

  Widget _boldStat(String label, double value, Color ink) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: VBoldTile.title(ink).copyWith(fontWeight: FontWeight.w500, fontSize: 13)),
          FittedBox(fit: BoxFit.scaleDown, child: Text(_m.money(value), style: VBoldTile.figure(ink, size: 19))),
        ],
      );

  Widget _dailyTile(String label, String value, Color ink, IconData icon, Color tone) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 22, color: tone),
          const Spacer(),
          Text(label, maxLines: 2, style: VBoldTile.title(c.textMuted).copyWith(fontSize: 13)),
          const SizedBox(height: 2),
          FittedBox(fit: BoxFit.scaleDown, child: Text(value, style: VBoldTile.figure(ink, size: 21))),
        ],
      );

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
                leading: VTile(icon: SpendCategories.of(cat).icon, color: SpendCategories.of(cat).color),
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

  Widget _noteStrip(IconData icon, String title, String value, Color color) {
    return VCard(
      padding: const EdgeInsets.all(14),
      child: Row(children: [
        VTile(icon: icon, color: color, size: 36),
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

    final double minPayment = cards.fold(0.0, (s, d) => s + Debt.fromJson(d).minimumPayment);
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
          _infoBox(VIcons.creditCard, "${cards.length}", l.activeCards, const Color(0xFF3478F6)),
          _infoBox(VIcons.trendUp, _m.money(maxDebt), l.highestDebt(maxDebtBank), const Color(0xFFE5483F)),
          _infoBox(VIcons.coins, _m.money(minPayment), l.estimatedMinimum, const Color(0xFF43721D)),
          _infoBox(VIcons.wallet, _m.money(totalDebt), l.homeTotalDebt, const Color(0xFF5A6270)),
        ]),
        const SizedBox(height: 12),
        _noteStrip(VIcons.calendarCheck, l.statementDays, statementDays.isEmpty ? "-" : statementDays.join(", "),
            const Color(0xFF43721D)),
      ],
    );
  }

  Widget _loanReport() {
    final l = context.l10n;
    final loans = _allDebts.where((d) => d['type'] == DebtType.loan && d['closedLoan'] != true).toList();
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
          _infoBox(VIcons.bank, "${loans.length}", l.activeLoans, const Color(0xFF5856D6)),
          _infoBox(VIcons.calendarBlank, _m.money(monthly), l.monthlyInstallment, const Color(0xFF43721D)),
          _infoBox(VIcons.checkCircle, _m.money(paidTotal), l.totalPaid, const Color(0xFF2E9E5B)),
          _infoBox(VIcons.hourglass, _m.money(total), l.remainingDebt, const Color(0xFFE5483F)),
        ]),
        const SizedBox(height: 12),
        _noteStrip(VIcons.calendarCheck, l.estimatedEndDate, _calcEndDate(loans), const Color(0xFF2E9E5B)),
      ],
    );
  }

  // --- YARDIMCILAR ---------------------------------------------------------

  Widget _monthNavigator({VColors? on}) {
    final VColors k = on ?? c;
    final String label = capFirst(DateFormat('MMMM yyyy', context.dateLocale).format(_selectedDate), context.dateLocale);
    return Row(mainAxisAlignment: MainAxisAlignment.center, children: [
      IconButton(
        icon: Icon(VIcons.caretLeft, color: k.textMuted, size: 18),
        onPressed: () => _changeMonth(DateTime(_selectedDate.year, _selectedDate.month - 1)),
      ),
      Text(label, style: VText.heading(k)),
      IconButton(
        icon: Icon(VIcons.caretRight, color: k.textMuted, size: 18),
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

  Widget _infoBox(IconData icon, String val, String label, Color color) {
    return VCard(
      padding: const EdgeInsets.all(14),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
        VTile(icon: icon, color: color, size: 30),
        Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          FittedBox(fit: BoxFit.scaleDown, child: Text(val, style: VText.amount(c, size: 17))),
          const SizedBox(height: 2),
          Text(label, maxLines: 1, overflow: TextOverflow.ellipsis, style: VText.caption(c)),
        ]),
      ]),
    );
  }

  String _calcEndDate(List<Map<String, dynamic>> loans) {
    final last = PaymentPlan.lastLoanMonth(loans.map(Debt.fromJson), DateTime.now());
    if (last == null) return context.l10n.unknown;
    return capFirst(DateFormat('MMMM yyyy', context.dateLocale).format(last), context.dateLocale);
  }
}

/// Kategori halkası (tanıtım turunda da kullanılır).
class DonutPainter extends CustomPainter {
  DonutPainter(this.parts, this.progress);

  /// (oran 0..1, renk).
  final List<(double, Color)> parts;
  final double progress;

  static const double _width = 24;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = (Offset.zero & size).deflate(_width / 2);
    final double gap = parts.length > 1 ? 0.03 : 0;
    double start = -math.pi / 2;
    for (final (ratio, color) in parts) {
      final double sweep = ratio * 2 * math.pi * progress;
      if (sweep > gap) {
        canvas.drawArc(
          rect,
          start + gap / 2,
          sweep - gap,
          false,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = _width
            ..color = color,
        );
      }
      start += sweep;
    }
  }

  @override
  bool shouldRepaint(DonutPainter old) => old.progress != progress || old.parts != parts;
}
