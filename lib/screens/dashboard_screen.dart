import 'package:flutter/material.dart';
import 'package:flutter/cupertino.dart';
import 'package:hive_flutter/hive_flutter.dart';
import 'package:intl/intl.dart';
import 'dart:async';

import '../currency_service.dart';
import '../l10n/labels.dart';
import '../market.dart';
import '../theme/app_theme.dart';

enum _EntryKind { income, investment }

class DashboardScreen extends StatefulWidget {
  const DashboardScreen({super.key});

  @override
  State<DashboardScreen> createState() => _DashboardScreenState();
}

class _DashboardScreenState extends State<DashboardScreen> with TickerProviderStateMixin {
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

    _timer = Timer.periodic(const Duration(seconds: 60), (Timer t) {
      if (mounted) _fetchLiveRates();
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

  // --- TR MAAŞ VERGİSİ MOTORU (yalnızca Türkiye pazarında kullanılır) ---

  double _calculateRealCumulativeMatrah(int currentMonth) {
    double totalPastMatrah = 0.0;
    for (int m = 1; m < currentMonth; m++) {
      double monthGross = _getGrossForMonth(m, _selectedYear);
      if (monthGross > 0) {
         const double tavan = 247725.30;
         double esasK = monthGross > tavan ? tavan : monthGross;
         double sgk = esasK * 0.14;
         double issizlik = esasK * 0.01;
         totalPastMatrah += (monthGross - sgk - issizlik);
      }
    }
    return totalPastMatrah;
  }

  double _calculateNetSalary(double grossAmount, int targetMonth) {
    if (grossAmount <= 0) return 0.0;

    final List<double> vergiDilimleri = [190000, 430000, 1280000, 4000000];
    final List<double> vergiOranlari = [0.15, 0.20, 0.27, 0.35, 0.40];
    const double asgariBrut = 33030.04;
    const double sgkTavani = 247725.30;

    double esasKazanc = grossAmount > sgkTavani ? sgkTavani : grossAmount;
    double sgkIsci = esasKazanc * 0.14;
    double issizlikIsci = esasKazanc * 0.01;
    double aylikMatrah = grossAmount - sgkIsci - issizlikIsci;

    double gercekKumulatifMatrah = _calculateRealCumulativeMatrah(targetMonth);
    double hamVergi = _calculateLayeredTax(aylikMatrah, gercekKumulatifMatrah, vergiDilimleri, vergiOranlari);

    double damgaVergisi = grossAmount * 0.00759;
    double araNet = grossAmount - sgkIsci - issizlikIsci - hamVergi - damgaVergisi;

    double asgariMatrah = asgariBrut * 0.85;
    double asgariKumulatif = asgariMatrah * (targetMonth - 1);
    double gvIstisnasi = _calculateLayeredTax(asgariMatrah, asgariKumulatif, vergiDilimleri, vergiOranlari);
    double dvIstisnasi = asgariBrut * 0.00759;

    return double.parse((araNet + gvIstisnasi + dvIstisnasi).toStringAsFixed(2));
  }

  double _calculateLayeredTax(double monthlyTaxable, double startCum, List<double> limits, List<double> rates) {
    double tax = 0;
    double remaining = monthlyTaxable;
    double currentCum = startCum;

    for (int i = 0; i < limits.length; i++) {
      if (currentCum < limits[i]) {
        double gap = limits[i] - currentCum;
        double taxableInThisBracket = remaining > gap ? gap : remaining;
        tax += taxableInThisBracket * rates[i];
        remaining -= taxableInThisBracket;
        currentCum += taxableInThisBracket;
      }
      if (remaining <= 0) break;
    }
    if (remaining > 0) tax += remaining * rates.last;
    return tax;
  }

  double _getGrossForMonth(int month, int year) {
    double lastFoundGross = 0.0;
    DateTime targetDate = DateTime(year, month, 28);

    var entries = incomeBox.values.where((item) {
      if (item == null) return false;
      bool isGross = item['isGross'] == true;

      DateTime itemDate = DateTime.parse(item['date']);
      bool dateValid = item['isRecurring'] == true
          ? itemDate.isBefore(targetDate.add(const Duration(days: 1)))
          : (itemDate.month == month && itemDate.year == year);

      return isGross && dateValid;
    }).toList();

    if (entries.isNotEmpty) {
      entries.sort((a, b) => DateTime.parse(a['date']).compareTo(DateTime.parse(b['date'])));
      lastFoundGross = double.tryParse(entries.last['grossAmount'].toString()) ?? 0.0;
    }
    return lastFoundGross;
  }

  double _calculateMonthlyIncome() {
    double total = 0.0;
    DateTime viewDate = DateTime(_selectedYear, _selectedMonth, 28);

    for (var item in incomeBox.values) {
      if (item == null || item['isGross'] == true) continue;

      DateTime itemDate = DateTime.parse(item['date']);
      bool isActive = item['isRecurring'] == true
          ? (itemDate.isBefore(viewDate.add(const Duration(days: 1))))
          : (itemDate.month == _selectedMonth && itemDate.year == _selectedYear);

      if (isActive) total += (double.tryParse(item['amount']?.toString() ?? "0") ?? 0.0);
    }

    double currentGross = _getGrossForMonth(_selectedMonth, _selectedYear);
    if (currentGross > 0) {
      total += _calculateNetSalary(currentGross, _selectedMonth);
    }

    return total;
  }

  double _calculateCumulativeInvestment() {
    double total = 0.0;
    DateTime viewDate = DateTime(_selectedYear, _selectedMonth, 28);
    Map<String, dynamic> currentAssets = {};

    for (var item in investmentBox.values) {
      if (item == null) continue;
      DateTime itemDate = DateTime.parse(item['date']);

      if (itemDate.isBefore(viewDate.add(const Duration(days: 1)))) {
        String title = item['title'].toString().toLowerCase().trim();
        if (!currentAssets.containsKey(title) || itemDate.isAfter(DateTime.parse(currentAssets[title]['date']))) {
          currentAssets[title] = item;
        }
      }
    }

    currentAssets.forEach((k, v) {
      double quantity = double.tryParse(v['amount'].toString()) ?? 0.0;
      String unit = v['unit'] ?? "TRY";
      total += quantity * _rate(unit);
    });
    return total;
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    return Scaffold(
      body: SafeArea(
        bottom: false,
        child: ValueListenableBuilder(
          valueListenable: incomeBox.listenable(),
          builder: (context, Box b1, _) => ValueListenableBuilder(
            valueListenable: investmentBox.listenable(),
            builder: (context, Box b2, _) {
              final double inc = _calculateMonthlyIncome();
              final double inv = _calculateCumulativeInvestment();

              return CustomScrollView(
                physics: const BouncingScrollPhysics(),
                slivers: [
                  _buildHeader(),
                  _buildLiveCurrencyStrip(),
                  SliverToBoxAdapter(
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
                      child: _buildMainCard(inc, inv),
                    ),
                  ),
                  SliverToBoxAdapter(
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
                      child: Column(
                        children: [
                          _buildExpandableSection(l.planIncomes, incomeBox, _EntryKind.income),
                          const SizedBox(height: 12),
                          _buildExpandableSection(l.planInvestments, investmentBox, _EntryKind.investment),
                          const SizedBox(height: 120),
                        ],
                      ),
                    ),
                  ),
                ],
              );
            },
          ),
        ),
      ),
    );
  }

  // --- UI BİLEŞENLERİ ---

  Widget _buildHeader() {
    final l = context.l10n;
    return SliverToBoxAdapter(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 16, 20, 8),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Row(
                  children: [
                    Container(width: 6, height: 6, decoration: BoxDecoration(color: c.success, shape: BoxShape.circle)),
                    const SizedBox(width: 6),
                    Text(l.planMarketLive.toUpperCase(), style: VText.overline(c)),
                  ],
                ),
                _isLoadingRates
                  ? const CupertinoActivityIndicator(radius: 8)
                  : GestureDetector(
                      onTap: _fetchLiveRates,
                      child: Icon(Icons.refresh_rounded, size: 20, color: c.textSubtle),
                    ),
              ],
            ),
            const SizedBox(height: 8),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(l.planMyAssets, style: VText.display(c, size: 30)),
                _buildYearPickerPopUp(),
              ],
            ),
            const SizedBox(height: 16),
            _buildMonthStrip(),
          ],
        ),
      ),
    );
  }

  /// Piyasa kartı pazara göre: TR'de dolar/euro/gram altın (TL), ABD'de
  /// ons altın, EUR/USD ve Brent petrol ($).
  Widget _buildLiveCurrencyStrip() {
    final l = context.l10n;
    final List<Widget> cards = _m.isTR
        ? [
            _currencySmallCard(l.quoteUsd, _quotes.usdTry, r"$"),
            _currencySmallCard(l.quoteEur, _quotes.eurTry, "€"),
            _currencySmallCard(l.quoteGoldGram, _quotes.goldGramTry, "gr"),
          ]
        : [
            _currencySmallCard(l.quoteGoldOunce, _quotes.goldOunceUsd, "oz"),
            _currencySmallCard("EUR/USD", _quotes.eurUsd, "€", decimals: 4),
            _currencySmallCard(l.quoteBrent, _quotes.brentUsd, r"$"),
          ];
    return SliverToBoxAdapter(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
        child: Row(
          children: [
            for (int i = 0; i < cards.length; i++) ...[
              if (i > 0) const SizedBox(width: 10),
              cards[i],
            ],
          ],
        ),
      ),
    );
  }

  Widget _currencySmallCard(String title, double val, String sign, {int decimals = 2}) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
        decoration: c.card(radius: VRadius.md),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(title, maxLines: 1, overflow: TextOverflow.ellipsis, style: VText.caption(c).copyWith(fontSize: 11)),
            const SizedBox(height: 4),
            FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Text(
                val == 0 ? "…" : "$sign ${NumberFormat.decimalPatternDigits(locale: _m.numberLocale, decimalDigits: decimals).format(val)}",
                style: VText.amount(c, size: 14),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildMainCard(double inc, double inv) {
    final l = context.l10n;
    double balanceProgress = (inv / ((inc + inv) > 0 ? (inc + inv) : 1)).clamp(0.0, 1.0);
    return VCard(
      padding: const EdgeInsets.all(20),
      child: Column(
        children: [
          IntrinsicHeight(
            child: Row(
              children: [
                _summaryItem(l.planMonthlyNetIncome, inc, c.textSubtle),
                VerticalDivider(width: 24, color: c.border),
                _summaryItem(l.planTotalAssets, inv, c.success),
              ],
            ),
          ),
          const SizedBox(height: 20),
          _buildModernProgressBar(l.planInvestmentRatio, balanceProgress),
        ],
      ),
    );
  }

  Widget _summaryItem(String label, double value, Color labelColor) {
    return Expanded(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: VText.caption(c, color: labelColor)),
          const SizedBox(height: 6),
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(_m.money(value), style: VText.display(c, size: 22)),
          ),
        ],
      ),
    );
  }

  Widget _buildModernProgressBar(String title, double percent) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(title, style: VText.caption(c)),
            Text(NumberFormat.percentPattern(context.dateLocale).format(percent),
                style: VText.amount(c, size: 12, color: c.accent)),
          ],
        ),
        const SizedBox(height: 8),
        ClipRRect(
          borderRadius: BorderRadius.circular(4),
          child: LinearProgressIndicator(value: percent, minHeight: 6),
        ),
      ],
    );
  }

  Widget _buildExpandableSection(String title, Box box, _EntryKind kind) {
    final bool isIncome = kind == _EntryKind.income;
    return VCard(
      padding: EdgeInsets.zero,
      child: ExpansionTile(
        initiallyExpanded: true,
        shape: const Border(),
        collapsedShape: const Border(),
        leading: VIconBox(isIncome ? CupertinoIcons.money_dollar_circle : CupertinoIcons.chart_bar_square,
            color: isIncome ? c.success : c.accent, size: 32),
        title: Text(title, style: VText.heading(c)),
        trailing: IconButton(
          icon: const Icon(Icons.add_rounded, size: 22),
          color: c.accent,
          onPressed: () => _showEditorModal(kind: kind),
        ),
        children: [
          _buildDataList(box, kind),
          const SizedBox(height: 10),
        ],
      ),
    );
  }

  Widget _buildDataList(Box box, _EntryKind kind) {
    final l = context.l10n;
    final List<MapEntry> entries = [];
    DateTime viewDate = DateTime(_selectedYear, _selectedMonth, 28);

    for (var i = 0; i < box.length; i++) {
      final item = box.getAt(i);
      final key = box.keyAt(i);
      if (item == null) continue;

      DateTime itemDate = DateTime.parse(item['date']);
      bool isRecurring = item['isRecurring'] == true;
      bool isCurrent = itemDate.month == _selectedMonth && itemDate.year == _selectedYear;

      bool isActive = isRecurring
          ? (itemDate.isBefore(viewDate.add(const Duration(days: 1))))
          : isCurrent;

      if (isActive) {
        entries.add(MapEntry(key, item));
      }
    }

    if (entries.isEmpty) {
      return Padding(
        padding: const EdgeInsets.all(20),
        child: Text(l.noRecords, style: VText.caption(c)),
      );
    }

    return ListView.builder(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      itemCount: entries.length,
      itemBuilder: (context, index) {
        final entry = entries[index];
        final item = entry.value;
        final String unit = item['unit'] ?? _m.currencyCode;
        double amount = (double.tryParse(item['amount']?.toString() ?? "0") ?? 0.0);

        double displayValue;
        if (kind == _EntryKind.income && item['isGross'] == true) {
           double gross = double.tryParse(item['grossAmount'].toString()) ?? 0.0;
           displayValue = _calculateNetSalary(gross, _selectedMonth);
        } else {
           displayValue = amount * (kind == _EntryKind.investment ? _rate(unit) : 1.0);
        }

        final String recurrence = item['isRecurring'] == true ? l.recurring : l.oneTime;
        final String unitInfo = unit != _m.currencyCode ? ' (${_m.plain(amount)} ${assetUnitLabel(l, unit)})' : '';

        return Dismissible(
          key: ValueKey(entry.key),
          direction: DismissDirection.endToStart,
          background: Container(
            padding: const EdgeInsets.only(right: 20),
            color: c.danger,
            alignment: Alignment.centerRight,
            child: const Icon(Icons.delete_outline, color: Colors.white),
          ),
          onDismissed: (_) => box.delete(entry.key),
          child: ListTile(
            dense: true,
            leading: _getLeadingIcon(kind, unit),
            title: Text(item['title']),
            subtitle: Text("$recurrence$unitInfo"),
            trailing: Text(_m.money(displayValue), style: VText.amount(c, size: 14)),
            onTap: () => _showEditorModal(kind: kind, existingKey: entry.key, existingItem: item),
          ),
        );
      },
    );
  }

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

    ValueNotifier<double> liveValue = ValueNotifier(0.0);
    void updateLive() {
      liveValue.value = MarketSettings.parseDecimal(aCon.text) * _rate(unit);
    }
    aCon.addListener(updateLive);

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      builder: (sheetContext) => StatefulBuilder(
        builder: (context, setMState) => Padding(
          padding: EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom, left: 24, right: 24, top: 12),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const VSheetHandle(),
              Text(isIncome ? l.editIncome : l.editInvestment, style: VText.title(c, size: 18)),
              const SizedBox(height: 20),
              TextField(controller: tCon, decoration: InputDecoration(hintText: l.titleHint)) ,
              const SizedBox(height: 15),

              // Brüt maaş hesaplayıcısı Türk vergi kurallarına göre; ABD'de gösterilmez.
              if (isIncome && (_m.isTR || isGross)) ...[
                Row(
                  children: [
                    Text(l.isGrossSalary),
                    const Spacer(),
                    Switch(value: isGross, onChanged: (v) => setMState(() => isGross = v)),
                  ],
                ),
                if (isGross)
                  TextField(controller: gCon, keyboardType: TextInputType.number, decoration: InputDecoration(hintText: l.grossAmountHint)) ,
              ],

              if (!isGross)
                Row(
                  children: [
                    Expanded(
                      flex: 2,
                      child: TextField(
                        controller: aCon,
                        keyboardType: const TextInputType.numberWithOptions(decimal: true),
                        decoration: InputDecoration(
                          hintText: l.quantityHint,
                          suffixText: isIncome ? _m.symbol : null,
                        ),
                      ),
                    ),
                    if (!isIncome) ...[
                      const SizedBox(width: 10),
                      Expanded(
                        child: DropdownButtonFormField<String>(
                          initialValue: unit,
                          items: units.map((e) => DropdownMenuItem(value: e, child: Text(assetUnitLabel(l, e)))).toList(),
                          onChanged: (v) { unit = v!; updateLive(); setMState(() {}); },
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
                }
              ),
              const SizedBox(height: 15),
              Row(
                children: [
                  Text(l.repeatMonthly),
                  const Spacer(),
                  Switch(value: isRec, onChanged: (v) => setMState(() => isRec = v)),
                ],
              ),
              const SizedBox(height: 25),

              SizedBox(
                width: double.infinity,
                child: ElevatedButton(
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

                    setState(() {});
                    Navigator.pop(sheetContext);
                  },
                  child: Text(l.save),
                ),
              ),
              const SizedBox(height: 30),
            ],
          ),
        ),
      ),
    );
  }

  Widget _getLeadingIcon(_EntryKind kind, String unit) {
    final bool isIncome = kind == _EntryKind.income;
    IconData icon = isIncome ? CupertinoIcons.money_dollar : CupertinoIcons.chart_pie_fill;
    Color color = isIncome ? c.success : c.accent;
    if (unit == "XAU" || unit == "XAU_OZ") color = c.warning;
    if (unit == "USD") color = c.success;
    return VIconBox(icon, color: color, size: 32);
  }

  Widget _buildMonthStrip() {
    return SizedBox(
      height: 34,
      child: ListView.builder(
        scrollDirection: Axis.horizontal,
        itemCount: 12,
        itemBuilder: (context, index) {
          int m = index + 1;
          bool isSel = _selectedMonth == m;
          return GestureDetector(
            onTap: () => setState(() => _selectedMonth = m),
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 150),
              margin: const EdgeInsets.only(right: 8),
              padding: const EdgeInsets.symmetric(horizontal: 16),
              decoration: BoxDecoration(
                color: isSel ? (c.isDark ? c.raised : c.text) : c.surface,
                borderRadius: BorderRadius.circular(c.isDark ? VRadius.sm : 999),
                border: Border.all(color: isSel && c.isDark ? c.borderStrong : c.border),
              ),
              child: Center(child: Text(DateFormat('MMM', context.dateLocale).format(DateTime(2024, m)),
                  style: TextStyle(color: isSel ? (c.isDark ? c.text : Colors.white) : c.textMuted, fontSize: 13, fontWeight: isSel ? FontWeight.w600 : FontWeight.w500))),
            ),
          );
        },
      ),
    );
  }

  Widget _buildYearPickerPopUp() {
    // Önceki iki yıl, bu yıl ve gelecek yıl (eskiden 2024-2026 sabitti).
    final int thisYear = DateTime.now().year;
    final List<int> years = [for (int y = thisYear - 2; y <= thisYear + 1; y++) y];
    return PopupMenuButton<int>(
      onSelected: (y) => setState(() => _selectedYear = y),
      itemBuilder: (context) => years.map((y) => PopupMenuItem(value: y, child: Text("$y"))).toList(),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        decoration: c.inset(radius: c.isDark ? VRadius.sm : 999),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text("$_selectedYear", style: VText.amount(c, size: 13, weight: FontWeight.w500)),
            Icon(Icons.expand_more_rounded, size: 16, color: c.textSubtle),
          ],
        ),
      ),
    );
  }
}
