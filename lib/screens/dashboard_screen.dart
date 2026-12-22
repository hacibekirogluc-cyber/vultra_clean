import 'package:flutter/material.dart';
import 'package:flutter/cupertino.dart';
import 'package:hive_flutter/hive_flutter.dart';
import 'package:intl/intl.dart';
import 'dart:async';

import '../currency_service.dart';
import '../finance.dart';
import '../l10n/labels.dart';
import '../main.dart' show RootShell;
import '../market.dart';
import '../theme/app_theme.dart';
import '../theme/vultra.dart';

enum _EntryKind { income, investment }

/// Plan: gelirler, varlıklar ve canlı piyasa.
class DashboardScreen extends StatefulWidget {
  const DashboardScreen({super.key});

  @override
  State<DashboardScreen> createState() => _DashboardScreenState();
}

class _DashboardScreenState extends State<DashboardScreen> {
  late Box incomeBox;
  late Box investmentBox;
  Timer? _timer;

  MarketSettings get _m => MarketSettings.instance;

  int _selectedYear = DateTime.now().year;
  int _selectedMonth = DateTime.now().month;

  MarketQuotes _quotes = CurrencyService.last;
  bool _isLoadingRates = true;

  VColors get c => context.vc;

  @override
  void initState() {
    super.initState();
    incomeBox = Hive.box('incomes');
    investmentBox = Hive.box('investments');
    _fetchLiveRates();
    // Kurlar dakikada bir; yalnızca Plan sekmesi açıkken.
    _timer = Timer.periodic(const Duration(seconds: 60), (_) {
      if (mounted && RootShell.tab.value == 1) _fetchLiveRates();
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  Future<void> _fetchLiveRates() async {
    final quotes = await CurrencyService().fetch();
    if (mounted) {
      setState(() {
        _quotes = quotes;
        _isLoadingRates = false;
      });
    }
  }

  /// 1 birimin ana para birimi karşılığı (TRY ya da USD).
  double _rate(String unit) => _quotes.rate(unit, _m.currencyCode);

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Listenable.merge([incomeBox.listenable(), investmentBox.listenable()]),
      builder: (context, _) {
        final l = context.l10n;
        final double inc = Finance.monthlyNetIncome(incomeBox, _selectedYear, _selectedMonth);
        final double inv = Finance.assetsValue(investmentBox, _selectedYear, _selectedMonth, _quotes);

        return VPage(
          editorial: true, branded: true,
          title: l.planMyAssets,
          overline: l.planMarketLive,
          onRefresh: _fetchLiveRates,
          trailing: _buildYearPicker(),
          header: _buildHeroFigures(inc, inv),
          slivers: [
            SliverToBoxAdapter(child: _buildMonthStrip()),

            SliverToBoxAdapter(
              child: VSectionHeader(l.planIncomes, action: l.addAction, onAction: () => _showEditorModal(kind: _EntryKind.income)),
            ),
            VSliverBox(child: _buildDataList(incomeBox, _EntryKind.income)),
            SliverToBoxAdapter(
              child: VSectionHeader(l.planInvestments, action: l.addAction, onAction: () => _showEditorModal(kind: _EntryKind.investment)),
            ),
            VSliverBox(child: _buildDataList(investmentBox, _EntryKind.investment)),
          ],
        );
      },
    );
  }

  // --- BAŞLIK --------------------------------------------------------------

  Widget _buildHeroFigures(double inc, double inv) {
    final l = context.l10n;
    final c = context.vc;
    final double ratio = (inv / ((inc + inv) > 0 ? (inc + inv) : 1)).clamp(0.0, 1.0);
    final tr = context.dateLocale == 'tr';
    return Column(children: [
      Text(l.planTotalAssets, style: VText.body(c, color: c.textMuted)),
      const SizedBox(height: 6),
      MoneyFocus(inv),
      const SizedBox(height: 16),
      Row(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.start, children: [
        for (final (icon, label, run) in <(IconData, String, VoidCallback)>[
          (VIconsLine.wallet, tr ? 'Gelir ekle' : 'Add income', () => _showEditorModal(kind: _EntryKind.income)),
          (VIconsLine.squaresFour, tr ? 'Varlık ekle' : 'Add asset', () => _showEditorModal(kind: _EntryKind.investment)),
          (VIconsLine.chartBar, tr ? 'Piyasalar' : 'Markets', () => showModalBottomSheet<void>(
            context: context, builder: (_) => SafeArea(child: Padding(padding: const EdgeInsets.all(16),
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                const VSheetHandle(), Text(l.planMarketLive, style: VText.title(c)), const SizedBox(height: 12),
                _buildLiveCurrencyStrip(),
              ]))))),
        ])
          Flexible(child: InkWell(onTap: run, borderRadius: BorderRadius.circular(18), child: SizedBox(width: 94,
            child: Column(children: [
              CircleAvatar(radius: 29, backgroundColor: c.text.withValues(alpha: .055), child: Icon(icon, size: 26, color: c.text)),
              const SizedBox(height: 7),
              Text(label, textAlign: TextAlign.center, style: VText.label(c, color: c.text)),
            ])))),
      ]),
      const SizedBox(height: 22),
      BudgetBand(label: l.planInvestmentRatio, ratio: ratio,
          left: '${l.planTotalAssets}  ${ledgerMoney(inv)}',
          right: '${l.planMonthlyNetIncome}  ${ledgerMoney(inc)}'),
    ]);
  }

  Widget _buildYearPicker() {
    // Önceki iki yıl, bu yıl ve gelecek yıl.
    final int thisYear = DateTime.now().year;
    final List<int> years = [for (int y = thisYear - 2; y <= thisYear + 1; y++) y];
    final c = context.vc;
    return PopupMenuButton<int>(
      onSelected: (y) => setState(() => _selectedYear = y),
      itemBuilder: (context) => years.map((y) => PopupMenuItem(value: y, child: Text("$y"))).toList(),
      child: VChip(children: [
        Text(capFirst(DateFormat('MMM yyyy', context.dateLocale).format(DateTime(_selectedYear, _selectedMonth)), context.dateLocale), style: VText.label(c, color: c.text).copyWith(fontWeight: FontWeight.w600)),
        const SizedBox(width: 4),
        Icon(VIcons.caretDown, size: 13, color: c.textMuted),
      ]),
    );
  }

  Widget _buildMonthStrip() {
    return SizedBox(
      height: 44,
      child: ListView.builder(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 16),
        itemCount: 12,
        itemBuilder: (context, index) {
          final int m = index + 1;
          final bool isSel = _selectedMonth == m;
          return GestureDetector(
            onTap: () => setState(() => _selectedMonth = m),
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 160),
              margin: const EdgeInsets.only(right: 8),
              padding: const EdgeInsets.symmetric(horizontal: 16),
              decoration: BoxDecoration(
                color: isSel ? c.action : c.surface,
                borderRadius: BorderRadius.circular(999),
              ),
              child: Center(
                child: Text(
                  capFirst(DateFormat('MMM', context.dateLocale).format(DateTime(2024, m)), context.dateLocale),
                  style: TextStyle(color: isSel ? c.onAction : c.textMuted, fontSize: 13, fontWeight: isSel ? FontWeight.w700 : FontWeight.w500),
                ),
              ),
            ),
          );
        },
      ),
    );
  }

  /// Piyasa kartı pazara göre: TR'de dolar/euro/gram altın (TL), ABD'de
  /// ons altın, EUR/USD ve Brent petrol ($).
  Widget _buildLiveCurrencyStrip() {
    final l = context.l10n;
    final List<Widget> cards = _m.isTR
        ? [
            _quoteCard(l.quoteUsd, _quotes.usdTry, r"$", VIcons.currencyCircleDollar, const Color(0xFF2E9E5B)),
            _quoteCard(l.quoteEur, _quotes.eurTry, "€", VIcons.coins, const Color(0xFF3478F6)),
            _quoteCard(l.quoteGoldGram, _quotes.goldGramTry, "gr", VIcons.sparkle, const Color(0xFF43721D)),
          ]
        : [
            _quoteCard(l.quoteGoldOunce, _quotes.goldOunceUsd, "oz", VIcons.sparkle, const Color(0xFF43721D)),
            _quoteCard("EUR/USD", _quotes.eurUsd, "€", VIcons.coins, const Color(0xFF3478F6), decimals: 4),
            _quoteCard(l.quoteBrent, _quotes.brentUsd, r"$", VIcons.gasPump, const Color(0xFF5A6270)),
          ];
    return Row(
      children: [
        for (int i = 0; i < cards.length; i++) ...[
          if (i > 0) const SizedBox(width: 10),
          Expanded(child: cards[i]),
        ],
      ],
    );
  }

  Widget _quoteCard(String title, double val, String sign, IconData icon, Color color, {int decimals = 2}) {
    return VCard(
      padding: const EdgeInsets.fromLTRB(12, 12, 12, 12),
      radius: 18,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(children: [
            VTile(icon: icon, color: color, size: 24),
            const Spacer(),
            if (_isLoadingRates) const CupertinoActivityIndicator(radius: 6),
          ]),
          const SizedBox(height: 10),
          Text(title, maxLines: 1, overflow: TextOverflow.ellipsis, style: VText.caption(c).copyWith(fontSize: 11)),
          const SizedBox(height: 2),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(
              val == 0 ? "…" : "$sign ${NumberFormat.decimalPatternDigits(locale: _m.numberLocale, decimalDigits: decimals).format(val)}",
              style: VText.amount(c, size: 15),
            ),
          ),
        ],
      ),
    );
  }

  // --- LİSTELER ------------------------------------------------------------

  Widget _buildDataList(Box box, _EntryKind kind) {
    final l = context.l10n;
    final List<MapEntry> entries = [];
    if (kind == _EntryKind.investment) {
      entries.addAll(Finance.currentAssets(box, _selectedYear, _selectedMonth));
    } else {
      entries.addAll(Finance.incomeEntries(box, _selectedYear, _selectedMonth));
    }

    if (entries.isEmpty) {
      final bool isIncome = kind == _EntryKind.income;
      return VCard(
        onTap: () => _showEditorModal(kind: kind),
        padding: const EdgeInsets.all(16),
        child: Row(children: [
          VTile(icon: VIcons.plus, color: isIncome ? const Color(0xFF2E9E5B) : const Color(0xFF3478F6), size: 36),
          const SizedBox(width: 12),
          Expanded(child: Text(isIncome ? l.planAddIncomeHint : l.planAddAssetHint, style: VText.body(c, color: c.textMuted))),
        ]),
      );
    }

    return Column(
      children: [
        for (final entry in entries) _entryRow(box, kind, entry),
      ],
    );
  }

  Widget _entryRow(Box box, _EntryKind kind, MapEntry entry) {
    final l = context.l10n;
    final item = entry.value;
    final String unit = item['unit'] ?? _m.currencyCode;
    final double amount = double.tryParse(item['amount']?.toString() ?? "0") ?? 0.0;

    final income = kind == _EntryKind.income;
    final displayValue = income
        ? Finance.incomeValue(box, item, _selectedYear, _selectedMonth)
        : amount * _rate(unit);
    final tr = context.dateLocale == 'tr';
    final received = income && Finance.receivedIn(item, _selectedYear, _selectedMonth);
    final status = received ? (tr ? 'Hesaba geçti' : 'Received') : (tr ? 'Bekleniyor' : 'Expected');
    final String recurrence = item['isRecurring'] == true ? l.recurring : l.oneTime;
    final String unitInfo = unit != _m.currencyCode ? ', ${_m.plain(amount)} ${assetUnitLabel(l, unit)}' : '';

    return Dismissible(
      key: ValueKey(entry.key),
      direction: DismissDirection.endToStart,
      background: Container(
        padding: const EdgeInsets.only(right: 20),
        color: c.danger,
        alignment: Alignment.centerRight,
        child: const Icon(VIcons.trash, color: Colors.white),
      ),
      onDismissed: (_) => kind == _EntryKind.investment ? Finance.deleteAsset(box, entry.key) : box.delete(entry.key),
      child: VLedgerRow(featured: true, inset: 4,
        leading: _leadingTile(kind, unit),
        title: (item['title'] ?? '').toString(),
        subtitle: income ? "$status · $recurrence" : "$recurrence$unitInfo",
        amount: ledgerMoney(displayValue),
        amountColor: received ? c.success : null,
        onTap: () => _showEditorModal(kind: kind, existingKey: entry.key, existingItem: item),
      ),
    );
  }

  Widget _leadingTile(_EntryKind kind, String unit) {
    if (kind == _EntryKind.income) return const LedgerIcon(VIconsLine.briefcase);
    if (unit.startsWith('XAU')) return const LedgerIcon(VIconsLine.sparkle, purple: true);
    if (unit == 'USD' || unit == 'EUR') return const LedgerIcon(VIconsLine.globe, mint: true);
    return const LedgerIcon(VIconsLine.wallet);
  }

  // --- DÜZENLEYİCİ ---------------------------------------------------------

  void _showEditorModal({required _EntryKind kind, dynamic existingKey, dynamic existingItem}) {
    final l = context.l10n;
    final bool isIncome = kind == _EntryKind.income;
    final tCon = TextEditingController(text: existingItem?['title'] ?? "");
    final aCon = TextEditingController(text: existingItem?['amount']?.toString() ?? "");
    final gCon = TextEditingController(text: existingItem?['grossAmount']?.toString() ?? "");

    final tr = context.dateLocale == 'tr';
    final period = DateTime(_selectedYear, _selectedMonth);
    final now = DateTime.now();
    final future = period.isAfter(DateTime(now.year, now.month));
    final monthLabel = DateFormat('MMMM yyyy', context.dateLocale).format(period);
    final storedDay = existingItem?['incomeDay'];
    int incomeDay = storedDay is int && storedDay >= 1 && storedDay <= 31 ? storedDay : 0;
    bool received = isIncome && existingItem != null && Finance.receivedIn(existingItem, period.year, period.month);
    bool isRec = existingItem?['isRecurring'] ?? false;
    bool isGross = existingItem?['isGross'] ?? false;
    String unit = existingItem?['unit'] ?? _m.currencyCode;

    // Seçilebilir birimler: pazarın birimleri + (varsa) kaydın kendi birimi.
    final List<String> units = [..._m.assetUnits];
    if (!units.contains(unit)) units.add(unit);
    // Gelirler her zaman ana para biriminde; birim seçimi yalnızca yatırımda.
    if (isIncome) unit = existingItem?['unit'] ?? _m.currencyCode;

    final ValueNotifier<double> liveValue = ValueNotifier(0.0);
    void updateLive() {
      liveValue.value = MarketSettings.parseDecimal(aCon.text) * _rate(unit);
    }
    aCon.addListener(updateLive);

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      builder: (sheetContext) => StatefulBuilder(
        builder: (context, setMState) => Padding(
          padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom + 24, left: 20, right: 20, top: 12),
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const VSheetHandle(),
                Row(children: [
                  Expanded(child: Text(isIncome ? l.editIncome : l.editInvestment, style: VText.title(c))),
                  if (existingKey != null)
                    IconButton(
                      icon: Icon(VIcons.trash, color: c.danger, size: 22),
                      onPressed: () {
                        isIncome ? incomeBox.delete(existingKey) : Finance.deleteAsset(investmentBox, existingKey);
                        Navigator.pop(sheetContext);
                      },
                    ),
                ]),
                const SizedBox(height: 18),
                TextField(controller: tCon, textCapitalization: TextCapitalization.sentences, decoration: InputDecoration(hintText: l.titleHint)),
                const SizedBox(height: 12),

                // Brüt maaş hesaplayıcısı Türk vergi kurallarına göre; ABD'de gösterilmez.
                if (isIncome && (_m.isTR || isGross)) ...[
                  _switchRow(l.isGrossSalary, isGross, (v) => setMState(() => isGross = v)),
                  if (isGross) ...[
                    const SizedBox(height: 8),
                    TextField(controller: gCon, keyboardType: TextInputType.number, decoration: InputDecoration(hintText: l.grossAmountHint)),
                  ],
                  const SizedBox(height: 12),
                ],

                if (!isGross)
                  Row(
                    children: [
                      Expanded(
                        flex: 2,
                        child: TextField(
                          controller: aCon,
                          keyboardType: const TextInputType.numberWithOptions(decimal: true),
                          decoration: InputDecoration(hintText: l.quantityHint, suffixText: isIncome ? _m.symbol : null),
                        ),
                      ),
                      if (!isIncome) ...[
                        const SizedBox(width: 10),
                        Expanded(
                          child: DropdownButtonFormField<String>(
                            initialValue: unit,
                            items: units.map((e) => DropdownMenuItem(value: e, child: Text(assetUnitLabel(l, e)))).toList(),
                            onChanged: (v) {
                              unit = v!;
                              updateLive();
                              setMState(() {});
                            },
                          ),
                        ),
                      ],
                    ],
                  ),

                ValueListenableBuilder(
                  valueListenable: liveValue,
                  builder: (context, double val, _) {
                    if (unit == _m.currencyCode || val == 0) return const SizedBox();
                    return Padding(
                      padding: const EdgeInsets.only(top: 10),
                      child: Text("= ${_m.money(val)}", style: VText.amount(c, color: c.success)),
                    );
                  },
                ),
                const SizedBox(height: 12),
                _switchRow(l.repeatMonthly, isRec, (v) => setMState(() {
                  isRec = v;
                  if (isIncome && !v) incomeDay = incomeDay.clamp(0, DateUtils.getDaysInMonth(period.year, period.month));
                })),
                if (isIncome) ...[
                  const SizedBox(height: 10),
                  DropdownButtonFormField<int>(
                    key: ValueKey('income-day-$isRec'), initialValue: incomeDay, isExpanded: true,
                    icon: Icon(VIconsLine.caretDown, size: 18, color: c.textMuted),
                    menuMaxHeight: 320,
                    decoration: InputDecoration(labelText: tr ? 'Beklenen gelir günü' : 'Expected income day'),
                    items: [
                      DropdownMenuItem(value: 0, child: Text(tr ? 'Belirtilmedi' : 'Not set')),
                      for (int day = 1; day <= (isRec ? 31 : DateUtils.getDaysInMonth(period.year, period.month)); day++)
                        DropdownMenuItem(value: day, child: Text(isRec
                          ? (tr ? 'Her ayın $day. günü' : 'Day $day each month')
                          : DateFormat('d MMMM', context.dateLocale).format(DateTime(period.year, period.month, day)))),
                    ],
                    onChanged: (value) => setMState(() => incomeDay = value ?? 0),
                  ),
                  if (isRec && incomeDay > 28)
                    Text(tr ? 'Kısa aylarda ayın son günü kullanılır.' : 'Shorter months use their last day.', style: VText.caption(c)),
                  const SizedBox(height: 10),
                  if (!future)
                    KeyedSubtree(key: const Key('income-received'),
                      child: _switchRow(tr ? 'Hesaba geçti' : 'Received', received, (v) => setMState(() => received = v))),
                  const SizedBox(height: 8),
                  Text(future
                    ? (tr ? '$monthLabel için beklenen gelir.' : 'Expected income for $monthLabel.')
                    : (tr ? 'Bu seçim yalnızca $monthLabel için geçerli.' : 'This status only applies to $monthLabel.'),
                    style: VText.caption(c)),
                ],
                const SizedBox(height: 20),
                ElevatedButton(
                  key: const Key('entry-save'),
                  onPressed: () {
                    final String recordDate = existingItem != null
                        ? existingItem['date']
                        : DateTime(_selectedYear, _selectedMonth, 1).toIso8601String();
                    final data = {
                      if (isIncome && incomeDay != 0) 'incomeDay': incomeDay,
                      if (isIncome) 'receivedMonths': Finance.receiptMonths(
                          existingItem ?? const {}, period.year, period.month, received),
                      'title': tCon.text,
                      'amount': MarketSettings.parseDecimal(aCon.text),
                      'grossAmount': MarketSettings.parseDecimal(gCon.text),
                      'isGross': isGross,
                      'isRecurring': isRec,
                      'unit': unit,
                      'date': recordDate,
                    };
                    final Box target = isIncome ? incomeBox : investmentBox;
                    if (existingKey != null) {
                      target.put(existingKey, data);
                    } else {
                      target.add(data);
                    }
                    Navigator.pop(sheetContext);
                  },
                  child: Text(l.save),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _switchRow(String label, bool value, ValueChanged<bool> onChanged) {
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 4, 8, 4),
      decoration: c.inset(),
      child: Row(children: [
        Expanded(child: Text(label, style: VText.body(c))),
        Switch(value: value, onChanged: onChanged),
      ]),
    );
  }
}
