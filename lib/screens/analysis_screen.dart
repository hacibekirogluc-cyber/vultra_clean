import 'package:flutter/material.dart';
import 'package:hive_flutter/hive_flutter.dart';
import 'package:intl/intl.dart';
import 'dart:convert';
import 'dart:math';
import 'package:shared_preferences/shared_preferences.dart';

import '../main.dart' show AppData;
import '../l10n/labels.dart';
import '../market.dart';
import '../premium.dart';
import '../widgets/premium_gate.dart';
import '../theme/app_theme.dart';

class AnalysisScreen extends StatefulWidget {
  const AnalysisScreen({super.key});

  @override
  State<AnalysisScreen> createState() => _AnalysisScreenState();
}

class _AnalysisScreenState extends State<AnalysisScreen> {
  // 0: Özet, 1: Raporlar
  int _mainTab = 0; 
  
  // 0: Harcamalar, 1: Kredi Kartı, 2: Kredi
  int _reportSubTab = 0; 
  
  DateTime _selectedDate = DateTime.now(); // Özet için
  DateTime _startDate = DateTime(DateTime.now().year, DateTime.now().month, 1); // Rapor için
  DateTime _endDate = DateTime(DateTime.now().year, DateTime.now().month + 1, 0); // Rapor için

  late Box incomeBox;
  late Box spendingBox;
  List<dynamic> _allDebts = [];

  // --- STİL VE RENKLER: temadan ---
  VColors get c => context.vc;
  Color get incomeGreen => c.success;
  Color get expenseRed => c.danger;
  
  MarketSettings get _m => MarketSettings.instance;

  @override
  void initState() {
    super.initState();
    incomeBox = Hive.box('incomes');
    spendingBox = Hive.box('spending');
    PremiumService.instance.addListener(_onPremiumChanged);
    _loadData();
  }

  @override
  void dispose() {
    PremiumService.instance.removeListener(_onPremiumChanged);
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
    final prefs = await SharedPreferences.getInstance();
    String? savedData = prefs.getString('saved_debts');
    if (savedData != null && mounted) {
      setState(() {
        _allDebts = jsonDecode(savedData);
      });
    }
  }

  // --- HESAPLAMALAR ---
  double get totalIncome {
    double total = 0;
    for (var item in incomeBox.values) {
      DateTime d = DateTime.parse(item['date']);
      if (d.month == _selectedDate.month && d.year == _selectedDate.year) {
        total += (double.tryParse(item['amount'].toString()) ?? 0.0);
      }
    }
    return total;
  }

  double get totalGider {
    // 1. Harcamalar
    double spending = 0;
    for (var item in spendingBox.values) {
      var rd = item['date'];
      DateTime d = (rd is DateTime) ? rd : DateTime.tryParse(rd.toString()) ?? DateTime.now();
      if (d.month == _selectedDate.month && d.year == _selectedDate.year) {
        spending += ((item['amount'] ?? 0) as num).toDouble();
      }
    }
    // 2. Kredi Taksitleri (Kartları burada gidere katmıyoruz, harcamalar zaten spending'de var)
    double debtPayments = 0;
    for (var debt in _allDebts) {
      if (debt['type'] == DebtType.loan) {
        debtPayments += ((debt['monthlyInstallment'] ?? 0) as num).toDouble();
      }
    }
    return spending + debtPayments;
  }

  // Ödenen Kredileri Harcamalar Kutusundan Bul
  double get totalPaidLoans {
    double paid = 0;
    for (var item in spendingBox.values) {
      String cat = (item['category'] ?? "").toString().toLowerCase();
      if (cat.contains("kredi") || cat.contains("banka") || cat.contains("borç") || cat.contains("loan") || cat.contains("debt")) {
         paid += ((item['amount'] ?? 0) as num).toDouble();
      }
    }
    return paid;
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    return Scaffold(
      appBar: AppBar(
        title: Text(l.navAnalysis),
        titleSpacing: 20,
        automaticallyImplyLeading: false,
      ),
      body: Column(
        children: [
          _buildMainNavigation(),
          Expanded(child: _mainTab == 0 ? _buildSummaryView() : _buildReportsView()),
        ],
      ),
    );
  }

  // --- 1. ÖZET GÖRÜNÜMÜ ---
  Widget _buildSummaryView() {
    final l = context.l10n;
    double inc = totalIncome;
    double exp = totalGider;
    int days = DateTime(_selectedDate.year, _selectedDate.month + 1, 0).day;
    double net = inc - exp;

    return SingleChildScrollView(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _buildDateNavigator(_changeMonth, _selectedDate, true),
          const SizedBox(height: 8),
          VCard(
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
                const SizedBox(height: 16),
                Row(children: [
                  Expanded(child: _miniStatCard(l.income, inc, incomeGreen)),
                  const SizedBox(width: 10),
                  Expanded(child: _miniStatCard(l.expense, exp, expenseRed)),
                ]),
              ],
            ),
          ),
          const SizedBox(height: 12),
          VCard(
            child: Column(children: [
              _dailyRow(l.dailyAvgIncome, inc/days, incomeGreen),
              Padding(padding: const EdgeInsets.symmetric(vertical: 12), child: Divider(height: 1, color: c.border)),
              _dailyRow(l.dailyAvgExpense, exp/days, expenseRed),
            ]),
          ),
          const SizedBox(height: 110),
        ],
      ),
    );
  }

  // --- 2. RAPORLAR GÖRÜNÜMÜ ---
  Widget _buildReportsView() {
    final l = context.l10n;
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
               _datePill(_startDate, (d) => _pickRangeDate(d, (v) => _startDate = v)),
               Icon(Icons.arrow_forward_rounded, color: c.textSubtle, size: 18),
               _datePill(_endDate, (d) => _pickRangeDate(d, (v) => _endDate = v)),
            ],
          ),
        ),

        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
          child: Row(children: [
            _subTabBtn(l.reportSpending, 0),
            _subTabBtn(l.reportCreditCards, 1, premiumOnly: true),
            _subTabBtn(l.reportLoans, 2),
          ]),
        ),

        Expanded(child: _buildReportContent()),
      ],
    );
  }

  Widget _buildReportContent() {
    if (_reportSubTab == 0) return _buildDetailedSpendingList();
    if (_reportSubTab == 1) return _buildProCreditCardReport();
    return _buildLoanReport();
  }

  // --- 2.1 HARCAMALAR LİSTESİ ---
  Widget _buildDetailedSpendingList() {
    final l = context.l10n;
    final filteredList = spendingBox.values.where((item) {
      DateTime d = DateTime.tryParse(item['date'].toString()) ?? DateTime.now();
      return d.isAfter(_startDate.subtract(const Duration(days: 1))) &&
             d.isBefore(_endDate.add(const Duration(days: 1)));
    }).toList();

    if (filteredList.isEmpty) return _emptyState(l.noSpendingInRange);

    Map<String, List<dynamic>> groupedMap = {};
    for (var item in filteredList) {
      String cat = item['category'] ?? "Diğer";
      if (!groupedMap.containsKey(cat)) groupedMap[cat] = [];
      groupedMap[cat]!.add(item);
    }

    return ListView.builder(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 110),
      itemCount: groupedMap.keys.length,
      itemBuilder: (context, index) {
        String category = groupedMap.keys.elementAt(index);
        List<dynamic> items = groupedMap[category]!;
        double totalAmount = items.fold(0.0, (sum, item) => sum + ((item['amount'] ?? 0) as num).toDouble());

        return Container(
          margin: const EdgeInsets.only(bottom: 8),
          decoration: c.card(),
          child: Theme(
            data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
            child: ExpansionTile(
              shape: const Border(),
              collapsedShape: const Border(),
              leading: VIconBox(_getCatIcon(category), color: _getCatColor(category)),
              title: Text(categoryLabel(l, category), style: VText.body(c, weight: FontWeight.w500)),
              trailing: Column(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.end, children: [
                  Text(_m.money(totalAmount), style: VText.amount(c, size: 14)),
                  Text(l.transactionCount(items.length), style: VText.caption(c).copyWith(fontSize: 11)),
              ]),
              children: items.map((item) {
                DateTime date = DateTime.tryParse(item['date'].toString()) ?? DateTime.now();
                return Container(
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                  decoration: BoxDecoration(border: Border(top: BorderSide(color: c.border))),
                  child: Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
                      Expanded(
                        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                            Text(DateFormat('d MMMM, HH:mm', context.dateLocale).format(date), style: VText.caption(c)),
                            if (item['note'] != null && item['note'].toString().isNotEmpty) Padding(padding: const EdgeInsets.only(top: 2), child: Text(item['note'], style: VText.body(c))),
                        ]),
                      ),
                      Text("−${_m.money(item['amount'] as num)}", style: VText.amount(c, size: 14, weight: FontWeight.w500)),
                  ]),
                );
              }).toList(),
            ),
          ),
        );
      },
    );
  }

  /// Rapor başlığı: küçük etiket + büyük tutar + ilerleme çubuğu.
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
          ClipRRect(
            borderRadius: BorderRadius.circular(4),
            child: LinearProgressIndicator(value: ratio, minHeight: 6, color: barColor),
          ),
          const SizedBox(height: 8),
          Align(alignment: Alignment.centerRight, child: Text(ratioText, style: VText.amount(c, size: 12, color: barColor))),
        ],
      ),
    );
  }

  /// Bilgi şeridi (ekstre günleri, tahmini bitiş tarihi).
  Widget _noteStrip(IconData icon, String title, String value, Color col) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: col.withValues(alpha: c.isDark ? 0.10 : 0.07),
        borderRadius: BorderRadius.circular(VRadius.md),
        border: Border.all(color: col.withValues(alpha: 0.25)),
      ),
      child: Row(
        children: [
          Icon(icon, color: col, size: 20),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: VText.caption(c)),
                const SizedBox(height: 2),
                Text(value, style: VText.amount(c, size: 14)),
              ],
            ),
          ),
        ],
      ),
    );
  }

  // --- 2.2 PRO KREDİ KARTI RAPORU ---
  Widget _buildProCreditCardReport() {
    final l = context.l10n;
    final cards = _allDebts.where((d) => d['type'] == DebtType.creditCard || d['type'] == DebtType.overdraft).toList();

    double totalDebt = cards.fold(0.0, (sum, item) => sum + ((item['amount'] ?? 0) as num).toDouble());
    double totalLimit = cards.fold(0.0, (sum, item) => sum + ((item['limit'] ?? 0) as num).toDouble());
    final double usage = totalLimit > 0 ? (totalDebt / totalLimit).clamp(0.0, 1.0) : 0.0;
    int cardCount = cards.length;
    double maxDebt = 0;
    String maxDebtBank = "-";

    for (var card in cards) {
      double amt = (card['amount'] ?? 0).toDouble();
      if (amt > maxDebt) {
        maxDebt = amt;
        maxDebtBank = card['bankName'];
      }
    }

    // Asgari ödeme banka ekranındaki kuralla aynı: TR %20/%40, ABD %2 (en az 25$).
    double minPayment = 0;
    for (var card in cards) {
      final double amt = ((card['amount'] ?? 0) as num).toDouble();
      if (card['type'] != DebtType.creditCard) {
        minPayment += amt;
      } else if (_m.isUS) {
        minPayment += max(amt * 0.02, min(amt, 25.0));
      } else {
        minPayment += amt * ((((card['limit'] ?? 0) as num) > 100000) ? 0.40 : 0.20);
      }
    }
    final List<int> statementDays = cards
        .where((card) => card['type'] == DebtType.creditCard && card['statementDay'] != null)
        .map((card) => card['statementDay'] as int)
        .toSet()
        .toList()
      ..sort();

    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 110),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _reportHeader(l.totalCardDebt, totalDebt, usage,
              l.limitUsage(NumberFormat.percentPattern(context.dateLocale).format(usage)), c.warning),
          const SizedBox(height: 12),
          GridView.count(
            padding: EdgeInsets.zero,
            shrinkWrap: true, physics: const NeverScrollableScrollPhysics(),
            crossAxisCount: 2, crossAxisSpacing: 10, mainAxisSpacing: 10, childAspectRatio: 1.6,
            children: [
              _infoBox(Icons.credit_card_rounded, "$cardCount", l.activeCards, c.accent),
              _infoBox(Icons.trending_up_rounded, _m.money(maxDebt), l.highestDebt(maxDebtBank), c.danger),
              _infoBox(Icons.savings_outlined, _m.money(minPayment), l.estimatedMinimum, c.warning),
              _infoBox(Icons.account_balance_wallet_outlined, _m.money(totalDebt), l.homeTotalDebt, c.textMuted),
            ],
          ),
          const SizedBox(height: 12),
          _noteStrip(Icons.date_range_rounded, l.statementDays,
              statementDays.isEmpty ? "-" : statementDays.join(", "), c.warning),
        ],
      ),
    );
  }

  // --- 2.3 KREDİ RAPORU ---
  Widget _buildLoanReport() {
    final l = context.l10n;
    final loans = _allDebts.where((d) => d['type'] == DebtType.loan).toList();
    double total = loans.fold(0.0, (sum, item) => sum + ((item['amount'] ?? 0) as num).toDouble());
    double monthly = loans.fold(0.0, (sum, item) => sum + ((item['monthlyInstallment'] ?? 0) as num).toDouble());
    double paidTotal = totalPaidLoans;
    final double paidRatio = (total + paidTotal) > 0 ? paidTotal / (total + paidTotal) : 0.0;

    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 110),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _reportHeader(l.totalLoanStatus, total, paidRatio,
              l.percentPaid(NumberFormat.percentPattern(context.dateLocale).format(paidRatio)), c.success),
          const SizedBox(height: 12),
          GridView.count(
            padding: EdgeInsets.zero,
            shrinkWrap: true, physics: const NeverScrollableScrollPhysics(),
            crossAxisCount: 2, crossAxisSpacing: 10, mainAxisSpacing: 10, childAspectRatio: 1.6,
            children: [
              _infoBox(Icons.account_balance_rounded, "${loans.length}", l.activeLoans, c.accent),
              _infoBox(Icons.calendar_today_rounded, _m.money(monthly), l.monthlyInstallment, c.warning),
              _infoBox(Icons.check_circle_outline_rounded, _m.money(paidTotal), l.totalPaid, c.success),
              _infoBox(Icons.hourglass_bottom_rounded, _m.money(total), l.remainingDebt, c.danger),
            ],
          ),
          const SizedBox(height: 12),
          _noteStrip(Icons.event_available_rounded, l.estimatedEndDate, _calcEndDate(total, monthly), c.success),
        ],
      ),
    );
  }

  // --- UI YARDIMCILARI ---

  Widget _buildMainNavigation() {
    final l = context.l10n;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
      child: SizedBox(
        width: double.infinity,
        child: SegmentedButton<int>(
          showSelectedIcon: false,
          segments: [
            ButtonSegment(value: 0, label: Text(l.tabSummary)),
            ButtonSegment(value: 1, label: Text(l.tabReports)),
          ],
          selected: {_mainTab},
          onSelectionChanged: (s) => setState(() => _mainTab = s.first),
        ),
      ),
    );
  }

  Widget _buildDateNavigator(Function(DateTime) onChange, DateTime date, bool isMonth) {
    return Row(mainAxisAlignment: MainAxisAlignment.center, children: [
      IconButton(icon: const Icon(Icons.chevron_left_rounded), onPressed: () => onChange(DateTime(date.year, date.month - 1))),
      Text(DateFormat(isMonth ? 'MMMM yyyy' : 'd MMM yyyy', context.dateLocale).format(date), style: VText.heading(c)),
      IconButton(icon: const Icon(Icons.chevron_right_rounded), onPressed: () => onChange(DateTime(date.year, date.month + 1))),
    ]);
  }

  Widget _datePill(DateTime date, ValueChanged<DateTime> onPick) {
    return GestureDetector(
      onTap: () async {
        final int y = DateTime.now().year;
        DateTime? picked = await showDatePicker(context: context, initialDate: date, firstDate: DateTime(y - 5), lastDate: DateTime(y + 5));
        if (picked != null) onPick(picked);
      },
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
        decoration: BoxDecoration(
          color: c.surface,
          borderRadius: BorderRadius.circular(c.isDark ? VRadius.sm : 999),
          border: Border.all(color: c.border),
        ),
        child: Row(children: [
          Icon(Icons.calendar_today_rounded, size: 14, color: c.textSubtle),
          const SizedBox(width: 6),
          Text(DateFormat('d MMM yyyy', context.dateLocale).format(date), style: VText.label(c, color: c.text)),
        ]),
      ),
    );
  }

  Widget _miniStatCard(String label, double val, Color col) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: c.inset(radius: VRadius.md),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Container(width: 6, height: 6, decoration: BoxDecoration(color: col, shape: BoxShape.circle)),
          const SizedBox(width: 6),
          Text(label, style: VText.caption(c)),
        ]),
        const SizedBox(height: 6),
        FittedBox(fit: BoxFit.scaleDown, child: Text(_m.money(val), style: VText.amount(c, size: 17))),
      ]),
    );
  }

  Widget _dailyRow(String title, double val, Color col) {
    return Row(children: [
      VIconBox(Icons.show_chart_rounded, color: col),
      const SizedBox(width: 12),
      Expanded(child: Text(title, style: VText.label(c))),
      Text(_m.money(val), style: VText.amount(c)),
    ]);
  }

  Widget _subTabBtn(String label, int idx, {bool premiumOnly = false}) {
    bool isSel = _reportSubTab == idx;
    final bool locked = premiumOnly && !FreeLimits.isPremium;
    return GestureDetector(
      onTap: () {
        if (locked) {
          showPremiumGate(context, context.l10n.limitCardReport);
          return;
        }
        setState(() => _reportSubTab = idx);
      },
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 150),
        margin: const EdgeInsets.only(right: 8),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
        decoration: BoxDecoration(
          color: isSel ? c.accentSoft : c.surface,
          borderRadius: BorderRadius.circular(c.isDark ? VRadius.sm : 999),
          border: Border.all(color: isSel ? c.accent : c.border),
        ),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          if (locked) ...[
            Icon(Icons.lock_rounded, size: 13, color: c.textSubtle),
            const SizedBox(width: 5),
          ],
          Text(label, style: VText.label(c, color: isSel ? c.accent : c.text)),
        ]),
      ),
    );
  }

  Widget _infoBox(IconData icon, String val, String label, Color col) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: c.card(),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
        Icon(icon, color: col, size: 18),
        Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          FittedBox(fit: BoxFit.scaleDown, child: Text(val, style: VText.amount(c, size: 17))),
          const SizedBox(height: 2),
          Text(label, maxLines: 1, overflow: TextOverflow.ellipsis, style: VText.caption(c)),
        ]),
      ]),
    );
  }

  Widget _emptyState(String msg) => Center(child: Padding(padding: const EdgeInsets.all(20.0), child: Text(msg, textAlign: TextAlign.center, style: VText.body(c, color: c.textSubtle))));

  String _calcEndDate(double total, double monthly) {
    if (monthly <= 0) return context.l10n.unknown;
    final int months = (total / monthly).ceil();
    final DateTime now = DateTime.now();
    return DateFormat('MMMM yyyy', context.dateLocale).format(DateTime(now.year, now.month + months));
  }
  
  IconData _getCatIcon(String cat) {
    if (cat.contains("Market")) return Icons.shopping_cart;
    if (cat.contains("Yemek")) return Icons.restaurant;
    if (cat.contains("Fatura")) return Icons.bolt;
    if (cat.contains("Yakıt")) return Icons.local_gas_station;
    return Icons.category;
  }

  Color _getCatColor(String cat) {
    for (final cat0 in AppData.categories) {
      if (cat0['name'] == cat) return cat0['color'] as Color;
    }
    return c.accent;
  }
}