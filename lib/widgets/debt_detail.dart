import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:hive_flutter/hive_flutter.dart';
import 'package:intl/intl.dart';

import '../ads.dart';
import '../categories.dart';
import '../debt.dart';
import '../finance.dart';
import '../l10n/labels.dart';
import '../main.dart' show RootShell;
import '../market.dart';
import '../screens/banka_screen.dart' show BankaScreen;
import '../statement/issuers.dart';
import '../statement/statement_import.dart' show futureInstallments;
import '../statement/statement_reader.dart';
import '../theme/app_theme.dart';
import 'bank_card.dart';
import 'expense_sheet.dart';
import 'statement_sheet.dart';

/// Ödemeyi kaydeder; altta "Geri al" ile bildirir.
Future<void> recordPayment(BuildContext context, Debt debt, double amount, {bool installment = false, bool interestOnly = false}) async {
  if (amount <= 0) return;
  final l = context.l10n;
  final messenger = ScaffoldMessenger.of(context);
  final before = await DebtStore.pay(debt.id, amount, installment: installment, interestOnly: interestOnly);
  if (before.isEmpty || !messenger.mounted) return;
  HapticFeedback.mediumImpact();
  messenger
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(
      content: Text(l.paymentMarked),
      persist: false,
      duration: const Duration(seconds: 5),
      action: SnackBarAction(label: l.undo, onPressed: () => DebtStore.undo(before)),
    ));
  InterstitialAds.instance.naturalBreak();
}

/// "Başka tutar ödedim".
Future<void> showOtherAmountSheet(BuildContext context, Debt debt) async {
  final double? amount = await showModalBottomSheet<double>(
    context: context,
    isScrollControlled: true,
    builder: (_) => _OtherAmountSheet(title: context.l10n.paymentTitle(debt.bankName)),
  );
  if (amount != null && context.mounted) await recordPayment(context, debt, amount);
}

class _OtherAmountSheet extends StatefulWidget {
  const _OtherAmountSheet({required this.title});

  final String title;

  @override
  State<_OtherAmountSheet> createState() => _OtherAmountSheetState();
}

class _OtherAmountSheetState extends State<_OtherAmountSheet> {
  final TextEditingController _amount = TextEditingController();

  @override
  void dispose() {
    _amount.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final c = context.vc;
    return Padding(
      padding: EdgeInsets.fromLTRB(20, 12, 20, MediaQuery.viewInsetsOf(context).bottom + 24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const VSheetHandle(),
          Text(widget.title, style: VText.title(c)),
          const SizedBox(height: 16),
          TextField(
            controller: _amount,
            autofocus: true,
            keyboardType: TextInputType.number,
            inputFormatters: [GroupedAmountFormatter()],
            style: VText.display(c, size: 30),
            decoration: InputDecoration(hintText: '0', prefixText: '${MarketSettings.instance.symbol} '),
          ),
          const SizedBox(height: 16),
          ElevatedButton(
            onPressed: () {
              final double v = MarketSettings.parseWhole(_amount.text);
              if (v > 0) Navigator.pop(context, v);
            },
            child: Text(l.completePayment),
          ),
        ],
      ),
    );
  }
}

/// Açık kartın altındaki her şey: ödeme seçimi, taksitler, dönem harcamaları.
class DebtDetailView extends StatefulWidget {
  const DebtDetailView({super.key, required this.debt, this.bottomPadding = 32});

  final Debt debt;
  final double bottomPadding;

  @override
  State<DebtDetailView> createState() => _DebtDetailViewState();
}

class _DebtDetailViewState extends State<DebtDetailView> {
  final Box _spending = Hive.box('spending');

  bool _payFull = true;

  /// Harcamaları açılmış kategori.
  String? _category;

  Debt get d => widget.debt;
  MarketSettings get _m => MarketSettings.instance;

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder(
      valueListenable: _spending.listenable(),
      builder: (context, _, _) {
        final l = context.l10n;
        final c = context.vc;
        return ListView(
          padding: EdgeInsets.fromLTRB(16, 0, 16, widget.bottomPadding),
          children: [
            ..._payment(l, c),
            ..._info(l, c),
            if (d.isCard) ..._cardSpending(l, c),
          ],
        );
      },
    );
  }

  Widget _title(VColors c, String text) => Padding(
        padding: const EdgeInsets.fromLTRB(4, 24, 4, 10),
        child: Text(text, style: VText.title(c)),
      );

  // --- ÖDEME ---------------------------------------------------------------

  List<Widget> _payment(AppLocalizations l, VColors c) {
    if (d.isPaidThisMonth) {
      final next = DateFormat('d MMMM', context.dateLocale).format(d.nextDue(DateTime.now()));
      return [
        _title(c, l.detailPayment),
        VCard(
          child: Row(children: [
            Icon(VIcons.checkCircle, color: c.success, size: 28),
            const SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(l.paidThisMonth, style: VText.heading(c)),
                const SizedBox(height: 2),
                Text(
                  d.paidAmount != null ? l.paidAmountNote(_m.money(d.paidAmount!)) : '${l.stDue}: $next',
                  style: VText.label(c),
                ),
              ]),
            ),
          ]),
        ),
        if (d.isLoan) ..._installments(l, c),
      ];
    }
    if (d.isLoan) {
      return [
        if (d.paidAmount != null) _line(c, l.homePaid, _m.money(d.paidAmount!)),
        ..._installments(l, c),
        const SizedBox(height: 12),
        ElevatedButton(
          onPressed: () => recordPayment(context, d, d.due > 0 ? d.due : d.amount, installment: true),
          child: Text(l.markPaid(_m.money(d.due > 0 ? d.due : d.amount))),
        ),
        TextButton(onPressed: () => showOtherAmountSheet(context, d), child: Text(l.payOther)),
      ];
    }
    if (d.amount <= 0) return [];

    final double minimum = d.minimumPayment;
    if (d.isOverdraft) {
      return [
        _title(c, l.detailPayment),
        VCard(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
          child: Column(children: [
            _line(c, l.overdraftUsed, _m.money(d.amount)),
            _line(c, l.dailyInterestCost, _m.money(minimum / DateUtils.getDaysInMonth(DateTime.now().year, DateTime.now().month)), divider: true),
            _line(c, l.thisMonthLabel, _m.money(minimum), divider: true),
          ]),
        ),
        if (minimum > 0)
          Padding(
            padding: const EdgeInsets.fromLTRB(6, 10, 6, 0),
            child: Text(_overdraftNote(l, minimum), style: VText.label(c)),
          ),
        const SizedBox(height: 12),
        if (minimum > 0)
          ElevatedButton(
            onPressed: () => recordPayment(context, d, minimum, interestOnly: true),
            child: Text(l.markInterestPaid),
          ),
        TextButton(onPressed: () => recordPayment(context, d, d.amount), child: Text('${l.payOffOverdraft}, ${_m.moneyWhole(d.amount)}')),
      ];
    }

    final double? interest = d.interestIfPaid(minimum);
    final full = _payFull || minimum <= 0;
    return [
      if (d.paidAmount != null) _line(c, l.homePaid, _m.money(d.paidAmount!)),
      if (d.paymentTarget != null || d.paidAmount != null)
        _line(c, l.homeDueThisMonth, _m.money(d.due)),
      _title(c, l.payHowMuch),
      IntrinsicHeight(
        child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Expanded(child: _payOption(c, selected: full, title: l.payAllShort, amount: d.amount, note: l.payAllNote, onTap: () => setState(() => _payFull = true))),
          if (minimum > 0) const SizedBox(width: 10),
          if (minimum > 0) Expanded(
            child: _payOption(c,
                selected: !_payFull,
                title: l.payMinShort,
                amount: minimum,
                note: interest == null ? l.payMinNoteNoRate : l.payMinNote(_m.moneyWhole(interest)),
                onTap: () => setState(() => _payFull = false)),
          ),
        ]),
      ),
      const SizedBox(height: 12),
      ElevatedButton(
        onPressed: () => recordPayment(context, d, full ? d.amount : minimum),
        child: Text(l.markPaid(_m.money(full ? d.amount : minimum))),
      ),
      TextButton(onPressed: () => showOtherAmountSheet(context, d), child: Text(l.payOther)),
    ];
  }

  String _overdraftNote(AppLocalizations l, double cost) {
    if (!_m.isTR) return l.overdraftWarningUS(_m.moneyWhole(cost));
    final double interest = Finance.overdraftInterestOnly(d.toJson());
    return l.overdraftWarningTR(_m.moneyWhole(cost), _m.moneyWhole(interest), _m.moneyWhole(cost - interest));
  }

  Widget _payOption(VColors c, {required bool selected, required String title, required double amount, required String note, required VoidCallback onTap}) {
    return Semantics(
      button: true,
      selected: selected,
      child: GestureDetector(
        onTap: () {
          HapticFeedback.selectionClick();
          onTap();
        },
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          padding: const EdgeInsets.fromLTRB(16, 14, 12, 14),
          decoration: BoxDecoration(
            color: c.surface,
            borderRadius: BorderRadius.circular(VRadius.card),
            border: Border.all(color: selected ? c.text : c.surface, width: 2),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(children: [
                Expanded(child: Text(title, style: VText.label(c))),
                selected
                    ? Icon(VIcons.checkCircle, size: 22, color: c.text)
                    : Container(width: 20, height: 20, margin: const EdgeInsets.all(1), decoration: BoxDecoration(shape: BoxShape.circle, border: Border.all(color: c.borderStrong, width: 1.5))),
              ]),
              const SizedBox(height: 2),
              FittedBox(fit: BoxFit.scaleDown, alignment: Alignment.centerLeft, child: Text(_m.moneyWhole(amount), style: VText.display(c, size: 23))),
              const SizedBox(height: 4),
              Text(note, style: VText.label(c)),
            ],
          ),
        ),
      ),
    );
  }

  List<Widget> _installments(AppLocalizations l, VColors c) {
    final now = DateTime.now();
    final int left = (d.totalMonths - d.paidMonths).clamp(0, 1200);
    final DateTime last = DateTime(now.year, now.month + left - (d.isPaidThisMonth ? 0 : 1));
    return [
      _title(c, l.detailInstallments),
      VCard(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
        child: Column(children: [
          _line(c, l.thisMonthLabel, _m.money(d.monthlyInstallment)),
          _line(c, l.installmentsLeftLabel, '$left', divider: true),
          if (left > 0)
            _line(c, l.lastInstallment, capFirst(DateFormat('MMMM yyyy', context.dateLocale).format(last), context.dateLocale), divider: true),
        ]),
      ),
    ];
  }

  /// Değişmeyen bilgiler: kesim ve ödeme günü, ek hesapta faiz oranı.
  List<Widget> _info(AppLocalizations l, VColors c) {
    final String rate = NumberFormat('0.##', _m.numberLocale).format(d.interestRate);
    return [
      _title(c, l.detailInfo),
      VCard(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
        child: Column(children: [
          if (d.isOverdraft) ...[
            _line(c, l.interestRateLabel, d.interestRate <= 0 ? l.rateNotSet : (_m.isTR ? l.monthlyRateValue(rate) : l.aprValue(rate))),
            _line(c, l.interestChargeDay, l.dayOfMonth(d.payDay), divider: true),
          ] else ...[
            if (d.isCard) _line(c, l.statementDay, l.dayOfMonth(d.statementDay)),
            _line(c, l.dueDay, l.dayOfMonth(d.payDay), divider: d.isCard),
          ],
        ]),
      ),
    ];
  }

  Widget _line(VColors c, String label, String value, {bool divider = false}) => Container(
        padding: const EdgeInsets.symmetric(vertical: 12),
        decoration: divider ? BoxDecoration(border: Border(top: BorderSide(color: c.border, width: 0.7))) : null,
        child: Row(children: [
          Expanded(child: Text(label, style: VText.body(c, color: c.textMuted))),
          const SizedBox(width: 12),
          Text(value, style: VText.amount(c)),
        ]),
      );

  // --- KART HARCAMALARI ----------------------------------------------------

  /// Ekstre varsa o dönemin ve sonrasının, yoksa bu ayın kart harcamaları.
  List<MapEntry<dynamic, Map>> _periodItems() {
    final st = d.statement;
    final now = DateTime.now();
    final out = <MapEntry<dynamic, Map>>[];
    for (final key in _spending.keys) {
      final v = _spending.get(key);
      if (v is! Map || Finance.cardOf(v) != d.id) continue;
      final DateTime? date = Finance.dateOf(v);
      if (date == null) continue;
      final bool inPeriod = st != null ? v['statementId'] == st.id || date.isAfter(st.cut) : date.year == now.year && date.month == now.month;
      if (inPeriod) out.add(MapEntry(key, v));
    }
    out.sort((a, b) => Finance.dateOf(b.value)!.compareTo(Finance.dateOf(a.value)!));
    return out;
  }

  List<Widget> _cardSpending(AppLocalizations l, VColors c) {
    final items = _periodItems();
    final bool canUpload = StatementReader.isAvailable && StatementIssuers.supports(d.bankName);
    if (items.isEmpty) {
      return [
        _title(c, l.periodSpending),
        VCard(
          padding: const EdgeInsets.all(20),
          child: Column(children: [
            Text(canUpload ? l.statementEmptyTitle : l.cardSpendingEmpty, style: VText.heading(c)),
            const SizedBox(height: 6),
            Text(canUpload ? l.statementEmptyBody : l.cardSpendingHint, textAlign: TextAlign.center, style: VText.body(c, color: c.textMuted)),
            if (canUpload) ...[
              const SizedBox(height: 14),
              SizedBox(
                width: double.infinity,
                child: ElevatedButton(onPressed: () => uploadStatement(context), child: Text(l.statementUpload)),
              ),
            ],
          ]),
        ),
      ];
    }

    final Map<String, List<MapEntry<dynamic, Map>>> groups = {};
    for (final e in items) {
      groups.putIfAbsent((e.value['category'] ?? 'Diğer').toString(), () => []).add(e);
    }
    double total(Iterable<MapEntry<dynamic, Map>> list) => list.fold(0.0, (s, e) => s + ((e.value['amount'] ?? 0) as num).toDouble());
    final positive = groups.values.map(total).where((v) => v > 0).fold<double>(0, (s, v) => s + v);
    final order = groups.keys.toList()..sort((a, b) => total(groups[b]!).compareTo(total(groups[a]!)));
    final future = d.statement == null ? const <(DateTime, double)>[] : futureInstallments(items.map((e) => e.value), d.statement!.cut);

    return [
      _title(c, l.periodSpending),
      VCard(
        padding: EdgeInsets.zero,
        child: ClipRRect(
          borderRadius: BorderRadius.circular(VRadius.card),
          child: Column(children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
              child: TweenAnimationBuilder<double>(
                tween: Tween(begin: 0, end: 1),
                duration: MediaQuery.disableAnimationsOf(context) ? Duration.zero : const Duration(milliseconds: 700),
                curve: Curves.easeOutCubic,
                builder: (context, t, _) => VMeter(
                  height: 10,
                  parts: [for (final id in order) if (total(groups[id]!) > 0) (total(groups[id]!) / positive * t, SpendCategories.of(id).color)],
                ),
              ),
            ),
            for (final id in order) ...[
              VLedgerRow(
                leading: VTile(icon: SpendCategories.of(id).icon, color: SpendCategories.of(id).color, size: 36),
                title: categoryLabel(l, id),
                subtitle: l.spendingCount(groups[id]!.length),
                amount: _m.moneyWhole(total(groups[id]!)),
                trailing: AnimatedRotation(
                  turns: _category == id ? 0.5 : 0,
                  duration: const Duration(milliseconds: 200),
                  child: Icon(VIconsLine.caretDown, size: 16, color: c.textSubtle),
                ),
                onTap: () => setState(() => _category = _category == id ? null : id),
              ),
              AnimatedSize(
                duration: const Duration(milliseconds: 240),
                curve: Curves.easeOutCubic,
                alignment: Alignment.topCenter,
                child: _category != id
                    ? const SizedBox(width: double.infinity)
                    : Container(
                        color: c.surfaceAlt.withValues(alpha: 0.5),
                        child: Column(children: [for (final e in groups[id]!) _item(l, c, e)]),
                      ),
              ),
            ],
          ]),
        ),
      ),
      if (canUpload)
        Align(
          alignment: Alignment.centerLeft,
          child: TextButton.icon(
            onPressed: () => uploadStatement(context),
            icon: const Icon(VIconsLine.filePdf, size: 18),
            label: Text(l.statementUpload),
          ),
        ),
      if (future.isNotEmpty) ...[
        _title(c, l.futureInstallments),
        VCard(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
          child: Column(children: [
            for (final (i, (month, amount)) in future.take(6).indexed)
              _line(c, capFirst(DateFormat('MMMM yyyy', context.dateLocale).format(month), context.dateLocale), _m.money(amount), divider: i > 0),
          ]),
        ),
      ],
    ];
  }

  Widget _item(AppLocalizations l, VColors c, MapEntry<dynamic, Map> e) {
    final item = e.value;
    final int? no = (item['installmentNo'] as num?)?.toInt();
    final int? of = (item['installmentOf'] as num?)?.toInt();
    final String date = DateFormat('d MMMM', context.dateLocale).format(Finance.dateOf(item)!);
    return InkWell(
      onTap: () => showExpenseSheet(context, existingKey: e.key, existing: item),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 11, 16, 11),
        child: Row(children: [
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(spendTitle(l, item), maxLines: 1, overflow: TextOverflow.ellipsis, style: VText.body(c)),
              const SizedBox(height: 1),
              Text(no != null && of != null ? '$date, ${l.stInstallment(no, of)}' : date, style: VText.label(c)),
            ]),
          ),
          const SizedBox(width: 12),
          Text(_m.money(item['amount'] as num), style: VText.amount(c, weight: FontWeight.w500)),
        ]),
      ),
    );
  }
}

/// Kartı kendi sayfasında açar. "Bilgileri düzenle" Borçlar sekmesinin formuna gider.
Future<void> openDebtDetail(BuildContext context, Debt debt) {
  return Navigator.push(
    context,
    MaterialPageRoute(
      builder: (_) => DebtDetailPage(
        debt: debt,
        onEdit: (d) {
          RootShell.goTo(3);
          BankaScreen.editRequest.value = d.id;
        },
      ),
    ),
  );
}

/// Borçlar sekmesinden açılan kart sayfası (ana sayfadaki cüzdanla aynı içerik).
class DebtDetailPage extends StatefulWidget {
  const DebtDetailPage({super.key, required this.debt, required this.onEdit});

  final Debt debt;
  final ValueChanged<Debt> onEdit;

  @override
  State<DebtDetailPage> createState() => _DebtDetailPageState();
}

class _DebtDetailPageState extends State<DebtDetailPage> {
  late Debt _debt = widget.debt;

  @override
  void initState() {
    super.initState();
    Finance.debtsRevision.addListener(_reload);
  }

  @override
  void dispose() {
    Finance.debtsRevision.removeListener(_reload);
    super.dispose();
  }

  Future<void> _reload() async {
    final debts = await DebtStore.load();
    if (!mounted) return;
    final i = debts.indexWhere((d) => d.id == _debt.id);
    if (i < 0) {
      Navigator.maybePop(context); // kredi bitti ya da silindi
    } else {
      setState(() => _debt = debts[i]);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.vc;
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: VTheme.overlay(VColors.hero),
      child: Scaffold(
        backgroundColor: c.bg,
        body: Stack(
          children: [
            Column(
              children: [
                CardStage(_debt, card: MediaQuery.withClampedTextScaling(maxScaleFactor: 1.15, child: BankCardFace(_debt))),
                Expanded(child: DebtDetailView(debt: _debt, bottomPadding: 32 + MediaQuery.paddingOf(context).bottom)),
              ],
            ),
            SafeArea(
              bottom: false,
              child: Theme(
                data: Theme.of(context).copyWith(extensions: const [VColors.hero]),
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
                  child: Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
                    VGlassIconButton(icon: VIconsLine.caretLeft, label: context.l10n.back, onTap: () => Navigator.maybePop(context)),
                    VGlassIconButton(
                      icon: VIconsLine.pencilSimple,
                      label: context.l10n.detailEdit,
                      onTap: () {
                        Navigator.pop(context);
                        widget.onEdit(_debt);
                      },
                    ),
                  ]),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
