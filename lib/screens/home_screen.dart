import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:hive_flutter/hive_flutter.dart';
import 'package:intl/intl.dart';

import '../banks.dart';
import '../categories.dart';
import '../currency_service.dart';
import '../finance.dart';
import '../l10n/labels.dart';
import '../main.dart' show Debt, myDebts, RootShell;
import '../market.dart';
import '../theme/app_theme.dart';
import '../widgets/expense_sheet.dart';
import 'profile_screen.dart';
import 'quick_setup_screen.dart';

/// Ana sayfa: "Defterim".
///
/// Üstte ay sonunda kalan para (gelir girilmişse) ya da bu ay ödenecek
/// toplam; hızlı işlemler; aylık bütçe; özet kutuları; yaklaşan ödemeler ve
/// gün gün harcama defteri.
class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  final Box _incomes = Hive.box('incomes');
  final Box _investments = Hive.box('investments');
  final Box _spending = Hive.box('spending');

  MarketQuotes _quotes = CurrencyService.last;

  MarketSettings get _m => MarketSettings.instance;

  @override
  void initState() {
    super.initState();
    Finance.debtsRevision.addListener(_loadDebts);
    _loadDebts();
    _refreshQuotes();
  }

  @override
  void dispose() {
    Finance.debtsRevision.removeListener(_loadDebts);
    super.dispose();
  }

  Future<void> _loadDebts() async {
    final maps = await Finance.loadDebtMaps();
    if (!mounted) return;
    setState(() => myDebts = maps.map(Debt.fromJson).toList());
  }

  Future<void> _refreshQuotes() async {
    final q = await CurrencyService().fetch();
    if (mounted) setState(() => _quotes = q);
  }

  Future<void> _refresh() async {
    await Future.wait([_loadDebts(), _refreshQuotes()]);
  }

  // --- HESAPLAR ------------------------------------------------------------

  double _due(Debt d) => Finance.monthlyDue(d.toJson());

  double get _monthlyDue => myDebts.fold(0.0, (s, d) => s + _due(d));
  double get _paidThisMonth => myDebts.where((d) => d.isPaidThisMonth).fold(0.0, (s, d) => s + _due(d));
  double get _totalDebt => myDebts.fold(0.0, (s, d) => s + (d.amount > 0 ? d.amount : 0));

  /// Bu ay ödenmemiş borçlar, ödeme gününe göre (geçmiş günler sonda değil başta: gecikmiş).
  List<Debt> get _upcoming {
    final list = myDebts.where((d) => !d.isPaidThisMonth && _due(d) > 0).toList();
    list.sort((a, b) => a.payDay.compareTo(b.payDay));
    return list;
  }

  String _greeting(AppLocalizations l) {
    final hour = DateTime.now().hour;
    if (hour < 12) return l.greetingMorning;
    if (hour < 18) return l.greetingAfternoon;
    return l.greetingEvening;
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Listenable.merge([_incomes.listenable(), _investments.listenable(), _spending.listenable()]),
      builder: (context, _) => _build(context),
    );
  }

  Widget _build(BuildContext context) {
    final l = context.l10n;
    final c = context.vc;
    final now = DateTime.now();

    final double income = Finance.monthlyNetIncome(_incomes, now.year, now.month);
    final double spent = Finance.monthSpending(_spending, now.year, now.month);
    final double due = _monthlyDue;
    final double paid = _paidThisMonth;
    final double assets = Finance.assetsValue(_investments, now.year, now.month, _quotes);
    final double netWorth = assets - _totalDebt;
    final bool hasIncome = income > 0;
    final double remaining = income - spent - due;

    final String name = FirebaseAuth.instance.currentUser?.displayName?.split(' ').first ?? '';
    final String overline = name.isEmpty
        ? DateFormat('EEEE, d MMMM', context.dateLocale).format(now)
        : '${_greeting(l)}, $name';

    return VPage(
      title: l.homeTitle,
      overline: overline,
      onRefresh: _refresh,
      trailing: VGlassIconButton(
        icon: VIcons.userCircle,
        onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const ProfileScreen())),
      ),
      header: _hero(l, c, hasIncome: hasIncome, remaining: remaining, due: due, paid: paid, netWorth: netWorth, showNetWorth: assets > 0 || _totalDebt > 0),
      slivers: [
        VSliverBox(child: _budgetPanel(l, c, hasIncome: hasIncome, income: income, spent: spent, due: due, paid: paid)),
        SliverToBoxAdapter(
          child: ValueListenableBuilder<bool>(
            valueListenable: QuickSetupCard.visible,
            builder: (context, show, _) => show ? _quickSetupCard(l, c) : const SizedBox.shrink(),
          ),
        ),
        VSliverBox(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
          child: Row(
            children: [
              Expanded(
                child: _widget(c,
                    tile: const VTile(icon: VIcons.creditCard, colors: [Color(0xFF93C5FD), Color(0xFF2563EB)], size: 32),
                    value: _m.moneyWhole(_totalDebt),
                    label: l.homeTotalDebt,
                    onTap: () => RootShell.goTo(3)),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: _widget(c,
                    tile: const VTile(icon: VIcons.receipt, colors: [Color(0xFFFDBA74), Color(0xFFEA580C)], size: 32),
                    value: _m.moneyWhole(spent),
                    label: l.homeMonthSpending,
                    onTap: () => RootShell.goTo(2)),
              ),
            ],
          ),
        ),
        SliverToBoxAdapter(child: VSectionHeader(l.homeUpcomingPayments, action: myDebts.isEmpty ? l.addAction : null, onAction: () => RootShell.goTo(3))),
        SliverToBoxAdapter(child: _upcomingStrip(l, c)),
        SliverToBoxAdapter(child: VSectionHeader(l.homeActivity, action: _spending.isEmpty ? null : l.seeAll, onAction: () => RootShell.goTo(2))),
        VSliverBox(child: _ledger(l, c)),
      ],
    );
  }

  /// "Tek tuşla harcama kur" tanıtım kartı; kurulunca ya da kapatılınca kaybolur.
  Widget _quickSetupCard(AppLocalizations l, VColors c) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
      child: VCard(
        onTap: () => openQuickSetup(context),
        padding: const EdgeInsets.fromLTRB(14, 14, 6, 14),
        child: Row(
          children: [
            const VTile(icon: VIcons.handTap, colors: [Color(0xFFFCD34D), Color(0xFFD97706)], size: 44),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(l.homeQsTitle, style: VText.label(c)),
                  const SizedBox(height: 3),
                  Text(l.homeQsBody, style: VText.caption(c)),
                ],
              ),
            ),
            IconButton(
              onPressed: QuickSetupCard.hide,
              icon: Icon(VIcons.x, size: 18, color: c.textSubtle),
            ),
          ],
        ),
      ),
    );
  }

  // --- BAŞLIK --------------------------------------------------------------

  Widget _hero(AppLocalizations l, VColors c,
      {required bool hasIncome, required double remaining, required double due, required double paid, required double netWorth, required bool showNetWorth}) {
    const white70 = Color(0xB3FFFFFF);
    final double figure = hasIncome ? remaining : due;
    final String whole = _m.moneyWhole(figure.truncateToDouble());
    final String cents = NumberFormat('00').format(((figure.abs() * 100).round()) % 100);
    final String decimalSep = _m.isTR ? ',' : '.';
    final double progress = due > 0 ? (paid / due).clamp(0.0, 1.0) : 0;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(hasIncome ? l.homeRemaining : l.homeDueThisMonth,
            style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w500, color: white70)),
        const SizedBox(height: 4),
        FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.centerLeft,
          child: Text.rich(
            TextSpan(children: [
              TextSpan(text: whole, style: VText.display(c, size: 46).copyWith(color: figure < 0 ? const Color(0xFFFF9C9A) : Colors.white)),
              TextSpan(text: '$decimalSep$cents', style: VText.display(c, size: 24).copyWith(color: const Color(0x99FFFFFF))),
            ]),
          ),
        ),
        const SizedBox(height: 12),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            if (due > 0)
              VChip(children: [
                Icon(VIcons.checkCircle, size: 14, color: progress >= 1 ? c.success : white70),
                const SizedBox(width: 6),
                Text(l.homePaidPercent(NumberFormat.percentPattern(context.dateLocale).format(progress)),
                    style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: Colors.white)),
              ]),
            if (showNetWorth)
              VChip(children: [
                Text('${l.homeNetWorth} ', style: const TextStyle(fontSize: 13, color: white70)),
                Text(_m.moneyWhole(netWorth), style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: Colors.white)),
              ]),
            if (!hasIncome)
              GestureDetector(
                onTap: () => RootShell.goTo(1),
                child: VChip(children: [
                  const Icon(VIcons.plus, size: 13, color: Colors.white),
                  const SizedBox(width: 6),
                  Text(l.homeAddIncomeHint, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: Colors.white)),
                ]),
              ),
          ],
        ),
        const SizedBox(height: 24),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Expanded(child: VQuickAction(icon: VIcons.plus, label: l.actionExpense, onTap: () => showExpenseSheet(context))),
            Expanded(child: VQuickAction(icon: VIcons.arrowCircleDown, label: l.actionIncome, onTap: () => RootShell.goTo(1))),
            Expanded(child: VQuickAction(icon: VIcons.handCoins, label: l.actionPay, onTap: _showPaySheet)),
            Expanded(child: VQuickAction(icon: VIcons.calendarBlank, label: l.actionCalendar, onTap: _showCalendar)),
          ],
        ),
      ],
    );
  }

  // --- BÜTÇE PANELİ --------------------------------------------------------

  Widget _budgetPanel(AppLocalizations l, VColors c,
      {required bool hasIncome, required double income, required double spent, required double due, required double paid}) {
    final String month = DateFormat('MMMM', context.dateLocale).format(DateTime.now());
    if (!hasIncome) {
      final double progress = due > 0 ? (paid / due).clamp(0.0, 1.0) : 0;
      return VCard(
        padding: const EdgeInsets.all(18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(children: [
              Expanded(child: Text(l.homePaymentProgress, style: VText.heading(c))),
              Text('${_m.moneyWhole(paid)} / ${_m.moneyWhole(due)}', style: VText.label(c)),
            ]),
            const SizedBox(height: 12),
            VProgress(value: progress, color: c.success, height: 10),
          ],
        ),
      );
    }
    final double left = (income - spent - due).clamp(0.0, double.infinity);
    return VCard(
      padding: const EdgeInsets.all(18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(children: [
            Expanded(child: Text(l.homeBudgetTitle(capFirst(month, context.dateLocale)), style: VText.heading(c))),
            Text(l.homeBudgetIncome(_m.moneyWhole(income)), style: VText.label(c)),
          ]),
          const SizedBox(height: 12),
          VMeter(parts: [(spent / income, c.accent), (due / income, c.warning)]),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(child: _legend(c, c.accent, l.homeSpending, spent)),
              Expanded(child: _legend(c, c.warning, l.legendDebts, due)),
              Expanded(child: _legend(c, Colors.white.withValues(alpha: 0.25), l.legendLeft, left)),
            ],
          ),
        ],
      ),
    );
  }

  Widget _legend(VColors c, Color color, String label, double value) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(children: [
          Container(width: 8, height: 8, decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(3))),
          const SizedBox(width: 5),
          Flexible(child: Text(label, maxLines: 1, overflow: TextOverflow.ellipsis, style: VText.caption(c))),
        ]),
        const SizedBox(height: 3),
        FittedBox(fit: BoxFit.scaleDown, alignment: Alignment.centerLeft, child: Text(_m.moneyWhole(value), style: VText.amount(c))),
      ],
    );
  }

  Widget _widget(VColors c, {required Widget tile, required String value, required String label, VoidCallback? onTap}) {
    return VCard(
      onTap: onTap,
      padding: const EdgeInsets.fromLTRB(14, 14, 14, 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          tile,
          const SizedBox(height: 22),
          FittedBox(fit: BoxFit.scaleDown, alignment: Alignment.centerLeft, child: Text(value, style: VText.amount(c, size: 22))),
          const SizedBox(height: 2),
          Text(label, maxLines: 1, overflow: TextOverflow.ellipsis, style: VText.caption(c)),
        ],
      ),
    );
  }

  // --- YAKLAŞAN ÖDEMELER ---------------------------------------------------

  String _whenLabel(AppLocalizations l, int payDay) {
    final now = DateTime.now();
    final int diff = payDay - now.day;
    if (diff < 0) return l.overdue;
    if (diff == 0) return l.today;
    if (diff == 1) return l.tomorrow;
    if (diff <= 7) return l.inDays(diff);
    final int day = payDay.clamp(1, DateUtils.getDaysInMonth(now.year, now.month));
    return DateFormat('d MMMM', context.dateLocale).format(DateTime(now.year, now.month, day));
  }

  IconData _debtIcon(String type) {
    if (type == DebtType.loan) return VIcons.bank;
    if (type == DebtType.overdraft) return VIcons.percent;
    return VIcons.creditCard;
  }

  Widget _upcomingStrip(AppLocalizations l, VColors c) {
    final list = _upcoming;
    if (list.isEmpty) {
      return Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16),
        child: VCard(
          padding: const EdgeInsets.all(16),
          child: Row(children: [
            VTile(icon: VIcons.sealCheck, colors: [c.success, const Color(0xFF0E8A5A)], size: 36),
            const SizedBox(width: 12),
            Expanded(child: Text(myDebts.isEmpty ? l.homeNoDebtsHint : l.homeNoPayments, style: VText.body(c, color: c.textMuted))),
          ]),
        ),
      );
    }
    return SizedBox(
      height: 132,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 16),
        itemCount: list.length,
        separatorBuilder: (_, _) => const SizedBox(width: 10),
        itemBuilder: (context, i) {
          final d = list[i];
          final int diff = d.payDay - DateTime.now().day;
          final Color whenColor = diff < 0 ? c.danger : (diff <= 3 ? c.warning : c.textMuted);
          return SizedBox(
            width: 164,
            child: VCard(
              onTap: _showPaySheet,
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  VTile.solid(_debtIcon(d.type), bankColor(d.bankName), size: 32),
                  const Spacer(),
                  Text(_whenLabel(l, d.payDay), style: VText.caption(c, color: whenColor).copyWith(fontWeight: FontWeight.w600)),
                  const SizedBox(height: 2),
                  Text(d.bankName, maxLines: 1, overflow: TextOverflow.ellipsis, style: VText.label(c, color: c.text)),
                  const SizedBox(height: 2),
                  FittedBox(fit: BoxFit.scaleDown, alignment: Alignment.centerLeft, child: Text(_m.moneyWhole(_due(d)), style: VText.amount(c, size: 18))),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  // --- HAREKETLER ----------------------------------------------------------

  Widget _ledger(AppLocalizations l, VColors c) {
    if (_spending.isEmpty) {
      return VEmptyState(
        icon: VIcons.receipt,
        title: l.homeNoActivityTitle,
        body: l.homeNoActivityBody,
        actionLabel: l.homeAddExpense,
        onAction: () => showExpenseSheet(context),
      );
    }

    // Son 10 kayıt, en yeni üstte, gün gün.
    final entries = <MapEntry<dynamic, Map>>[];
    for (final key in _spending.keys) {
      final v = _spending.get(key);
      if (v is Map && Finance.dateOf(v) != null) entries.add(MapEntry(key, v));
    }
    entries.sort((a, b) => Finance.dateOf(b.value)!.compareTo(Finance.dateOf(a.value)!));
    final recent = entries.take(10).toList();

    final Map<DateTime, List<MapEntry<dynamic, Map>>> byDay = {};
    for (final e in recent) {
      final d = Finance.dateOf(e.value)!;
      byDay.putIfAbsent(DateTime(d.year, d.month, d.day), () => []).add(e);
    }

    final rows = <Widget>[];
    byDay.forEach((day, items) {
      final double total = items.fold(0.0, (s, e) => s + ((e.value['amount'] ?? 0) as num).toDouble());
      rows.add(_dayHeader(l, c, day, total));
      for (int i = 0; i < items.length; i++) {
        final e = items[i];
        final item = e.value;
        if (i > 0) rows.add(Divider(height: 0.5, thickness: 0.5, indent: 68, color: c.border));
        rows.add(VLedgerRow(
          leading: SpendTile(categoryId: item['category']?.toString(), note: item['note']?.toString()),
          title: spendTitle(l, item),
          subtitle: categoryLabel(l, (item['category'] ?? 'Diğer').toString()),
          amount: '−${_m.money(item['amount'] as num)}',
          onTap: () => showExpenseSheet(context, existingKey: e.key, existing: item),
        ));
      }
    });

    return VCard(
      padding: EdgeInsets.zero,
      child: ClipRRect(borderRadius: BorderRadius.circular(VRadius.card), child: Column(children: rows)),
    );
  }

  Widget _dayHeader(AppLocalizations l, VColors c, DateTime day, double total) {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final String label = day == today
        ? l.today
        : day == today.subtract(const Duration(days: 1))
            ? l.yesterday
            : DateFormat('d MMMM', context.dateLocale).format(day);
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 4),
      child: Row(children: [
        Expanded(child: Text(label.toUpperCase(), style: VText.overline(c))),
        Text('−${_m.moneyWhole(total)}', style: VText.overline(c)),
      ]),
    );
  }

  // --- ALT SAYFALAR --------------------------------------------------------

  /// Bu ayın ödemeleri: her borç için "Öde" (bu ay ödendi olarak işaretler).
  void _showPaySheet() {
    final l = context.l10n;
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      builder: (sheetContext) => StatefulBuilder(
        builder: (sheetContext, setSheet) {
          final c = sheetContext.vc;
          final list = [...myDebts]..sort((a, b) => a.payDay.compareTo(b.payDay));
          return DraggableScrollableSheet(
            initialChildSize: 0.6,
            maxChildSize: 0.92,
            minChildSize: 0.3,
            expand: false,
            builder: (context, scroll) => ListView(
              controller: scroll,
              padding: const EdgeInsets.fromLTRB(20, 12, 20, 32),
              children: [
                const VSheetHandle(),
                Text(l.payThisMonthTitle, style: VText.title(c)),
                const SizedBox(height: 4),
                Text(l.payThisMonthBody, style: VText.body(c, color: c.textMuted)),
                const SizedBox(height: 16),
                if (list.isEmpty)
                  Padding(padding: const EdgeInsets.all(20), child: Text(l.homeNoInstallments, style: VText.body(c, color: c.textMuted)))
                else
                  VGroup(
                    children: [
                      for (final d in list)
                        VLedgerRow(
                          leading: VTile.solid(_debtIcon(d.type), bankColor(d.bankName)),
                          title: d.bankName,
                          subtitle: '${debtTypeLabel(l, d.type)} · ${l.dayOfMonth(d.payDay)}',
                          amount: _m.moneyWhole(_due(d)),
                          trailing: d.isPaidThisMonth
                              ? Icon(VIcons.checkCircle, color: c.success, size: 26)
                              : SizedBox(
                                  height: 34,
                                  child: ElevatedButton(
                                    style: ElevatedButton.styleFrom(minimumSize: const Size(56, 34), padding: const EdgeInsets.symmetric(horizontal: 14)),
                                    onPressed: () async {
                                      d.isPaidThisMonth = true;
                                      setSheet(() {});
                                      await Finance.saveDebtMaps(myDebts.map((e) => e.toJson()).toList());
                                    },
                                    child: Text(l.pay, style: const TextStyle(fontSize: 14)),
                                  ),
                                ),
                        ),
                    ],
                  ),
              ],
            ),
          );
        },
      ),
    );
  }

  /// Ödeme takvimi: borç günleri kırmızı, ödenenler yeşil.
  void _showCalendar() {
    final l = context.l10n;
    final now = DateTime.now();
    final int days = DateUtils.getDaysInMonth(now.year, now.month);
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      builder: (sheetContext) {
        final c = sheetContext.vc;
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const VSheetHandle(),
                Text(l.homePaymentCalendar, style: VText.title(c)),
                const SizedBox(height: 4),
                Text(capFirst(DateFormat('MMMM yyyy', context.dateLocale).format(now), context.dateLocale), style: VText.body(c, color: c.textMuted)),
                const SizedBox(height: 16),
                GridView.builder(
                  shrinkWrap: true,
                  padding: EdgeInsets.zero,
                  physics: const NeverScrollableScrollPhysics(),
                  gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(crossAxisCount: 7, mainAxisSpacing: 6, crossAxisSpacing: 6),
                  itemCount: days,
                  itemBuilder: (context, index) {
                    final int day = index + 1;
                    final dayDebts = myDebts.where((d) => d.payDay == day).toList();
                    final bool hasDebt = dayDebts.isNotEmpty;
                    final bool allPaid = hasDebt && dayDebts.every((d) => d.isPaidThisMonth);
                    final Color? col = allPaid ? c.success : (hasDebt ? c.danger : null);
                    return GestureDetector(
                      onTap: hasDebt ? () => _showDay(day, dayDebts) : null,
                      child: Container(
                        decoration: BoxDecoration(
                          color: col?.withValues(alpha: 0.16) ?? c.surfaceAlt,
                          borderRadius: BorderRadius.circular(10),
                          border: day == now.day ? Border.all(color: c.accent, width: 1.2) : null,
                        ),
                        alignment: Alignment.center,
                        child: Text('$day', style: VText.amount(c, size: 13, color: col ?? c.textMuted, weight: FontWeight.w500)),
                      ),
                    );
                  },
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  void _showDay(int day, List<Debt> debts) {
    final l = context.l10n;
    showModalBottomSheet(
      context: context,
      builder: (sheetContext) {
        final c = sheetContext.vc;
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const VSheetHandle(),
                Text(l.dayPaymentsTitle(day), style: VText.title(c)),
                const SizedBox(height: 14),
                VGroup(children: [
                  for (final d in debts)
                    VLedgerRow(
                      leading: VTile.solid(_debtIcon(d.type), bankColor(d.bankName)),
                      title: d.bankName,
                      subtitle: d.isPaidThisMonth ? l.statusPaid : debtTypeLabel(l, d.type),
                      amount: _m.moneyWhole(_due(d)),
                      amountColor: d.isPaidThisMonth ? c.success : null,
                    ),
                ]),
              ],
            ),
          ),
        );
      },
    );
  }
}
