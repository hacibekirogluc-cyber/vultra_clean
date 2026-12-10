import 'dart:math';

import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';

import '../ads.dart';
import '../banks.dart';
import '../finance.dart';
import '../l10n/labels.dart';
import '../market.dart';
import '../premium.dart';
import '../theme/app_theme.dart';
import '../widgets/premium_gate.dart';

// --- GELİŞMİŞ BORÇ MODELİ ---
class Debt {
  String bankName;
  double amount;
  double limit;
  double monthlyInstallment;
  int payDay;
  int statementDay;
  int lastPaymentOffset;
  String type;
  int totalMonths;
  int paidMonths;
  bool isPaidThisMonth;

  /// ABD kredilerinde alt tür (personal, auto, mortgage, student); TR'de boş.
  String loanKind;

  /// Ek hesap faizi: TR'de aylık %, ABD'de yıllık APR %.
  double interestRate;

  Debt({
    required this.bankName,
    required this.amount,
    this.limit = 0,
    required this.monthlyInstallment,
    required this.payDay,
    this.statementDay = 15,
    this.lastPaymentOffset = 10,
    required this.type,
    this.totalMonths = 1,
    this.paidMonths = 0,
    this.isPaidThisMonth = false,
    this.loanKind = '',
    this.interestRate = 0,
  });

  /// Asgari ödeme pazara göre:
  /// TR kart: limit 100.000 üstü ise %40, değilse %20 (BDDK kuralı).
  /// ABD kart: bakiyenin %2'si, en az 25$ (bakiye daha azsa bakiyenin tamamı).
  /// Ek hesap: bu ay işleyecek faiz.
  double get minimumPayment {
    if (type == DebtType.overdraft) return Finance.overdraftMonthlyCost(toJson());
    if (type != DebtType.creditCard) return amount;
    if (MarketSettings.instance.isUS) {
      return max(amount * 0.02, min(amount, 25.0));
    }
    final double rate = (limit > 100000) ? 0.40 : 0.20;
    return amount * rate;
  }

  Map<String, dynamic> toJson() => {
        'bankName': bankName,
        'amount': amount,
        'limit': limit,
        'monthlyInstallment': monthlyInstallment,
        'payDay': payDay,
        'statementDay': statementDay,
        'lastPaymentOffset': lastPaymentOffset,
        'type': type,
        'totalMonths': totalMonths,
        'paidMonths': paidMonths,
        'isPaidThisMonth': isPaidThisMonth,
        'loanKind': loanKind,
        'interestRate': interestRate,
      };

  factory Debt.fromJson(Map<String, dynamic> json) => Debt(
        bankName: json['bankName'] ?? '',
        amount: ((json['amount'] ?? 0.0) as num).toDouble(),
        limit: ((json['limit'] ?? 0.0) as num).toDouble(),
        monthlyInstallment: ((json['monthlyInstallment'] ?? 0.0) as num).toDouble(),
        payDay: json['payDay'] ?? 1,
        statementDay: json['statementDay'] ?? 15,
        lastPaymentOffset: json['lastPaymentOffset'] ?? 10,
        type: json['type'] ?? DebtType.loan,
        totalMonths: json['totalMonths'] ?? 1,
        paidMonths: json['paidMonths'] ?? 0,
        isPaidThisMonth: json['isPaidThisMonth'] ?? false,
        loanKind: json['loanKind'] ?? '',
        interestRate: ((json['interestRate'] ?? 0.0) as num).toDouble(),
      );
}

// --- FORMATLAYICILAR ---

/// Faiz girişi: rakamlar iki ondalıkla okunur (222 -> 2,22 / 2.22).
class InterestRateFormatter extends TextInputFormatter {
  @override
  TextEditingValue formatEditUpdate(TextEditingValue oldValue, TextEditingValue newValue) {
    final String numOnly = newValue.text.replaceAll(RegExp(r'[^0-9]'), '');
    if (numOnly.isEmpty) return const TextEditingValue();
    final double value = double.parse(numOnly) / 100;
    String newText = value.toStringAsFixed(2);
    if (MarketSettings.instance.isTR) newText = newText.replaceAll('.', ',');
    return TextEditingValue(text: newText, selection: TextSelection.collapsed(offset: newText.length));
  }
}

/// Borçlar: Kartlar | Krediler | Ek hesap.
class BankaScreen extends StatefulWidget {
  const BankaScreen({super.key});
  @override
  State<BankaScreen> createState() => _BankaScreenState();
}

class _BankaScreenState extends State<BankaScreen> {
  List<Debt> myDebts = [];
  String _segment = DebtType.creditCard;
  String _selectedLoanKind = usLoanKinds.first;

  final TextEditingController _amountController = TextEditingController();
  final TextEditingController _limitController = TextEditingController();
  final TextEditingController _rateController = TextEditingController();
  final TextEditingController _termController = TextEditingController();
  final TextEditingController _dayController = TextEditingController();
  final TextEditingController _customBankNameController = TextEditingController();
  final TextEditingController _paymentController = TextEditingController();
  final TextEditingController _paidMonthsController = TextEditingController();

  int _tempStatementDay = 15;
  int _tempOffset = 10;

  MarketSettings get _m => MarketSettings.instance;
  VColors get c => context.vc;

  List<Bank> get _banks => _m.isTR ? turkishBanks : usBanks;

  @override
  void initState() {
    super.initState();
    PremiumService.instance.addListener(_onPremiumChanged);
    Finance.debtsRevision.addListener(_loadFromDisk);
    _loadFromDisk();
  }

  @override
  void dispose() {
    PremiumService.instance.removeListener(_onPremiumChanged);
    Finance.debtsRevision.removeListener(_loadFromDisk);
    for (final ctrl in [_amountController, _limitController, _rateController, _termController, _dayController, _customBankNameController, _paymentController, _paidMonthsController]) {
      ctrl.dispose();
    }
    super.dispose();
  }

  void _onPremiumChanged() {
    if (mounted) setState(() {});
  }

  Future<void> _loadFromDisk() async {
    final maps = await Finance.loadDebtMaps();
    if (mounted) setState(() => myDebts = maps.map(Debt.fromJson).toList());
  }

  Future<void> _saveToDisk() => Finance.saveDebtMaps(myDebts.map((d) => d.toJson()).toList());

  /// Ücretsiz sürümde en fazla [FreeLimits.maxAccounts] hesap. Daha fazlası
  /// olan eski kullanıcıların kayıtları korunur; yalnızca yeni ekleme kapanır.
  void _startAddAccount() {
    if (!FreeLimits.canAddAccount(myDebts.length)) {
      showPremiumGate(context, context.l10n.limitAccountsReached(FreeLimits.maxAccounts));
      return;
    }
    _showBankPicker();
  }

  /// Aylık taksit (anüite). TR'de girilen oran aylık faizdir; ABD'de yıllık
  /// APR girilir ve aylık oran APR / 12 olarak alınır.
  double _calculateLoanInstallment() {
    final double principal = MarketSettings.parseWhole(_amountController.text);
    final double entered = MarketSettings.parseDecimal(_rateController.text) / 100;
    final double monthlyRate = _m.isUS ? entered / 12 : entered;
    final int n = int.tryParse(_termController.text) ?? 0;
    if (principal <= 0 || monthlyRate <= 0 || n <= 0) return 0;
    return (principal * monthlyRate * pow(1 + monthlyRate, n)) / (pow(1 + monthlyRate, n) - 1);
  }

  String _formatDisplay(double val) => _m.moneyWhole(val < 0 ? 0 : val);

  String _rateText(double r) => NumberFormat.decimalPatternDigits(locale: _m.numberLocale, decimalDigits: 2).format(r);

  String _debtTitle(Debt d) {
    final l = context.l10n;
    if (d.type == DebtType.loan && d.loanKind.isNotEmpty) return '${d.bankName} · ${loanKindLabel(l, d.loanKind)}';
    return d.bankName;
  }

  String _segLabel(AppLocalizations l, String type) {
    if (type == DebtType.creditCard) return l.debtsSegCards;
    if (type == DebtType.loan) return l.debtsSegLoans;
    return _m.isTR ? l.debtsSegOverdraftTR : l.debtsSegLineOfCredit;
  }

  // --- EKRAN ---------------------------------------------------------------

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final double total = myDebts.fold(0.0, (s, d) => s + max(0.0, d.amount));
    final double due = myDebts.where((d) => !d.isPaidThisMonth).fold(0.0, (s, d) => s + Finance.monthlyDue(d.toJson()));
    const white70 = Color(0xB3FFFFFF);

    final items = myDebts.where((d) => d.type == _segment).toList();

    return VPage(
      title: l.navAccounts,
      overline: l.debtsOverline,
      onRefresh: _loadFromDisk,
      trailing: VGlassIconButton(icon: VIcons.plus, onTap: _startAddAccount),
      header: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(l.homeTotalDebt, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w500, color: white70)),
          const SizedBox(height: 4),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(_formatDisplay(total), style: VText.display(c, size: 42).copyWith(color: Colors.white)),
          ),
          const SizedBox(height: 10),
          if (myDebts.isNotEmpty)
            Wrap(spacing: 8, runSpacing: 8, children: [
              VChip(children: [
                Text('${l.homeDueThisMonth} ', style: const TextStyle(fontSize: 13, color: white70)),
                Text(_formatDisplay(due), style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: Colors.white)),
              ]),
            ]),
          const SizedBox(height: 22),
          VSegmented<String>(
            values: const [DebtType.creditCard, DebtType.loan, DebtType.overdraft],
            labels: [_segLabel(l, DebtType.creditCard), _segLabel(l, DebtType.loan), _segLabel(l, DebtType.overdraft)],
            selected: _segment,
            onChanged: (v) => setState(() => _segment = v),
          ),
        ],
      ),
      slivers: [
        if (items.isEmpty)
          VSliverBox(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 0),
            child: VEmptyState(
              icon: _segIcon(_segment),
              title: _emptyTitle(l),
              body: _emptyBody(l),
              actionLabel: l.addAction,
              onAction: _startAddAccount,
            ),
          )
        else
          for (final d in items)
            VSliverBox(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
              child: d.type == DebtType.creditCard
                  ? _creditCard(d)
                  : d.type == DebtType.loan
                      ? _loanCard(d)
                      : _overdraftCard(d),
            ),
      ],
    );
  }

  IconData _segIcon(String type) {
    if (type == DebtType.loan) return VIcons.bank;
    if (type == DebtType.overdraft) return VIcons.percent;
    return VIcons.creditCard;
  }

  String _emptyTitle(AppLocalizations l) {
    if (_segment == DebtType.loan) return l.debtsEmptyLoansTitle;
    if (_segment == DebtType.overdraft) return _m.isTR ? l.debtsEmptyOverdraftTitleTR : l.debtsEmptyLineTitle;
    return l.debtsEmptyCardsTitle;
  }

  String _emptyBody(AppLocalizations l) {
    if (_segment == DebtType.loan) return l.debtsEmptyLoansBody;
    if (_segment == DebtType.overdraft) return _m.isTR ? l.debtsEmptyOverdraftBodyTR : l.debtsEmptyLineBody;
    return l.debtsEmptyCardsBody;
  }

  // --- KART ----------------------------------------------------------------

  Widget _creditCard(Debt d) {
    final l = context.l10n;
    final Color col = bankColor(d.bankName);
    final double available = max(0.0, d.limit - d.amount);
    final double usage = d.limit > 0 ? (d.amount / d.limit).clamp(0.0, 1.0) : 0;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        GestureDetector(
          onTap: () => _showCardDetails(d),
          onLongPress: () => _editDebt(d),
          child: Container(
            height: 196,
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(VRadius.card),
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [Color.lerp(col, Colors.white, 0.08)!, Color.lerp(col, const Color(0xFF05070D), 0.55)!],
              ),
              border: Border.all(color: Colors.white.withValues(alpha: 0.14), width: 0.5),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(children: [
                  Expanded(child: Text(d.bankName, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.w600))),
                  const Icon(VIconsLine.creditCard, color: Colors.white70, size: 22),
                ]),
                const Spacer(),
                Text(l.currentDebt, style: const TextStyle(color: Colors.white70, fontSize: 12, fontWeight: FontWeight.w500)),
                const SizedBox(height: 2),
                FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: Text(_formatDisplay(d.amount), style: VText.display(c, size: 30).copyWith(color: Colors.white)),
                ),
                const SizedBox(height: 12),
                if (d.limit > 0) ...[
                  ClipRRect(
                    borderRadius: BorderRadius.circular(3),
                    child: LinearProgressIndicator(value: usage, minHeight: 4, backgroundColor: Colors.white24, color: Colors.white),
                  ),
                  const SizedBox(height: 6),
                  Row(children: [
                    Expanded(child: Text(l.limitLine(_formatDisplay(d.limit)), style: const TextStyle(color: Colors.white70, fontSize: 12))),
                    Text(l.availableLine(_formatDisplay(available)), style: const TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.w600)),
                  ]),
                ],
              ],
            ),
          ),
        ),
        const SizedBox(height: 8),
        _paymentStrip(d, l.cardDueLine(d.statementDay, d.payDay)),
      ],
    );
  }

  /// Kartın / kredinin altındaki "son ödeme · Öde" satırı.
  Widget _paymentStrip(Debt d, String info) {
    final l = context.l10n;
    return VCard(
      padding: const EdgeInsets.fromLTRB(14, 8, 10, 8),
      radius: 16,
      child: Row(children: [
        Icon(VIcons.calendarBlank, size: 16, color: c.textSubtle),
        const SizedBox(width: 8),
        Expanded(child: Text(info, maxLines: 1, overflow: TextOverflow.ellipsis, style: VText.caption(c))),
        IconButton(
          visualDensity: VisualDensity.compact,
          onPressed: () => _editDebt(d),
          icon: Icon(VIconsLine.pencilSimple, size: 18, color: c.textMuted),
        ),
        d.isPaidThisMonth
            ? Padding(
                padding: const EdgeInsets.symmetric(horizontal: 6),
                child: Row(children: [
                  Icon(VIcons.checkCircle, size: 16, color: c.success),
                  const SizedBox(width: 4),
                  Text(l.statusPaid, style: VText.label(c, color: c.success)),
                ]),
              )
            : SizedBox(
                height: 32,
                child: ElevatedButton(
                  style: ElevatedButton.styleFrom(minimumSize: const Size(56, 32), padding: const EdgeInsets.symmetric(horizontal: 14)),
                  onPressed: () => _showPaymentSheet(d),
                  child: Text(l.pay, style: const TextStyle(fontSize: 14)),
                ),
              ),
      ]),
    );
  }

  // --- KREDİ ---------------------------------------------------------------

  Widget _loanCard(Debt d) {
    final l = context.l10n;
    final double progress = d.totalMonths > 0 ? (d.paidMonths / d.totalMonths).clamp(0.0, 1.0) : 0;
    final int left = max(0, d.totalMonths - d.paidMonths);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        VCard(
          onTap: () => _editDebt(d),
          padding: const EdgeInsets.all(18),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(children: [
                BankAvatar(d.bankName, size: 40),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(_debtTitle(d), maxLines: 1, overflow: TextOverflow.ellipsis, style: VText.body(c, weight: FontWeight.w600)),
                    const SizedBox(height: 2),
                    Text(l.installmentsLeft(left), style: VText.caption(c)),
                  ]),
                ),
                Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
                  Text(_formatDisplay(d.monthlyInstallment), style: VText.amount(c, size: 17)),
                  Text(l.perMonth, style: VText.caption(c)),
                ]),
              ]),
              const SizedBox(height: 16),
              Row(children: [
                Text(l.remainingDebt, style: VText.caption(c)),
                const Spacer(),
                Text(_formatDisplay(d.amount), style: VText.amount(c, size: 14)),
              ]),
              const SizedBox(height: 8),
              VProgress(value: progress, color: c.success, height: 6),
              const SizedBox(height: 6),
              Text(l.installmentProgress(d.paidMonths, d.totalMonths), style: VText.caption(c)),
            ],
          ),
        ),
        const SizedBox(height: 8),
        _paymentStrip(d, l.paymentDayLine(d.payDay)),
      ],
    );
  }

  // --- EK HESAP (KMH / kredi limiti) ----------------------------------------

  Widget _overdraftCard(Debt d) {
    final l = context.l10n;
    final json = d.toJson();
    final double used = max(0.0, d.amount);
    final double usage = d.limit > 0 ? (used / d.limit).clamp(0.0, 1.0) : 0;
    final double monthlyCost = Finance.overdraftMonthlyCost(json);
    final double interestOnly = Finance.overdraftInterestOnly(json);
    final double taxes = monthlyCost - interestOnly;
    final int daysInMonth = DateUtils.getDaysInMonth(DateTime.now().year, DateTime.now().month);
    final double daily = monthlyCost / daysInMonth;
    final String rateText = d.interestRate > 0
        ? (_m.isTR ? l.monthlyRateValue(_rateText(d.interestRate)) : l.aprValue(_rateText(d.interestRate)))
        : l.rateNotSet;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        VCard(
          onTap: () => _editDebt(d),
          padding: const EdgeInsets.all(18),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(children: [
                BankAvatar(d.bankName, size: 40),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(d.bankName, maxLines: 1, overflow: TextOverflow.ellipsis, style: VText.body(c, weight: FontWeight.w600)),
                    const SizedBox(height: 2),
                    Text(rateText, style: VText.caption(c, color: d.interestRate > 0 ? null : c.warning)),
                  ]),
                ),
                Icon(VIconsLine.pencilSimple, size: 18, color: c.textSubtle),
              ]),
              const SizedBox(height: 18),
              Text(l.overdraftUsed, style: VText.caption(c)),
              const SizedBox(height: 2),
              FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerLeft,
                child: Text(_formatDisplay(used), style: VText.display(c, size: 30)),
              ),
              if (d.limit > 0) ...[
                const SizedBox(height: 12),
                VProgress(value: usage, color: usage > 0.8 ? c.danger : c.warning, height: 8),
                const SizedBox(height: 6),
                Row(children: [
                  Expanded(child: Text(l.limitLine(_formatDisplay(d.limit)), style: VText.caption(c))),
                  Text(l.availableLine(_formatDisplay(d.limit - used)), style: VText.caption(c, color: c.text)),
                ]),
              ],
            ],
          ),
        ),
        if (monthlyCost > 0) ...[
          const SizedBox(height: 10),
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: c.warning.withValues(alpha: 0.10),
              borderRadius: BorderRadius.circular(VRadius.md),
              border: Border.all(color: c.warning.withValues(alpha: 0.28), width: 0.5),
            ),
            child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Icon(VIcons.warningCircle, color: c.warning, size: 20),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  _m.isTR
                      ? l.overdraftWarningTR(_formatDisplay(monthlyCost), _formatDisplay(interestOnly), _formatDisplay(taxes))
                      : l.overdraftWarningUS(_formatDisplay(monthlyCost)),
                  style: VText.body(c, color: c.text).copyWith(fontSize: 14, height: 1.35),
                ),
              ),
            ]),
          ),
        ],
        const SizedBox(height: 10),
        Row(children: [
          Expanded(
            child: _miniWidget(
              const VTile(icon: VIcons.clockCountdown, colors: [Color(0xFFC4B5FD), Color(0xFF7C3AED)], size: 30),
              _m.money(daily),
              l.dailyInterestCost,
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: _miniWidget(
              const VTile(icon: VIcons.calendarCheck, colors: [Color(0xFF93C5FD), Color(0xFF2563EB)], size: 30),
              l.dayOfMonth(d.payDay),
              l.interestChargeDay,
            ),
          ),
        ]),
        const SizedBox(height: 8),
        _paymentStrip(d, l.overdraftPayHint),
      ],
    );
  }

  Widget _miniWidget(Widget tile, String value, String label) {
    return VCard(
      padding: const EdgeInsets.all(14),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        tile,
        const SizedBox(height: 16),
        FittedBox(fit: BoxFit.scaleDown, alignment: Alignment.centerLeft, child: Text(value, style: VText.amount(c, size: 18))),
        const SizedBox(height: 2),
        Text(label, maxLines: 1, overflow: TextOverflow.ellipsis, style: VText.caption(c)),
      ]),
    );
  }

  // --- AYRINTI VE ÖDEME ----------------------------------------------------

  void _showCardDetails(Debt cc) {
    final l = context.l10n;
    showModalBottomSheet(
      context: context,
      builder: (sheetContext) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const VSheetHandle(),
              Text(l.detailsTitle(cc.bankName), style: VText.title(c, size: 20)),
              const SizedBox(height: 14),
              VGroup(indent: 16, children: [
                _infoRow(l.totalLimit, _formatDisplay(cc.limit)),
                _infoRow(l.currentDebt, _formatDisplay(cc.amount), color: c.danger),
                _infoRow(l.availableLimit, _formatDisplay(cc.limit - cc.amount), color: c.success),
                _infoRow(l.payMinimum, _formatDisplay(cc.minimumPayment)),
                _infoRow(l.statementDay, "${cc.statementDay}"),
                _infoRow(l.dueDay, l.dayOfMonth(cc.payDay)),
              ]),
              const SizedBox(height: 18),
              ElevatedButton(
                onPressed: () {
                  Navigator.pop(sheetContext);
                  _showPaymentSheet(cc);
                },
                child: Text(l.makePayment),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _infoRow(String label, String value, {Color? color}) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 13),
      child: Row(children: [
        Expanded(child: Text(label, style: VText.body(c, color: c.textMuted))),
        Text(value, style: VText.amount(c, color: color)),
      ]),
    );
  }

  void _showPaymentSheet(Debt debt) {
    final l = context.l10n;
    _paymentController.clear();
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      builder: (sheetContext) => Padding(
        padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(sheetContext).bottom + 24, left: 20, right: 20, top: 12),
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          const VSheetHandle(),
          Text(l.paymentTitle(debt.bankName), style: VText.title(c, size: 20)),
          const SizedBox(height: 18),
          if (debt.type == DebtType.creditCard) ...[
            _paymentOptionTile(
              icon: VIcons.currencyCircleDollar,
              title: l.payFullStatement,
              value: _formatDisplay(debt.amount),
              onTap: () => _processPayment(sheetContext, debt, debt.amount),
            ),
            const SizedBox(height: 10),
            _paymentOptionTile(
              icon: VIcons.percent,
              title: l.payMinimum,
              value: _formatDisplay(debt.minimumPayment),
              onTap: () => _processPayment(sheetContext, debt, debt.minimumPayment),
            ),
          ] else if (debt.type == DebtType.overdraft) ...[
            _paymentOptionTile(
              icon: VIcons.checkCircle,
              title: l.payOffOverdraft,
              value: _formatDisplay(debt.amount),
              onTap: () => _processPayment(sheetContext, debt, debt.amount),
            ),
            const SizedBox(height: 10),
            _paymentOptionTile(
              icon: VIcons.percent,
              title: l.markInterestPaid,
              value: _formatDisplay(debt.minimumPayment),
              onTap: () => _processPayment(sheetContext, debt, 0),
            ),
          ] else ...[
            _paymentOptionTile(
              icon: VIcons.currencyCircleDollar,
              title: l.payInstallment,
              value: _formatDisplay(debt.monthlyInstallment > 0 ? debt.monthlyInstallment : debt.amount),
              onTap: () => _processPayment(sheetContext, debt, debt.monthlyInstallment > 0 ? debt.monthlyInstallment : debt.amount, isInstallment: true),
            ),
          ],
          const SizedBox(height: 18),
          TextField(
            controller: _paymentController,
            keyboardType: TextInputType.number,
            inputFormatters: [GroupedAmountFormatter()],
            decoration: InputDecoration(hintText: l.otherAmount, suffixText: _m.symbol),
          ),
          const SizedBox(height: 14),
          ElevatedButton(
            onPressed: () {
              final double amt = MarketSettings.parseWhole(_paymentController.text);
              if (amt > 0) _processPayment(sheetContext, debt, amt);
            },
            child: Text(l.completePayment),
          ),
        ]),
      ),
    );
  }

  void _processPayment(BuildContext sheetContext, Debt debt, double amount, {bool isInstallment = false}) {
    HapticFeedback.lightImpact();
    setState(() {
      debt.amount -= amount;
      debt.isPaidThisMonth = true;
      if (isInstallment) debt.paidMonths += 1;

      if (debt.amount <= 0 || (debt.type == DebtType.loan && debt.paidMonths >= debt.totalMonths)) {
        if (debt.type == DebtType.loan) {
          myDebts.remove(debt);
        } else {
          debt.amount = 0;
        }
      }
    });
    _saveToDisk();
    Navigator.pop(sheetContext);
    InterstitialAds.instance.naturalBreak();
  }

  Widget _paymentOptionTile({required IconData icon, required String title, required String value, required VoidCallback onTap}) {
    return VCard(
      onTap: onTap,
      padding: const EdgeInsets.all(14),
      radius: VRadius.md,
      child: Row(children: [
        VTile.solid(icon, c.accent, size: 36),
        const SizedBox(width: 14),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(title, style: VText.caption(c)),
            const SizedBox(height: 2),
            Text(value, style: VText.amount(c, size: 16)),
          ]),
        ),
        Icon(VIcons.caretRight, color: c.textSubtle, size: 16),
      ]),
    );
  }

  // --- EKLEME --------------------------------------------------------------

  /// Banka seçimi; ardından seçili sekmenin türünde form açılır.
  void _showBankPicker() {
    final l = context.l10n;
    final List<Bank> banks = [..._banks, Bank(l.otherBank, otherBankColor, isOther: true)];
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      builder: (sheetContext) => DraggableScrollableSheet(
        expand: false,
        initialChildSize: 0.7,
        maxChildSize: 0.92,
        builder: (context, scroll) => ListView(
          controller: scroll,
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 32),
          children: [
            const VSheetHandle(),
            Text(l.selectBank, style: VText.title(c)),
            const SizedBox(height: 4),
            Text(_segLabel(l, _segment), style: VText.body(c, color: c.textMuted)),
            const SizedBox(height: 16),
            GridView.count(
              crossAxisCount: 3,
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              mainAxisSpacing: 10,
              crossAxisSpacing: 10,
              childAspectRatio: 1.0,
              children: [
                for (final bank in banks)
                  VCard(
                    padding: const EdgeInsets.all(8),
                    radius: 18,
                    onTap: () {
                      Navigator.pop(sheetContext);
                      _showAddForm(bank);
                    },
                    child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                      bank.isOther
                          ? const VTile(icon: VIcons.bank, colors: [Color(0xFF94A3B8), Color(0xFF475569)], size: 40)
                          : BankAvatar(bank.name, size: 40),
                      const SizedBox(height: 8),
                      Text(bank.name, maxLines: 1, overflow: TextOverflow.ellipsis, textAlign: TextAlign.center, style: VText.caption(c, color: c.text)),
                    ]),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  String _formTitle(AppLocalizations l, String type) {
    if (type == DebtType.creditCard) return l.newCreditCard;
    if (type == DebtType.loan) return l.newLoan;
    return debtTypeLabel(l, DebtType.overdraft);
  }

  void _showAddForm(Bank bank) {
    final l = context.l10n;
    for (final ctrl in [_amountController, _limitController, _rateController, _termController, _dayController, _paidMonthsController, _customBankNameController]) {
      ctrl.clear();
    }
    _selectedLoanKind = usLoanKinds.first;
    final String type = _segment;

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      builder: (sheetContext) => StatefulBuilder(
        builder: (context, setModalState) => Padding(
          padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom + 24, left: 20, right: 20, top: 12),
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const VSheetHandle(),
                Row(children: [
                  bank.isOther
                      ? const VTile(icon: VIcons.bank, colors: [Color(0xFF94A3B8), Color(0xFF475569)], size: 36)
                      : BankAvatar(bank.name, size: 36),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(_formTitle(l, type), style: VText.title(c, size: 19)),
                      if (!bank.isOther) Text(bank.name, style: VText.caption(c)),
                    ]),
                  ),
                ]),
                const SizedBox(height: 18),

                if (bank.isOther) ...[
                  TextField(
                    controller: _customBankNameController,
                    autofocus: true,
                    textCapitalization: TextCapitalization.words,
                    decoration: InputDecoration(hintText: l.bankNameHint),
                  ),
                  const SizedBox(height: 12),
                ],

                _buildValueCard(
                  type == DebtType.creditCard
                      ? l.currentDebtCaps
                      : type == DebtType.overdraft
                          ? l.overdraftUsedCaps
                          : l.totalAmountCaps,
                  _amountController,
                  autofocus: !bank.isOther,
                  onChanged: (_) => setModalState(() {}),
                ),
                const SizedBox(height: 16),

                if (type == DebtType.creditCard) ...[
                  _sectionTitle(l.cardDetails),
                  _input(_limitController, l.cardLimit, suffix: _m.symbol, formatter: GroupedAmountFormatter()),
                  _sectionTitle(l.dateSettings),
                  _picker(l.statementDay, l.dayNumber(_tempStatementDay), () {
                    _showDayPicker(l.statementDay, _tempStatementDay, (v) => setModalState(() => _tempStatementDay = v));
                  }),
                  _picker(l.dueDay, l.daysAfterStatement(_tempOffset), () {
                    _showDayPicker(l.daysAfterQuestion, _tempOffset, (v) => setModalState(() => _tempOffset = v), max: 25);
                  }),
                ],

                if (type == DebtType.loan) ...[
                  _sectionTitle(l.loanDetails),
                  if (_m.isUS)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 12),
                      child: Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: usLoanKinds
                            .map((k) => ChoiceChip(
                                  label: Text(loanKindLabel(l, k)),
                                  selected: _selectedLoanKind == k,
                                  onSelected: (_) => setModalState(() => _selectedLoanKind = k),
                                ))
                            .toList(),
                      ),
                    ),
                  Row(children: [
                    Expanded(child: _input(_rateController, _m.isUS ? l.aprLabel : l.monthlyRateLabel, suffix: "%", formatter: InterestRateFormatter(), onChanged: (_) => setModalState(() {}))),
                    const SizedBox(width: 12),
                    Expanded(child: _input(_termController, l.termLabel, suffix: l.monthsSuffix, onChanged: (_) => setModalState(() {}))),
                  ]),
                  _input(_paidMonthsController, l.paidInstallments, suffix: l.monthsSuffix),
                  _input(_dayController, l.installmentDayHint),
                  if (_calculateLoanInstallment() > 0) _installmentBanner(),
                ],

                if (type == DebtType.overdraft) ...[
                  _sectionTitle(_m.isTR ? l.overdraftDetailsTR : l.lineOfCreditDetails),
                  _input(_limitController, _m.isTR ? l.overdraftLimit : l.creditLineLimit, suffix: _m.symbol, formatter: GroupedAmountFormatter()),
                  Row(children: [
                    Expanded(child: _input(_rateController, _m.isUS ? l.aprLabel : l.monthlyRateLabel, suffix: "%", formatter: InterestRateFormatter())),
                    const SizedBox(width: 12),
                    Expanded(child: _input(_dayController, l.interestChargeDay)),
                  ]),
                  Text(_m.isTR ? l.overdraftTaxNote : l.lineOfCreditNote, style: VText.caption(c)),
                ],

                const SizedBox(height: 22),
                ElevatedButton(
                  onPressed: () {
                    _saveDebt(bank, type);
                    Navigator.pop(sheetContext);
                  },
                  child: Text(l.saveAccount),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _sectionTitle(String title) => Padding(
        padding: const EdgeInsets.only(left: 4, bottom: 8, top: 8),
        child: Text(title.toUpperCase(), style: VText.overline(c)),
      );

  Widget _buildValueCard(String label, TextEditingController ctrl, {bool autofocus = false, ValueChanged<String>? onChanged}) {
    return Container(
      padding: const EdgeInsets.fromLTRB(18, 14, 18, 8),
      decoration: c.inset(radius: VRadius.card),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: VText.overline(c)),
          Row(children: [
            Text(_m.symbol, style: VText.display(c, size: 30).copyWith(color: c.textSubtle)),
            const SizedBox(width: 8),
            Expanded(
              child: TextField(
                controller: ctrl,
                autofocus: autofocus,
                keyboardType: TextInputType.number,
                inputFormatters: [GroupedAmountFormatter()],
                onChanged: onChanged,
                style: VText.display(c, size: 32),
                decoration: InputDecoration(
                  hintText: "0",
                  hintStyle: VText.display(c, size: 32).copyWith(color: c.textSubtle),
                  border: InputBorder.none,
                  enabledBorder: InputBorder.none,
                  focusedBorder: InputBorder.none,
                  filled: false,
                ),
              ),
            ),
          ]),
        ],
      ),
    );
  }

  Widget _installmentBanner() {
    final l = context.l10n;
    return Container(
      margin: const EdgeInsets.only(top: 4),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: c.accentSoft,
        borderRadius: BorderRadius.circular(VRadius.md),
        border: Border.all(color: c.accent.withValues(alpha: 0.35), width: 0.5),
      ),
      child: Row(children: [
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(l.monthlyInstallmentCaps, style: VText.overline(c)),
            Text(l.calculatedAmount, style: VText.label(c, color: c.text)),
          ]),
        ),
        Text(_formatDisplay(_calculateLoanInstallment()), style: VText.amount(c, size: 20, color: c.accent)),
      ]),
    );
  }

  Widget _input(TextEditingController ctrl, String hint, {String suffix = "", TextInputFormatter? formatter, ValueChanged<String>? onChanged}) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: TextField(
        controller: ctrl,
        onChanged: onChanged,
        keyboardType: TextInputType.number,
        inputFormatters: formatter != null ? [formatter] : [FilteringTextInputFormatter.digitsOnly],
        style: VText.amount(c, weight: FontWeight.w500),
        decoration: InputDecoration(labelText: hint, suffixText: suffix, suffixStyle: VText.label(c)),
      ),
    );
  }

  Widget _picker(String label, String value, VoidCallback onTap) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: GestureDetector(
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 15),
          decoration: c.inset(),
          child: Row(children: [
            Expanded(child: Text(label, style: VText.body(c))),
            Text(value, style: VText.label(c, color: c.accent)),
            const SizedBox(width: 4),
            Icon(VIcons.caretRight, size: 14, color: c.textSubtle),
          ]),
        ),
      ),
    );
  }

  void _showDayPicker(String title, int initial, ValueChanged<int> onSelect, {int max = 31}) {
    final l = context.l10n;
    showModalBottomSheet(
      context: context,
      builder: (pickerContext) => SizedBox(
        height: 360,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
          child: Column(children: [
            const VSheetHandle(),
            Text(title, style: VText.title(c, size: 18)),
            const SizedBox(height: 12),
            Expanded(
              child: CupertinoPicker(
                scrollController: FixedExtentScrollController(initialItem: initial - 1),
                itemExtent: 44,
                onSelectedItemChanged: (i) => onSelect(i + 1),
                children: List.generate(max, (i) => Center(child: Text("${i + 1}", style: VText.amount(c, size: 20, weight: FontWeight.w400)))),
              ),
            ),
            const SizedBox(height: 16),
            SizedBox(width: double.infinity, child: ElevatedButton(onPressed: () => Navigator.pop(pickerContext), child: Text(l.done))),
          ]),
        ),
      ),
    );
  }

  void _saveDebt(Bank bank, String type) {
    final l = context.l10n;
    final String custom = _customBankNameController.text.trim();
    final String finalName = bank.isOther ? (custom.isEmpty ? l.defaultBankAccountName : custom) : bank.name;

    final double amt = MarketSettings.parseWhole(_amountController.text);
    final int payDay = (int.tryParse(_dayController.text) ?? 1).clamp(1, 31);

    final Debt newDebt;
    if (type == DebtType.creditCard) {
      final int due = _tempStatementDay + _tempOffset;
      newDebt = Debt(
        bankName: finalName,
        amount: amt,
        limit: MarketSettings.parseWhole(_limitController.text),
        monthlyInstallment: 0,
        statementDay: _tempStatementDay,
        lastPaymentOffset: _tempOffset,
        payDay: due > 31 ? due - 31 : due,
        type: DebtType.creditCard,
      );
    } else if (type == DebtType.loan) {
      newDebt = Debt(
        bankName: finalName,
        amount: amt,
        monthlyInstallment: _calculateLoanInstallment(),
        payDay: payDay,
        type: DebtType.loan,
        totalMonths: int.tryParse(_termController.text) ?? 1,
        paidMonths: int.tryParse(_paidMonthsController.text) ?? 0,
        loanKind: _m.isUS ? _selectedLoanKind : '',
      );
    } else {
      newDebt = Debt(
        bankName: finalName,
        amount: amt,
        limit: MarketSettings.parseWhole(_limitController.text),
        interestRate: MarketSettings.parseDecimal(_rateController.text),
        monthlyInstallment: 0,
        payDay: payDay,
        type: DebtType.overdraft,
      );
    }

    setState(() => myDebts.add(newDebt));
    _saveToDisk();
  }

  // --- DÜZENLEME -----------------------------------------------------------

  void _editDebt(Debt debt) {
    final l = context.l10n;
    _amountController.text = _m.plain(debt.amount.round());
    _dayController.text = debt.payDay.toString();
    _termController.text = debt.totalMonths.toString();
    _paidMonthsController.text = debt.paidMonths.toString();
    _limitController.text = debt.limit > 0 ? _m.plain(debt.limit.round()) : '';
    _rateController.text = debt.interestRate > 0 ? _rateText(debt.interestRate) : '';

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      builder: (sheetContext) => Padding(
        padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(sheetContext).bottom + 24, left: 20, right: 20, top: 12),
        child: SingleChildScrollView(
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            const VSheetHandle(),
            Row(children: [
              BankAvatar(debt.bankName, size: 36),
              const SizedBox(width: 12),
              Expanded(child: Text(l.editTitle(debt.bankName), style: VText.title(c, size: 19))),
              IconButton(
                icon: Icon(VIcons.trash, color: c.danger, size: 22),
                onPressed: () {
                  setState(() => myDebts.remove(debt));
                  _saveToDisk();
                  Navigator.pop(sheetContext);
                },
              ),
            ]),
            const SizedBox(height: 18),
            _amountField(_amountController, debt.type == DebtType.overdraft ? l.overdraftUsed : l.remainingDebt),
            if (debt.type == DebtType.creditCard) _amountField(_limitController, l.cardLimit),
            if (debt.type == DebtType.loan)
              Row(children: [
                Expanded(child: _input(_termController, l.totalTerm, suffix: l.monthsSuffix)),
                const SizedBox(width: 12),
                Expanded(child: _input(_paidMonthsController, l.paidInstallments, suffix: l.monthsSuffix)),
              ]),
            if (debt.type == DebtType.overdraft) ...[
              _amountField(_limitController, _m.isTR ? l.overdraftLimit : l.creditLineLimit),
              _input(_rateController, _m.isUS ? l.aprLabel : l.monthlyRateLabel, suffix: "%", formatter: InterestRateFormatter()),
            ],
            _input(_dayController, debt.type == DebtType.overdraft ? l.interestChargeDay : l.paymentDayHint),
            const SizedBox(height: 8),
            ElevatedButton(
              onPressed: () {
                setState(() {
                  debt.amount = MarketSettings.parseWhole(_amountController.text);
                  debt.payDay = (int.tryParse(_dayController.text) ?? 1).clamp(1, 31);
                  if (debt.type == DebtType.loan) {
                    debt.totalMonths = int.tryParse(_termController.text) ?? debt.totalMonths;
                    debt.paidMonths = int.tryParse(_paidMonthsController.text) ?? debt.paidMonths;
                  } else {
                    debt.limit = MarketSettings.parseWhole(_limitController.text);
                  }
                  if (debt.type == DebtType.overdraft) debt.interestRate = MarketSettings.parseDecimal(_rateController.text);
                });
                _saveToDisk();
                Navigator.pop(sheetContext);
              },
              child: Text(l.update),
            ),
          ]),
        ),
      ),
    );
  }

  Widget _amountField(TextEditingController ctrl, String label) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: TextField(
        controller: ctrl,
        keyboardType: TextInputType.number,
        inputFormatters: [GroupedAmountFormatter()],
        style: VText.amount(c, weight: FontWeight.w500),
        decoration: InputDecoration(labelText: label, suffixText: _m.symbol, suffixStyle: VText.label(c)),
      ),
    );
  }
}
