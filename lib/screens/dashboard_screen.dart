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
          title: l.planMyAssets,
          overline: l.planMarketLive,
          onRefresh: _fetchLiveRates,
          trailing: _buildYearPicker(),
          header: _buildHeroFigures(inc, inv),
          slivers: [
            SliverToBoxAdapter(child: _buildMonthStrip()),
            VSliverBox(padding: const EdgeInsets.fromLTRB(16, 14, 16, 0), child: _buildLiveCurrencyStrip()),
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
    final double ratio = (inv / ((inc + inv) > 0 ? (inc + inv) : 1)).clamp(0.0, 1.0);
    const white70 = Color(0xB3FFFFFF);
    Widget fig(String label, double value) => Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(label, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w500, color: white70)),
              const SizedBox(height: 4),
              FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerLeft,
                child: Text(_m.moneyWhole(value), style: VText.display(c, size: 30).copyWith(color: Colors.white)),
              ),
            ],
          ),
        );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(children: [fig(l.planMonthlyNetIncome, inc), const SizedBox(width: 16), fig(l.planTotalAssets, inv)]),
        const SizedBox(height: 16),
        Row(children: [
          Text(l.planInvestmentRatio, style: const TextStyle(fontSize: 12, color: white70)),
          const Spacer(),
          Text(NumberFormat.percentPattern(context.dateLocale).format(ratio),
              style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: Colors.white)),
        ]),
        const SizedBox(height: 8),
        VProgress(value: ratio, color: const Color(0xFF8FA5FF), height: 6),
      ],
    );
  }

  Widget _buildYearPicker() {
    // Önceki iki yıl, bu yıl ve gelecek yıl.
    final int thisYear = DateTime.now().year;
    final List<int> years = [for (int y = thisYear - 2; y <= thisYear + 1; y++) y];
    return PopupMenuButton<int>(
      onSelected: (y) => setState(() => _selectedYear = y),
      itemBuilder: (context) => years.map((y) => PopupMenuItem(value: y, child: Text("$y"))).toList(),
      child: VChip(children: [
        Text("$_selectedYear", style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: Colors.white)),
        const SizedBox(width: 4),
        const Icon(VIcons.caretDown, size: 13, color: Colors.white),
      ]),
    );
  }

  Widget _buildMonthStrip() {
    return SizedBox(
      height: 36,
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
                color: isSel ? Colors.white : c.surface,
                borderRadius: BorderRadius.circular(999),
                border: Border.all(color: isSel ? Colors.white : c.border, width: 0.5),
              ),
              child: Center(
                child: Text(
                  capFirst(DateFormat('MMM', context.dateLocale).format(DateTime(2024, m)), context.dateLocale),
                  style: TextStyle(color: isSel ? const Color(0xFF0B1638) : c.textMuted, fontSize: 13, fontWeight: isSel ? FontWeight.w700 : FontWeight.w500),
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
            _quoteCard(l.quoteUsd, _quotes.usdTry, r"$", VIcons.currencyCircleDollar, const [Color(0xFF6EE7B7), Color(0xFF047857)]),
            _quoteCard(l.quoteEur, _quotes.eurTry, "€", VIcons.coins, const [Color(0xFF93C5FD), Color(0xFF2563EB)]),
            _quoteCard(l.quoteGoldGram, _quotes.goldGramTry, "gr", VIcons.sparkle, const [Color(0xFFFCD34D), Color(0xFFD97706)]),
          ]
        : [
            _quoteCard(l.quoteGoldOunce, _quotes.goldOunceUsd, "oz", VIcons.sparkle, const [Color(0xFFFCD34D), Color(0xFFD97706)]),
            _quoteCard("EUR/USD", _quotes.eurUsd, "€", VIcons.coins, const [Color(0xFF93C5FD), Color(0xFF2563EB)], decimals: 4),
            _quoteCard(l.quoteBrent, _quotes.brentUsd, r"$", VIcons.gasPump, const [Color(0xFF94A3B8), Color(0xFF475569)]),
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

  Widget _quoteCard(String title, double val, String sign, IconData icon, List<Color> colors, {int decimals = 2}) {
    return VCard(
      padding: const EdgeInsets.fromLTRB(12, 12, 12, 12),
      radius: 18,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(children: [
            VTile(icon: icon, colors: colors, size: 24),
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
    final DateTime viewDate = DateTime(_selectedYear, _selectedMonth, 28);

    // Varlıklar toplamla aynı kurala göre listelenir (eklendiği aydan sonra da durur).
    if (kind == _EntryKind.investment) entries.addAll(Finance.currentAssets(box, _selectedYear, _selectedMonth));
    for (var i = 0; kind == _EntryKind.income && i < box.length; i++) {
      final item = box.getAt(i);
      final key = box.keyAt(i);
      if (item == null) continue;
      final DateTime? itemDate = DateTime.tryParse(item['date'].toString());
      if (itemDate == null) continue;
      final bool isActive = item['isRecurring'] == true
          ? itemDate.isBefore(viewDate.add(const Duration(days: 1)))
          : (itemDate.month == _selectedMonth && itemDate.year == _selectedYear);
      if (isActive) entries.add(MapEntry(key, item));
    }

    if (entries.isEmpty) {
      final bool isIncome = kind == _EntryKind.income;
      return VCard(
        onTap: () => _showEditorModal(kind: kind),
        padding: const EdgeInsets.all(16),
        child: Row(children: [
          VTile(icon: VIcons.plus, colors: isIncome ? const [Color(0xFF6EE7B7), Color(0xFF047857)] : const [Color(0xFF93C5FD), Color(0xFF2563EB)], size: 36),
          const SizedBox(width: 12),
          Expanded(child: Text(isIncome ? l.planAddIncomeHint : l.planAddAssetHint, style: VText.body(c, color: c.textMuted))),
        ]),
      );
    }

    return VGroup(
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

    double displayValue;
    if (kind == _EntryKind.income && item['isGross'] == true) {
      final double gross = double.tryParse(item['grossAmount'].toString()) ?? 0.0;
      displayValue = Finance.netSalaryTR(incomeBox, gross, _selectedMonth, _selectedYear);
    } else {
      displayValue = amount * (kind == _EntryKind.investment ? _rate(unit) : 1.0);
    }

    final String recurrence = item['isRecurring'] == true ? l.recurring : l.oneTime;
    final String unitInfo = unit != _m.currencyCode ? ' · ${_m.plain(amount)} ${assetUnitLabel(l, unit)}' : '';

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
      child: VLedgerRow(
        leading: _leadingTile(kind, unit),
        title: (item['title'] ?? '').toString(),
        subtitle: "$recurrence$unitInfo",
        amount: _m.money(displayValue),
        amountColor: kind == _EntryKind.income ? c.success : null,
        onTap: () => _showEditorModal(kind: kind, existingKey: entry.key, existingItem: item),
      ),
    );
  }

  Widget _leadingTile(_EntryKind kind, String unit) {
    if (kind == _EntryKind.income) {
      return const VTile(icon: VIcons.briefcase, colors: [Color(0xFF6EE7B7), Color(0xFF047857)]);
    }
    if (unit == "XAU" || unit == "XAU_OZ") {
      return const VTile(icon: VIcons.sparkle, colors: [Color(0xFFFCD34D), Color(0xFFD97706)]);
    }
    if (unit == "USD" || unit == "EUR") {
      return const VTile(icon: VIcons.currencyCircleDollar, colors: [Color(0xFF5EEAD4), Color(0xFF0F766E)]);
    }
    return const VTile(icon: VIcons.piggyBank, colors: [Color(0xFF93C5FD), Color(0xFF2563EB)]);
  }

  // --- DÜZENLEYİCİ ---------------------------------------------------------

  void _showEditorModal({required _EntryKind kind, dynamic existingKey, dynamic existingItem}) {
    final l = context.l10n;
    final bool isIncome = kind == _EntryKind.income;
    final tCon = TextEditingController(text: existingItem?['title'] ?? "");
    final aCon = TextEditingController(text: existingItem?['amount']?.toString() ?? "");
    final gCon = TextEditingController(text: existingItem?['grossAmount']?.toString() ?? "");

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
                _switchRow(l.repeatMonthly, isRec, (v) => setMState(() => isRec = v)),
                const SizedBox(height: 20),
                ElevatedButton(
                  onPressed: () {
                    final String recordDate = existingItem != null
                        ? existingItem['date']
                        : DateTime(_selectedYear, _selectedMonth, 1).toIso8601String();
                    final data = {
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
