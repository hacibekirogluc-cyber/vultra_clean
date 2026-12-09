import 'package:flutter/material.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter/services.dart';
import 'dart:math';
import 'dart:convert';
import 'package:shared_preferences/shared_preferences.dart';

import '../l10n/labels.dart';
import '../market.dart';
import '../premium.dart';
import '../notification_service.dart';
import '../widgets/premium_gate.dart';
import '../theme/app_theme.dart';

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
  });

  /// Kredi kartı asgari ödemesi pazara göre:
  /// TR: limit 100.000 üstü ise %40, değilse %20 (BDDK kuralı).
  /// ABD: bakiyenin %2'si, en az 25$ (bakiye daha azsa bakiyenin tamamı).
  double get minimumPayment {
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
  };

  factory Debt.fromJson(Map<String, dynamic> json) => Debt(
    bankName: json['bankName'] ?? '',
    amount: (json['amount'] ?? 0.0).toDouble(),
    limit: (json['limit'] ?? 0.0).toDouble(),
    monthlyInstallment: (json['monthlyInstallment'] ?? 0.0).toDouble(),
    payDay: json['payDay'] ?? 1,
    statementDay: json['statementDay'] ?? 15,
    lastPaymentOffset: json['lastPaymentOffset'] ?? 10,
    type: json['type'] ?? DebtType.loan,
    totalMonths: json['totalMonths'] ?? 1,
    paidMonths: json['paidMonths'] ?? 0,
    isPaidThisMonth: json['isPaidThisMonth'] ?? false,
    loanKind: json['loanKind'] ?? '',
  );
}

// --- FORMATLAYICILAR ---

/// Faiz girişi: rakamlar iki ondalıkla okunur (222 -> 2,22 / 2.22).
class InterestRateFormatter extends TextInputFormatter {
  @override
  TextEditingValue formatEditUpdate(TextEditingValue oldValue, TextEditingValue newValue) {
    String numOnly = newValue.text.replaceAll(RegExp(r'[^0-9]'), '');
    if (numOnly.isEmpty) return const TextEditingValue();
    double value = double.parse(numOnly) / 100;
    String newText = value.toStringAsFixed(2);
    if (MarketSettings.instance.isTR) newText = newText.replaceAll('.', ',');
    return TextEditingValue(text: newText, selection: TextSelection.collapsed(offset: newText.length));
  }
}

/// Bankalar; marka logoları yerine baş harf ve renk gösterilir.
class _Bank {
  final String name;
  final Color color;
  final bool isOther;
  const _Bank(this.name, this.color, {this.isOther = false});

  String get initials {
    final parts = name.split(RegExp(r'\s+')).where((p) => p.isNotEmpty).toList();
    if (parts.isEmpty) return '?';
    if (parts.length == 1) return parts.first.substring(0, min(2, parts.first.length)).toUpperCase();
    return (parts[0][0] + parts[1][0]).toUpperCase();
  }
}

const Color _otherBankColor = Color(0xFF1E264D);

const List<_Bank> _turkishBanks = [
  _Bank('Akbank', Color(0xFFE30613)),
  _Bank('Garanti BBVA', Color(0xFF007A33)),
  _Bank('İş Bankası', Color(0xFF003399)),
  _Bank('Yapı Kredi', Color(0xFF5A2D81)),
  _Bank('QNB', Color(0xFF002D72)),
  _Bank('Ziraat Bankası', Color(0xFF8C0000)),
  _Bank('Enpara', Color(0xFF75237C)),
  _Bank('VakıfBank', Color(0xFFC79100)),
  _Bank('Halkbank', Color(0xFF0096D1)),
  _Bank('Denizbank', Color(0xFF004B91)),
  _Bank('TEB', Color(0xFF008136)),
];

const List<_Bank> _usBanks = [
  _Bank('Chase', Color(0xFF117ACA)),
  _Bank('Bank of America', Color(0xFFE31837)),
  _Bank('Wells Fargo', Color(0xFFD71E28)),
  _Bank('Citi', Color(0xFF056DAE)),
  _Bank('Capital One', Color(0xFF004977)),
  _Bank('American Express', Color(0xFF006FCF)),
  _Bank('Discover', Color(0xFFFF6000)),
  _Bank('U.S. Bank', Color(0xFF0C2074)),
  _Bank('PNC', Color(0xFFEF7622)),
  _Bank('Truist', Color(0xFF2E1A47)),
];

class BankaScreen extends StatefulWidget {
  const BankaScreen({super.key});
  @override
  State<BankaScreen> createState() => _BankaScreenState();
}

class _BankaScreenState extends State<BankaScreen> {
  bool _showBankSelection = false;
  List<Debt> myDebts = [];
  _Bank? _selectedBank;
  String? _selectedCategory;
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

  List<_Bank> get _banks => _m.isTR ? _turkishBanks : _usBanks;

  @override
  void initState() {
    super.initState();
    PremiumService.instance.addListener(_onPremiumChanged);
    _loadFromDisk().then((_) => _checkAndResetMonthlyPayments());
  }

  void _onPremiumChanged() {
    if (mounted) setState(() {});
  }

  /// Ücretsiz sürümde en fazla [FreeLimits.maxAccounts] hesap. Daha fazlası
  /// olan eski kullanıcıların kayıtları korunur; yalnızca yeni ekleme kapanır.
  void _startAddAccount() {
    if (!FreeLimits.canAddAccount(myDebts.length)) {
      showPremiumGate(context, context.l10n.limitAccountsReached(FreeLimits.maxAccounts));
      return;
    }
    setState(() => _showBankSelection = true);
  }

  @override
  void dispose() {
    PremiumService.instance.removeListener(_onPremiumChanged);
    for (final c in [_amountController, _limitController, _rateController, _termController, _dayController, _customBankNameController, _paymentController, _paidMonthsController]) {
      c.dispose();
    }
    super.dispose();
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

  Color _getBankColor(String name) {
    for (final b in [..._turkishBanks, ..._usBanks]) {
      if (name.contains(b.name)) return b.color;
    }
    return _otherBankColor;
  }

  Widget _bankAvatar(String name, {double size = 48}) {
    final color = _getBankColor(name);
    return Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(VRadius.sm)),
      child: Text(
        _Bank(name, color).initials,
        style: TextStyle(color: Colors.white, fontWeight: FontWeight.w600, fontSize: size * 0.34, letterSpacing: -0.2),
      ),
    );
  }

  Future<void> _checkAndResetMonthlyPayments() async {
    final prefs = await SharedPreferences.getInstance();
    int currentMonth = DateTime.now().month;
    int currentYear = DateTime.now().year;
    int lastUpdateMonth = prefs.getInt('last_update_month') ?? currentMonth;
    int lastUpdateYear = prefs.getInt('last_update_year') ?? currentYear;

    if (currentMonth != lastUpdateMonth || currentYear != lastUpdateYear) {
      if (!mounted) return;
      setState(() {
        for (var debt in myDebts) {
          debt.isPaidThisMonth = false;
        }
      });
      await prefs.setInt('last_update_month', currentMonth);
      await prefs.setInt('last_update_year', currentYear);
      _saveToDisk();
    }
  }

  Future<void> _loadFromDisk() async {
    final prefs = await SharedPreferences.getInstance();
    String? savedData = prefs.getString('saved_debts');
    if (savedData != null && mounted) {
      final List<dynamic> decoded = jsonDecode(savedData);
      setState(() {
        myDebts = decoded.map((d) => Debt.fromJson(d)).toList();
      });
    }
  }

  Future<void> _saveToDisk() async {
    final prefs = await SharedPreferences.getInstance();
    String encodedData = jsonEncode(myDebts.map((d) => d.toJson()).toList());
    await prefs.setString('saved_debts', encodedData);
    NotificationService.syncPaymentReminders();
  }

  String _formatDisplay(double val) => _m.moneyWhole(val < 0 ? 0 : val);

  String _debtTitle(Debt d) {
    final l = context.l10n;
    if (d.type == DebtType.loan && d.loanKind.isNotEmpty) return '${d.bankName} · ${loanKindLabel(l, d.loanKind)}';
    return d.bankName;
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: _showBankSelection
          ? _buildBankSelection()
          : (myDebts.isEmpty ? _buildEmptyState() : _buildAccountsDashboard()),
      ),
    );
  }

  Widget _buildEmptyState() {
    final l = context.l10n;
    return Padding(
      padding: const EdgeInsets.all(24.0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(l.banksTitle, style: VText.display(c, size: 30)),
          const Spacer(),
          Center(
            child: Column(
              children: [
                SizedBox(
                  height: 200, width: double.infinity,
                  child: Stack(
                    alignment: Alignment.center,
                    children: [
                      Container(width: 180, height: 180, decoration: BoxDecoration(shape: BoxShape.circle, color: c.accentSoft)),
                      _creativeCard(c.isDark ? c.raised : c.text, -15, 0),
                      _creativeCard(c.accent, 15, 20),
                      const Icon(CupertinoIcons.shield_fill, size: 44, color: Colors.white),
                    ],
                  ),
                ),
                const SizedBox(height: 40),
                Text(l.banksEmptyTitle, style: VText.title(c)),
                const SizedBox(height: 12),
                Text(l.banksEmptyBody, textAlign: TextAlign.center, style: VText.body(c, color: c.textMuted)),
                const SizedBox(height: 35),
                _buildActionButton(l.addBankAccount, _startAddAccount),
              ],
            ),
          ),
          const Spacer(),
        ],
      ),
    );
  }

  Widget _buildAccountsDashboard() {
    final l = context.l10n;
    Map<String, List<Debt>> groupedByBank = {};
    for (var debt in myDebts) {
      groupedByBank.putIfAbsent(debt.bankName, () => []).add(debt);
    }

    return SingleChildScrollView(
      physics: const BouncingScrollPhysics(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 20, 20, 10),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text("VULTRA FINANCE", style: VText.overline(c)),
                    const SizedBox(height: 4),
                    Text(l.myAccounts, style: VText.display(c, size: 30)),
                  ],
                ),
                IconButton.filled(
                  onPressed: _startAddAccount,
                  icon: const Icon(Icons.add_rounded),
                ),
              ],
            ),
          ),
          _buildBankWalletSlider(groupedByBank),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20),
            child: Column(
              children: [
                _buildTypeGroup(DebtType.creditCard, l.groupCreditCards, CupertinoIcons.creditcard_fill),
                _buildTypeGroup(DebtType.loan, l.groupLoans, CupertinoIcons.money_dollar_circle_fill),
                _buildTypeGroup(DebtType.overdraft, _m.isTR ? l.groupOverdraftsTR : l.groupLinesOfCredit, CupertinoIcons.arrow_right_circle_fill),
              ],
            ),
          ),
          const SizedBox(height: 100),
        ],
      ),
    );
  }

  Widget _buildBankWalletSlider(Map<String, List<Debt>> groupedByBank) {
    final l = context.l10n;
    var bankNames = groupedByBank.keys.toList();
    return SizedBox(
      height: 220,
      child: ListView.builder(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
        itemCount: bankNames.length,
        itemBuilder: (context, index) {
          String bName = bankNames[index];
          List<Debt> bankDebts = groupedByBank[bName]!;
          double totalBankDebt = bankDebts.fold(0, (sum, d) => sum + d.amount);
          Color bankColor = _getBankColor(bName);

          Debt? cc = bankDebts.where((d) => d.type == DebtType.creditCard).firstOrNull;
          Debt? loan = bankDebts.where((d) => d.type == DebtType.loan).firstOrNull;

          return GestureDetector(
            onTap: () { if (cc != null) _showCardDetails(cc); },
            child: Container(
              width: MediaQuery.of(context).size.width * 0.8,
              margin: const EdgeInsets.only(right: 12),
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  colors: [bankColor, Color.lerp(bankColor, Colors.black, 0.35)!],
                  begin: Alignment.topLeft, end: Alignment.bottomRight,
                ),
                borderRadius: BorderRadius.circular(VRadius.sheet),
                border: Border.all(color: Colors.white.withValues(alpha: 0.12)),
                boxShadow: c.shadow,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
                    Flexible(child: Text(bName, overflow: TextOverflow.ellipsis, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w600, fontSize: 16))),
                    const Icon(Icons.contactless_rounded, color: Colors.white70, size: 22),
                  ]),
                  Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(l.totalDebtCaps, style: TextStyle(color: Colors.white.withValues(alpha: 0.7), fontSize: 11, fontWeight: FontWeight.w500, letterSpacing: 0.6)),
                    const SizedBox(height: 2),
                    Text(_formatDisplay(totalBankDebt), style: VText.display(c, size: 30).copyWith(color: Colors.white)),
                    if (loan != null) Text(l.loanAmountLine(_formatDisplay(loan.amount)), style: const TextStyle(color: Colors.white70, fontSize: 12)),
                  ]),
                  if (cc != null) ...[
                    Column(
                      children: [
                        Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
                          Text(l.limitLine(_formatDisplay(cc.limit)), style: const TextStyle(color: Colors.white70, fontSize: 12)),
                          Text(l.availableLine(_formatDisplay(cc.limit - cc.amount)), style: const TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.w600)),
                        ]),
                        const SizedBox(height: 4),
                        ClipRRect(
                          borderRadius: BorderRadius.circular(2),
                          child: LinearProgressIndicator(
                            value: cc.limit > 0 ? ((cc.limit - cc.amount) / cc.limit).clamp(0.0, 1.0) : 0,
                            backgroundColor: Colors.white24,
                            color: Colors.white,
                            minHeight: 4,
                          ),
                        )
                      ],
                    )
                  ]
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  void _showCardDetails(Debt cc) {
    final l = context.l10n;
    showModalBottomSheet(
      context: context,
      builder: (sheetContext) => Container(
        padding: const EdgeInsets.fromLTRB(24, 12, 24, 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const VSheetHandle(),
            Text(l.detailsTitle(cc.bankName), style: VText.title(c, size: 18)),
            const SizedBox(height: 12),
            const Divider(),
            _infoRow(l.totalLimit, _formatDisplay(cc.limit)),
            _infoRow(l.currentDebt, _formatDisplay(cc.amount), color: c.danger),
            _infoRow(l.availableLimit, _formatDisplay(cc.limit - cc.amount), color: c.success),
            _infoRow(l.statementDay, "${cc.statementDay}"),
            _infoRow(l.dueDay, l.dayOfMonth(cc.payDay)),
            const SizedBox(height: 20),
            _buildActionButton(l.makePayment, () { Navigator.pop(sheetContext); _showPaymentSheet(cc); }),
          ],
        ),
      ),
    );
  }

  Widget _infoRow(String label, String value, {Color? color}) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
        Text(label, style: VText.body(c, color: c.textMuted)),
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
      builder: (sheetContext) => StatefulBuilder(builder: (context, setModalState) => Padding(
        padding: EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom, left: 24, right: 24, top: 12),
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
          const VSheetHandle(),
          Text(l.paymentTitle(debt.bankName), style: VText.title(c, size: 18)),
          const SizedBox(height: 24),
          if (debt.type == DebtType.creditCard) ...[
            _paymentOptionTile(
              icon: CupertinoIcons.money_dollar_circle,
              title: l.payFullStatement,
              value: _formatDisplay(debt.amount),
              onTap: () => _processPayment(sheetContext, debt, debt.amount),
            ),
            const SizedBox(height: 12),
            _paymentOptionTile(
              icon: CupertinoIcons.percent,
              title: l.payMinimum,
              value: _formatDisplay(debt.minimumPayment),
              onTap: () => _processPayment(sheetContext, debt, debt.minimumPayment),
            ),
          ] else ...[
            _paymentOptionTile(
              icon: CupertinoIcons.money_dollar_circle,
              title: l.payInstallment,
              value: _formatDisplay(debt.monthlyInstallment > 0 ? debt.monthlyInstallment : debt.amount),
              onTap: () => _processPayment(sheetContext, debt, debt.monthlyInstallment > 0 ? debt.monthlyInstallment : debt.amount, isInstallment: true),
            ),
          ],
          const SizedBox(height: 20),
          _buildClassicField(_paymentController, l.otherAmount, _m.symbol, (v) {}, isAmount: true),
          _buildActionButton(l.completePayment, () {
            final double amt = MarketSettings.parseWhole(_paymentController.text);
            if (amt > 0) _processPayment(sheetContext, debt, amt);
          }),
          const SizedBox(height: 32),
        ]),
      )),
    );
  }

  void _processPayment(BuildContext sheetContext, Debt debt, double amount, {bool isInstallment = false}) {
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
  }

  // --- EKLEME FORMU ---
  void _showAppleStyleForm(String title) {
    final l = context.l10n;
    _amountController.clear();
    _limitController.clear();
    _rateController.clear();
    _termController.clear();
    _dayController.clear();
    _paidMonthsController.clear();
    _customBankNameController.clear();
    _selectedLoanKind = usLoanKinds.first;

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      builder: (sheetContext) => StatefulBuilder(builder: (context, setModalState) => Container(
        padding: EdgeInsets.only(
          bottom: MediaQuery.of(context).viewInsets.bottom,
          left: 20, right: 20, top: 12
        ),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const VSheetHandle(),

              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Flexible(child: Text(title, style: VText.title(c))),
                  IconButton(onPressed: () => Navigator.pop(sheetContext), icon: Icon(Icons.close_rounded, color: c.textSubtle))
                ],
              ),
              const SizedBox(height: 12),

              if (_selectedBank?.isOther == true)
                _buildTextInput(_customBankNameController, l.bankNameHint),

              _buildValueCard(
                _selectedCategory == DebtType.creditCard ? l.currentDebtCaps : l.totalAmountCaps,
                _amountController,
                (v) => setModalState(() {}),
              ),

              const SizedBox(height: 20),

              if (_selectedCategory == DebtType.creditCard) ...[
                _buildSectionTitle(l.cardDetails),
                _buildModernInput(_limitController, l.cardLimit, suffix: _m.symbol, formatter: GroupedAmountFormatter()),
                const SizedBox(height: 12),
                _buildSectionTitle(l.dateSettings),
                _buildModernPicker(l.statementDay, l.dayNumber(_tempStatementDay), () {
                  _showPremiumDatePicker(context, l.statementDay, _tempStatementDay, (val) => setModalState(() => _tempStatementDay = val));
                }),
                _buildModernPicker(l.dueDay, l.daysAfterStatement(_tempOffset), () {
                  _showPremiumDatePicker(context, l.daysAfterQuestion, _tempOffset, (val) => setModalState(() => _tempOffset = val), max: 25);
                }),
              ],

              if (_selectedCategory == DebtType.loan) ...[
                _buildSectionTitle(l.loanDetails),
                if (_m.isUS)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 12),
                    child: Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: usLoanKinds.map((k) => ChoiceChip(
                        label: Text(loanKindLabel(l, k)),
                        selected: _selectedLoanKind == k,
                        onSelected: (_) => setModalState(() => _selectedLoanKind = k),
                      )).toList(),
                    ),
                  ),
                Row(
                  children: [
                    Expanded(child: _buildModernInput(_rateController, _m.isUS ? l.aprLabel : l.monthlyRateLabel, suffix: "%", formatter: InterestRateFormatter(), onChanged: (v) => setModalState(() {}))),
                    const SizedBox(width: 12),
                    Expanded(child: _buildModernInput(_termController, l.termLabel, suffix: l.monthsSuffix, onChanged: (v) => setModalState(() {}))),
                  ],
                ),
                _buildModernInput(_paidMonthsController, l.paidInstallments, suffix: l.monthsSuffix),
                _buildModernInput(_dayController, l.installmentDayHint),

                if (_calculateLoanInstallment() > 0)
                  _buildInstallmentBanner(),
              ],

              if (_selectedCategory == DebtType.overdraft) ...[
                _buildSectionTitle(_m.isTR ? l.overdraftDetailsTR : l.lineOfCreditDetails),
                _buildModernInput(_dayController, l.paymentDayHint),
              ],

              const SizedBox(height: 24),
              _buildActionButton(l.saveAccount, () {
                _saveDebt();
                Navigator.pop(sheetContext);
              }),
              const SizedBox(height: 30),
            ],
          ),
        ),
      )),
    );
  }

  Widget _buildSectionTitle(String title) {
    return Padding(
      padding: const EdgeInsets.only(left: 4, bottom: 8, top: 8),
      child: Align(
        alignment: Alignment.centerLeft,
        child: Text(title.toUpperCase(), style: VText.overline(c)),
      ),
    );
  }

  Widget _buildValueCard(String label, TextEditingController ctrl, ValueChanged<String> onChanged) {
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 6),
      decoration: c.inset(radius: VRadius.card),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: VText.overline(c)),
          Row(
            children: [
              Text(_m.symbol, style: VText.display(c, size: 30).copyWith(color: c.textSubtle)),
              const SizedBox(width: 8),
              Expanded(
                child: TextField(
                  controller: ctrl,
                  autofocus: _selectedBank?.isOther != true,
                  keyboardType: TextInputType.number,
                  inputFormatters: [GroupedAmountFormatter()],
                  onChanged: onChanged,
                  style: VText.display(c, size: 32),
                  decoration: InputDecoration(
                    hintText: "0", hintStyle: VText.display(c, size: 32).copyWith(color: c.textSubtle),
                    border: InputBorder.none, enabledBorder: InputBorder.none, focusedBorder: InputBorder.none, filled: false,
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildInstallmentBanner() {
    final l = context.l10n;
    return Container(
      margin: const EdgeInsets.only(top: 12),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(color: c.accentSoft, borderRadius: BorderRadius.circular(VRadius.md), border: Border.all(color: c.accent.withValues(alpha: 0.35))),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(l.monthlyInstallmentCaps, style: VText.overline(c)),
            Text(l.calculatedAmount, style: VText.label(c, color: c.text)),
          ]),
          Text(_formatDisplay(_calculateLoanInstallment()), style: VText.amount(c, size: 20, color: c.accent)),
        ],
      ),
    );
  }

  Widget _buildTextInput(TextEditingController ctrl, String hint) {
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      child: TextField(
        controller: ctrl,
        autofocus: true,
        textCapitalization: TextCapitalization.words,
        decoration: InputDecoration(hintText: hint),
      ),
    );
  }

  Widget _buildModernInput(TextEditingController ctrl, String hint, {String suffix = "", TextInputFormatter? formatter, ValueChanged<String>? onChanged}) {
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      child: TextField(
        controller: ctrl,
        onChanged: onChanged,
        keyboardType: TextInputType.number,
        inputFormatters: formatter != null ? [formatter] : [FilteringTextInputFormatter.digitsOnly],
        style: VText.amount(c, weight: FontWeight.w500),
        decoration: InputDecoration(
          hintText: hint,
          suffixText: suffix,
          suffixStyle: VText.label(c),
        ),
      ),
    );
  }

  Widget _buildModernPicker(String label, String value, VoidCallback onTap) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(VRadius.sm),
      child: Ink(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
        decoration: c.inset(),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(label, style: VText.body(c)),
            Row(
              children: [
                Text(value, style: VText.label(c, color: c.accent)),
                Icon(Icons.chevron_right_rounded, size: 18, color: c.textSubtle),
              ],
            ),
          ],
        ),
      ),
      ),
    );
  }

  void _showPremiumDatePicker(BuildContext context, String title, int initial, ValueChanged<int> onSelect, {int max = 31}) {
    final l = context.l10n;
    showModalBottomSheet(
      context: context,
      builder: (pickerContext) => Container(
        height: 360,
        padding: const EdgeInsets.fromLTRB(24, 12, 24, 24),
        child: Column(
          children: [
            const VSheetHandle(),
            Text(title, style: VText.title(c, size: 18)),
            const SizedBox(height: 12),
            Expanded(
              child: CupertinoPicker(
                scrollController: FixedExtentScrollController(initialItem: initial - 1),
                itemExtent: 45,
                onSelectedItemChanged: (i) => onSelect(i + 1),
                children: List.generate(max, (i) => Center(child: Text("${i + 1}", style: VText.amount(c, size: 20, weight: FontWeight.w400)))),
              ),
            ),
            const SizedBox(height: 20),
            _buildActionButton(l.done, () => Navigator.pop(pickerContext)),
          ],
        ),
      ),
    );
  }

  // --- KAYDETME MANTIĞI ---
  void _saveDebt() {
    final l = context.l10n;
    final _Bank bank = _selectedBank!;
    final String custom = _customBankNameController.text.trim();
    final String finalName = bank.isOther ? (custom.isEmpty ? l.defaultBankAccountName : custom) : bank.name;

    final double amt = MarketSettings.parseWhole(_amountController.text);
    final int payDay = (int.tryParse(_dayController.text) ?? 1).clamp(1, 31);

    Debt newDebt;

    if (_selectedCategory == DebtType.creditCard) {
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
    } else if (_selectedCategory == DebtType.loan) {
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
        monthlyInstallment: 0,
        payDay: payDay,
        type: DebtType.overdraft,
      );
    }

    setState(() { myDebts.add(newDebt); _showBankSelection = false; });
    _saveToDisk();
  }

  Widget _buildBankSelection() {
    final l = context.l10n;
    final List<_Bank> banks = [..._banks, _Bank(l.otherBank, _otherBankColor, isOther: true)];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(8, 12, 20, 16),
          child: Row(
            children: [
              IconButton(onPressed: () => setState(() => _showBankSelection = false), icon: const Icon(Icons.arrow_back_ios_new_rounded, size: 20)),
              Text(l.selectBank, style: VText.title(c, size: 24)),
            ],
          ),
        ),
        Expanded(
          child: GridView.builder(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 110),
            gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(crossAxisCount: 2, childAspectRatio: 1.5, crossAxisSpacing: 10, mainAxisSpacing: 10),
            itemCount: banks.length,
            itemBuilder: (context, index) {
              final bank = banks[index];
              return VCard(
                padding: EdgeInsets.zero,
                onTap: () {
                  setState(() { _selectedBank = bank; });
                  _showCategorySelection();
                },
                child: SizedBox.expand(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      bank.isOther
                        ? VIconBox(Icons.account_balance_rounded, color: c.textMuted, size: 40)
                        : _bankAvatar(bank.name, size: 40),
                      const SizedBox(height: 10),
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 8),
                        child: Text(bank.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: VText.body(c, weight: FontWeight.w500)),
                      ),
                    ],
                  ),
                ),
              );
            },
          ),
        ),
      ],
    );
  }

  void _showCategorySelection() {
    final l = context.l10n;
    void pick(BuildContext sheetContext, String type, String title) {
      Navigator.pop(sheetContext);
      setState(() => _selectedCategory = type);
      _showAppleStyleForm(title);
    }
    showCupertinoModalPopup(
      context: context,
      builder: (sheetContext) => CupertinoActionSheet(
        title: Text(l.accountType),
        actions: [
          CupertinoActionSheetAction(onPressed: () => pick(sheetContext, DebtType.creditCard, l.newCreditCard), child: Text(l.debtCreditCard)),
          CupertinoActionSheetAction(onPressed: () => pick(sheetContext, DebtType.loan, l.newLoan), child: Text(l.debtLoan)),
          CupertinoActionSheetAction(
            onPressed: () => pick(sheetContext, DebtType.overdraft, debtTypeLabel(l, DebtType.overdraft)),
            child: Text(debtTypeLabel(l, DebtType.overdraft)),
          ),
        ],
        cancelButton: CupertinoActionSheetAction(onPressed: () => Navigator.pop(sheetContext), child: Text(l.cancel)),
      ),
    );
  }

  Widget _buildTypeGroup(String type, String title, IconData icon) {
    final l = context.l10n;
    final filtered = myDebts.where((d) => d.type == type).toList();
    if (filtered.isEmpty) return const SizedBox.shrink();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SizedBox(height: 20),
        Row(children: [Icon(icon, size: 13, color: c.textSubtle), const SizedBox(width: 6), Text(title.toUpperCase(), style: VText.overline(c))]),
        const SizedBox(height: 8),
        VCard(
          padding: EdgeInsets.zero,
          child: ListView.separated(
            padding: EdgeInsets.zero,
            shrinkWrap: true, physics: const NeverScrollableScrollPhysics(), itemCount: filtered.length,
            separatorBuilder: (context, index) => Divider(height: 1, indent: 72, color: c.border),
            itemBuilder: (context, index) {
              final debt = filtered[index];
              return Dismissible(
                key: ObjectKey(debt),
                direction: DismissDirection.endToStart,
                background: Container(alignment: Alignment.centerRight, padding: const EdgeInsets.only(right: 20), color: c.danger, child: const Icon(CupertinoIcons.trash, color: Colors.white)),
                onDismissed: (direction) {
                  setState(() => myDebts.remove(debt));
                  _saveToDisk();
                },
                child: ListTile(
                  onTap: () => _editDebt(debt),
                  leading: _bankAvatar(debt.bankName, size: 40),
                  title: Text(_debtTitle(debt), maxLines: 1, overflow: TextOverflow.ellipsis),
                  subtitle: Text(l.paymentDayLine(debt.payDay)),
                  trailing: Column(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.end, children: [
                    Text(_formatDisplay(debt.amount), style: VText.amount(c, size: 14)),
                    const SizedBox(height: 4),
                    GestureDetector(onTap: () => _showPaymentSheet(debt), child: Text(debt.isPaidThisMonth ? l.paidCaps : l.payArrow, style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: debt.isPaidThisMonth ? c.success : c.accent))),
                  ]),
                ),
              );
            },
          ),
        ),
      ],
    );
  }

  void _editDebt(Debt debt) {
    final l = context.l10n;
    _amountController.text = _m.plain(debt.amount.round());
    _dayController.text = debt.payDay.toString();
    _termController.text = debt.totalMonths.toString();
    _paidMonthsController.text = debt.paidMonths.toString();

    showModalBottomSheet(
      context: context, isScrollControlled: true,
      builder: (sheetContext) => StatefulBuilder(builder: (context, setModalState) => Padding(
        padding: EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom, left: 24, right: 24, top: 12),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          const VSheetHandle(),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Flexible(child: Text(l.editTitle(debt.bankName), style: VText.title(c, size: 18))),
              IconButton(icon: Icon(CupertinoIcons.trash, color: c.danger, size: 20), onPressed: () {
                setState(() { myDebts.remove(debt); });
                _saveToDisk();
                Navigator.pop(sheetContext);
              }),
            ],
          ),
          const SizedBox(height: 24),
          _buildClassicField(_amountController, l.remainingDebt, _m.symbol, (v) => setModalState(() {}), isAmount: true),
          if (debt.type == DebtType.loan) ...[
            _buildClassicField(_termController, l.totalTerm, l.monthsSuffix, (v) => setModalState(() {})),
            _buildClassicField(_paidMonthsController, l.paidInstallments, l.monthsSuffix, (v) => setModalState(() {})),
          ],
          _buildClassicField(_dayController, l.paymentDayHint, "", (v) {}),
          _buildActionButton(l.update, () {
            setState(() {
              debt.amount = MarketSettings.parseWhole(_amountController.text);
              debt.payDay = (int.tryParse(_dayController.text) ?? 1).clamp(1, 31);
              debt.totalMonths = int.tryParse(_termController.text) ?? debt.totalMonths;
              debt.paidMonths = int.tryParse(_paidMonthsController.text) ?? debt.paidMonths;
            });
            _saveToDisk();
            Navigator.pop(sheetContext);
          }),
          const SizedBox(height: 32),
        ]),
      )),
    );
  }

  Widget _creativeCard(Color color, double rotate, double xOffset) {
    return Transform.translate(
      offset: Offset(xOffset, 0),
      child: Transform.rotate(
        angle: rotate * pi / 180,
        child: Container(
          width: 140, height: 90,
          decoration: BoxDecoration(
            color: color,
            borderRadius: BorderRadius.circular(VRadius.card),
            border: Border.all(color: Colors.white.withValues(alpha: 0.12)),
            boxShadow: c.shadow,
          ),
        ),
      ),
    );
  }

  Widget _buildClassicField(TextEditingController ctrl, String label, String suffix, ValueChanged<String> onChanged, {bool isAmount = false}) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: VText.label(c)),
        const SizedBox(height: 6),
        TextField(
          controller: ctrl,
          onChanged: onChanged,
          keyboardType: TextInputType.number,
          inputFormatters: isAmount ? [GroupedAmountFormatter()] : [FilteringTextInputFormatter.digitsOnly],
          style: VText.amount(c, weight: FontWeight.w500),
          decoration: InputDecoration(suffixText: suffix, suffixStyle: VText.label(c)),
        ),
        const SizedBox(height: 16),
      ],
    );
  }

  Widget _buildActionButton(String text, VoidCallback onTap) {
    return SizedBox(
      width: double.infinity,
      height: 50,
      child: ElevatedButton(
        onPressed: onTap,
        child: Text(text),
      ),
    );
  }

  Widget _paymentOptionTile({required IconData icon, required String title, required String value, required VoidCallback onTap}) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(VRadius.md),
      child: Ink(
        padding: const EdgeInsets.all(14),
        decoration: c.inset(radius: VRadius.md),
        child: Row(children: [
          VIconBox(icon, color: c.accent, size: 36),
          const SizedBox(width: 14),
          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text(title, style: VText.caption(c)), const SizedBox(height: 2), Text(value, style: VText.amount(c, size: 16))])),
          Icon(Icons.chevron_right_rounded, color: c.textSubtle)
        ]),
      ),
    );
  }
}
