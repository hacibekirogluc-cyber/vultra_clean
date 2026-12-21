import 'dart:math';

import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';

import '../banks.dart';
import '../debt.dart';
import '../finance.dart';
import '../l10n/labels.dart';
import '../market.dart';
import '../premium.dart';
import '../theme/app_theme.dart';
import '../theme/vultra.dart';
import '../statement/statement_reader.dart';
import '../widgets/statement_sheet.dart';
import '../widgets/bank_card.dart';
import '../widgets/bank_wallet.dart';
import '../widgets/debt_detail.dart';
import '../widgets/premium_gate.dart';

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

/// Banka bazında borç cüzdanı.
class BankaScreen extends StatefulWidget {
  const BankaScreen({super.key});

  /// Başka ekrandan "Bilgileri düzenle": bu kimlikteki hesabın formu açılır.
  static final ValueNotifier<String?> segmentRequest = ValueNotifier(null);
  static final ValueNotifier<String?> editRequest = ValueNotifier(null);

  @override
  State<BankaScreen> createState() => _BankaScreenState();
}

class _BankaScreenState extends State<BankaScreen> {
  List<Debt> myDebts = [];
  String _segment = DebtType.creditCard;
  String? _bankKey;
  String? _requestedType;
  static const _types = [DebtType.creditCard, DebtType.overdraft, DebtType.loan];

  void _focusRequested() {
    final type = _requestedType;
    if (type == null || myDebts.isEmpty) return;
    final match = myDebts.where((d) => d.type == type);
    if (match.isNotEmpty) _bankKey = WalletBank.keyOf(match.first.bankName);
    _requestedType = null;
  }
  String _selectedLoanKind = usLoanKinds.first;

  final TextEditingController _amountController = TextEditingController();
  final _target = TextEditingController();
  Widget _targetField() => _input(_target,
      Localizations.localeOf(context).languageCode == 'tr' ? 'Bu ay ödeme hedefi (isteğe bağlı)' : 'Payment target this month (optional)',
      suffix: _m.symbol, formatter: GroupedAmountFormatter());
  double? get _targetValue {
    final value = MarketSettings.parseWhole(_target.text);
    return value > 0 ? value : null;
  }

  void _openSegment() {
    final request = BankaScreen.segmentRequest.value;
    if (request == null || !mounted) return;
    BankaScreen.segmentRequest.value = null;
    setState(() {
      _requestedType = request;
      _focusRequested();
    });
  }

  final TextEditingController _limitController = TextEditingController();
  final TextEditingController _rateController = TextEditingController();
  final TextEditingController _termController = TextEditingController();
  final TextEditingController _dayController = TextEditingController();
  final TextEditingController _customBankNameController = TextEditingController();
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
    BankaScreen.segmentRequest.addListener(_openSegment);
    _openSegment();
    BankaScreen.editRequest.addListener(_openEditRequest);
    _loadFromDisk().then((_) => _openEditRequest());
  }

  void _openEditRequest() {
    final String? id = BankaScreen.editRequest.value;
    final int i = myDebts.indexWhere((d) => d.id == id);
    if (id == null || i < 0 || !mounted) return;
    BankaScreen.editRequest.value = null;
    setState(() => _bankKey = WalletBank.keyOf(myDebts[i].bankName));
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final latest = myDebts.indexWhere((d) => d.id == id);
      if (mounted && latest >= 0) _editDebt(myDebts[latest]);
    });
  }

  @override
  void dispose() {
    _target.dispose();
    BankaScreen.segmentRequest.removeListener(_openSegment);
    BankaScreen.editRequest.removeListener(_openEditRequest);
    PremiumService.instance.removeListener(_onPremiumChanged);
    Finance.debtsRevision.removeListener(_loadFromDisk);
    for (final ctrl in [_amountController, _limitController, _rateController, _termController, _dayController, _customBankNameController, _paidMonthsController]) {
      ctrl.dispose();
    }
    super.dispose();
  }

  void _onPremiumChanged() {
    if (mounted) setState(() {});
  }

  Future<void> _loadFromDisk() async {
    final debts = await DebtStore.load();
    if (mounted) setState(() {
      myDebts = debts;
      if (!debts.any((d) => WalletBank.keyOf(d.bankName) == _bankKey)) _bankKey = null;
      _focusRequested();
    });
  }

  Future<void> _saveToDisk() => DebtStore.save(myDebts);

  /// Ücretsiz sürümde en fazla [FreeLimits.maxAccounts] hesap. Daha fazlası
  /// olan eski kullanıcıların kayıtları korunur; yalnızca yeni ekleme kapanır.
  Future<void> _startAddAccount([WalletBank? bank]) async {
    if (!FreeLimits.canAddAccount(myDebts.length)) {
      showPremiumGate(context, context.l10n.limitAccountsReached(FreeLimits.maxAccounts));
      return;
    }
    final l = context.l10n;
    final type = await showModalBottomSheet<String>(
      context: context,
      builder: (sheet) => SafeArea(child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 20),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          const VSheetHandle(),
          Text(bank?.name ?? l.addAction, style: VText.title(c)),
          const SizedBox(height: 16),
          VGroup(children: [
            for (final t in _types)
              VLedgerRow(key: ValueKey('add-$t'), leading: _tile(t), title: debtTypeLabel(l, t),
                  trailing: Icon(VIconsLine.caretRight, color: c.textMuted, size: 16),
                  onTap: () => Navigator.pop(sheet, t)),
          ]),
        ]),
      )),
    );
    if (type == null || !mounted) return;
    _segment = type;
    if (bank == null) {
      _showBankPicker();
    } else {
      _showAddForm(Bank(bank.name, bankColor(bank.name)));
    }
  }

  /// Aylık taksit (anüite). TR'de girilen oran aylık faizdir; ABD'de yıllık
  /// APR girilir ve aylık oran APR / 12 olarak alınır.
  double _calculateLoanInstallment() {
    final double principal = MarketSettings.parseWhole(_amountController.text);
    final double entered = MarketSettings.parseDecimal(_rateController.text) / 100;
    final double monthlyRate = _m.isUS ? entered / 12 : entered;
    final int n = int.tryParse(_termController.text) ?? 0;
    return Finance.installmentFor(principal, monthlyRate, n);
  }

  String _formatDisplay(double val) => _m.moneyWhole(val < 0 ? 0 : val);

  String _rateText(double r) => NumberFormat.decimalPatternDigits(locale: _m.numberLocale, decimalDigits: 2).format(r);

  String _segLabel(AppLocalizations l, String type) {
    if (type == DebtType.creditCard) return l.debtsSegCards;
    if (type == DebtType.loan) return l.debtsSegLoans;
    return _m.isTR ? l.debtsSegOverdraftTR : l.debtsSegLineOfCredit;
  }

  void _select(WalletBank bank) {
    HapticFeedback.selectionClick();
    setState(() => _bankKey = bank.key);
  }

  Future<void> _browse(List<WalletBank> banks) async {
    final choice = await showModalBottomSheet<WalletBank>(
      context: context, isScrollControlled: true,
      builder: (sheet) => SafeArea(child: ConstrainedBox(
        constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(sheet).height * .75),
        child: ListView(shrinkWrap: true, padding: const EdgeInsets.fromLTRB(16, 12, 16, 24), children: [
          const VSheetHandle(),
          Text(context.l10n.selectBank, style: VText.title(c)),
          const SizedBox(height: 16),
          VGroup(children: [
            for (final bank in banks)
              VLedgerRow(key: ValueKey('pick-${bank.key}'), leading: BankAvatar(bank.name),
                  title: bank.name, amount: _m.money(bank.total),
                  onTap: () => Navigator.pop(sheet, bank)),
          ]),
        ]),
      )),
    );
    if (choice != null && mounted) _select(choice);
  }

  Widget _tile(String type) => LedgerIcon(_segIcon(type), purple: type == DebtType.creditCard, mint: type == DebtType.loan);

  Widget _product(Debt debt, int number, int count) {
    final l = context.l10n;
    final name = debt.isLoan && debt.loanKind.isNotEmpty ? loanKindLabel(l, debt.loanKind) : debtTypeLabel(l, debt.type);
    final suffix = debt.isCard && debt.last4 != null ? '  •• ${debt.last4}' : count > 1 ? '  ·  $number' : '';
    final now = DateTime.now();
    final date = debt.nextDue(now);
    final overdue = date.isBefore(DateUtils.dateOnly(now));
    final subtitle = debt.isDueThisMonth(now)
        ? "${DateFormat('d MMM', context.dateLocale).format(date)} · ${ledgerMoney(debt.due)}${overdue ? (context.dateLocale == 'tr' ? ' · Gecikti' : ' · Overdue') : ''}"
        : debt.amount > 0 || debt.isPaidThisMonth ? dueLine(context, debt) : null;
    final narrow = MediaQuery.sizeOf(context).width < 360 || MediaQuery.textScalerOf(context).scale(16) > 18;
    return GestureDetector(
      key: ValueKey('wallet-product-${debt.id}'),
      onLongPress: () => _editDebt(debt),
      child: narrow ? InkWell(
        onTap: () => openDebtDetail(context, debt),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          child: Row(children: [
            _tile(debt.type),
            const SizedBox(width: 12),
            Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('$name$suffix', style: VText.body(c, weight: FontWeight.w600)),
              FittedBox(fit: BoxFit.scaleDown, child: Text(_m.money(debt.amount), style: VText.amount(c))),
              if (subtitle != null) Text(subtitle, style: VText.caption(c)),
            ])),
            Icon(VIconsLine.caretRight, size: 15, color: c.textSubtle),
          ]),
        ),
      ) : VLedgerRow(
        featured: true, inset: 3, leading: _tile(debt.type),
        title: '$name$suffix',
        subtitle: subtitle,
        amount: ledgerMoney(debt.amount),
        onTap: () => openDebtDetail(context, debt),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final tr = context.dateLocale == 'tr';
    final banks = WalletBank.group(myDebts);
    final active = banks.isEmpty ? null : banks.firstWhere((b) => b.key == _bankKey, orElse: () => banks.first);
    final total = Finance.cents(banks.fold<double>(0, (s, b) => s + b.total));
    final now = DateTime.now();
    final due = Finance.cents(banks.fold<double>(0, (s, b) => s + b.due(now)));
    final groups = [
      for (final t in _types) if (active != null) active.products.where((d) => d.type == t).toList(),
    ];
    return VPage(
      editorial: true, branded: true,
      title: tr ? 'Bankalar' : 'Banks',
      onRefresh: _loadFromDisk,
      trailing: IconButton(
        key: const Key('wallet-add'), tooltip: l.addAction,
        style: IconButton.styleFrom(backgroundColor: c.glass, foregroundColor: c.text),
        icon: const Icon(VIconsLine.plus), onPressed: () => _startAddAccount(),
      ),
      header: Column(children: [
        Text(tr ? 'Toplam borç · Tüm bankalar' : 'Total debt · All banks', style: VText.body(c, color: c.textMuted, weight: FontWeight.w500)),
        const SizedBox(height: 4),
        MoneyFocus(total, key: const Key('wallet-total')),
        if (active != null) ...[
          const SizedBox(height: 6),
          Wrap(spacing: 6, children: [
            Text(l.homeDueThisMonth, style: VText.body(c, color: c.textMuted)),
            Text(ledgerMoney(due), key: const Key('wallet-due'), style: VText.amount(c, size: 17, color: c.isDark ? lime : const Color(0xFF418400))),
          ]),
          const SizedBox(height: 18),
          BankWallet(banks: banks, active: active, onSelect: _select,

              onOpen: () {
                if (active.products.length == 1) {
                  openDebtDetail(context, active.products.single);
                } else {
                  _browse(banks);
                }
              }),
        ],
      ]),
      slivers: [
        if (active == null)
          VSliverBox(padding: const EdgeInsets.symmetric(horizontal: 16), child: VEmptyState(
            icon: VIcons.bank, title: tr ? 'İlk hesabını ekle' : 'Add your first account',
            body: tr ? 'Kartlarını, ek hesaplarını ve kredilerini bankalarına göre takip et.'
                : 'Track cards, credit lines and loans by bank.',
            actionLabel: l.addAction, onAction: () => _startAddAccount(),
          ))
        else
          VSliverBox(padding: const EdgeInsets.symmetric(horizontal: 16), child: Column(children: [
            Row(children: [
              Expanded(child: TextButton(
                key: const Key('wallet-browse'),
                style: TextButton.styleFrom(alignment: Alignment.centerLeft, padding: const EdgeInsets.symmetric(horizontal: 3)),
                onPressed: () => _browse(banks),
                child: Row(children: [
                  Flexible(child: Text(tr ? '${active.name} hesapları' : '${active.name} accounts', style: VText.title(c, size: 20))),
                  if (banks.length > 1) ...[const SizedBox(width: 5), Icon(VIconsLine.caretDown, size: 15, color: c.textMuted)],
                ]))),
              TextButton(key: const Key('wallet-add-here'), onPressed: () => _startAddAccount(active),
                  child: Text('${l.addAction} +', style: VText.body(c, color: c.text, weight: FontWeight.w500))),
            ]),
            const SizedBox(height: 4),
            for (final group in groups)
              for (final (i, d) in group.indexed) _product(d, i + 1, group.length),
            if (StatementReader.isAvailable)
              TextButton(style: TextButton.styleFrom(padding: EdgeInsets.zero), onPressed: () async {
                final id = await uploadStatement(context);
                if (!mounted || id == null) return;
                await _loadFromDisk();
                if (!mounted) return;
                final match = myDebts.where((d) => d.id == id);
                if (match.isNotEmpty) setState(() => _bankKey = WalletBank.keyOf(match.first.bankName));
              }, child: Column(children: [
                Container(width: 53, height: 53, decoration: BoxDecoration(shape: BoxShape.circle,
                  color: c.text.withValues(alpha: c.isDark ? .08 : .045), border: Border.all(color: c.glassEdge)),
                  child: Icon(VIconsLine.filePdf, color: c.text, size: 26)),
                const SizedBox(height: 5),
                Text(l.statementUpload, style: VText.body(c, color: c.textMuted)),
              ])),
          ])),
      ],
    );
  }

  IconData _segIcon(String type) {
    if (type == DebtType.loan) return VIconsLine.bank;
    if (type == DebtType.overdraft) return VIconsLine.wallet;
    return VIconsLine.creditCard;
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
                          ? const VTile(icon: VIcons.bank, color: Color(0xFF5A6270), size: 40)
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
    _target.clear();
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
                      ? const VTile(icon: VIcons.bank, color: Color(0xFF5A6270), size: 36)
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
                  _targetField(),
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
                    if (type == DebtType.loan) {
                  final months = int.tryParse(_termController.text) ?? 0;
                  final paid = int.tryParse(_paidMonthsController.text) ?? 0;
                  if (months <= paid || months > 1200 || _calculateLoanInstallment() <= 0) {
                    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(
                      Localizations.localeOf(context).languageCode == 'tr'
                          ? 'Tutarı ve kalan taksit sayısını kontrol edin.'
                          : 'Check the amount and remaining term.',
                    )));
                    return;
                  }
                }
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
        child: Text(title, style: VText.overline(c)),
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
      final now = DateTime.now();
      final cut = _tempStatementDay.clamp(1, DateTime(now.year, now.month + 1, 0).day);
      final due = DateTime(now.year, now.month, cut + _tempOffset);
      newDebt = Debt(
        bankName: finalName,
        amount: amt,
        limit: MarketSettings.parseWhole(_limitController.text),
        monthlyInstallment: 0,
        statementDay: _tempStatementDay,
        lastPaymentOffset: _tempOffset,
        payDay: due.day,
        type: DebtType.creditCard,
      )..paymentTarget = _targetValue;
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
      )..loanMonthlyRate = MarketSettings.parseDecimal(_rateController.text) / (_m.isUS ? 1200 : 100);
      final rate = newDebt.loanMonthlyRate!;
      for (int i = 0; i < newDebt.paidMonths.clamp(0, min(1200, max(0, newDebt.totalMonths))); i++) {
        newDebt.amount = max(0.0, Finance.cents(newDebt.amount + Finance.cents(newDebt.amount * rate) - newDebt.monthlyInstallment));
      }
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

    setState(() {
      myDebts.add(newDebt);
      _bankKey = WalletBank.keyOf(finalName);
    });
    _saveToDisk();
  }

  // --- DÜZENLEME -----------------------------------------------------------

  void _editDebt(Debt debt) {
    final l = context.l10n;
    _target.text = debt.paymentTarget == null ? '' : _m.plain(debt.paymentTarget!);
    final initialAmount = _m.plain(debt.amount.round());
    _amountController.text = initialAmount;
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
            if (debt.isCard) _targetField(),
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
                    final changed = _amountController.text != initialAmount;
                    if (changed) debt.amount = MarketSettings.parseWhole(_amountController.text);
                    if (debt.isCard) debt.paymentTarget = _targetValue;
                  final int payDay = (int.tryParse(_dayController.text) ?? 1).clamp(1, 31);
                  if (payDay != debt.payDay) debt.statement = debt.statement?.withDueDay(payDay);
                  debt.payDay = payDay;
                  if (debt.type == DebtType.loan) {
                      final oldTerm = debt.totalMonths - debt.paidMonths;
                      debt.totalMonths = int.tryParse(_termController.text) ?? debt.totalMonths;
                      debt.paidMonths = int.tryParse(_paidMonthsController.text) ?? debt.paidMonths;
                      final term = debt.totalMonths - debt.paidMonths;
                      if (debt.loanMonthlyRate != null && term > 0 && (changed || oldTerm != term)) {
                        debt.monthlyInstallment = Finance.installmentFor(debt.amount, debt.loanMonthlyRate!, term);
                      }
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
