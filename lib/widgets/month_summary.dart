import 'dart:math' as math;

import 'package:flutter/material.dart';
import '../theme/vultra.dart';

import '../debt.dart';
import '../finance.dart';
import '../market.dart';
import '../l10n/labels.dart';
import '../theme/app_theme.dart';


/// Ayın hesabı: gelir; harcanan, ödenen ve ödenecek olana bölünür.
/// Geriye kalan, ana sayfadaki "Ay sonunda kalan" tutarıdır ([Finance.monthEnd]).
class MonthSplit {
  const MonthSplit({this.opening = 0, required this.income, required this.spent, required this.paid, required this.due});

  final double opening;
  final double income;

  /// Bu ay nakit (kartsız) harcanan.
  final double spent;

  /// Bu ay ödenmiş borçlar.
  final double paid;

  /// Bu ay daha ödenecek borçlar.
  final double due;

  double currentCash(double received) => Finance.cents(opening + received - spent - paid);
  double available(double received) => math.max(0.0, Finance.cents(currentCash(received) - due));
  double get out => Finance.cents(spent + paid);
  double get left => Finance.cents(opening + income - spent - paid - due);

  // A net refund increases available funds. A deficit never becomes a
  // negative flex or hides pending payments when expenses exceed income.
  List<int> get segments => [out, due, left].map((v) => math.max(0, (v * 100).round())).toList();

  factory MonthSplit.of({double opening = 0, required double income, required double cashSpending, required List<Debt> debts, required DateTime now}) {
    double paid = 0;
    double due = 0;
    for (final d in debts) {
      final double amount = Finance.monthlyOutflow(d.toJson(), now);
      final settled = d.paidAmount ?? (d.isPaidThisMonth ? amount : 0.0);
      paid += settled;
      due += math.max(0.0, amount - settled);
    }
    return MonthSplit(opening: opening, income: income, spent: cashSpending, paid: paid, due: due);
  }
}

/// Forecast for this month. Cash purchases and debt repayments are shown
/// separately in the detail sheet. Card purchases are counted via debt only.
class MonthSummary extends StatelessWidget {
  const MonthSummary({super.key, required this.split, required this.month, this.received = 0, this.onTap});
  final MonthSplit split;
  final DateTime month;
  final double received;
  final VoidCallback? onTap;

  static Future<void> editOpening(BuildContext context, DateTime month) async {
    final tr = context.dateLocale == 'tr';
    final c = context.vc;
    final market = MarketSettings.instance;
    final old = Finance.opening(month);
    var input = old == 0 ? '' : old.toStringAsFixed(2).replaceAll('.', market.isTR ? ',' : '.');
    String? error;
    bool saving = false;
    await showModalBottomSheet<void>(
      context: context, isScrollControlled: true, useSafeArea: true, backgroundColor: c.bg,
      builder: (sheet) => StatefulBuilder(builder: (ctx, update) => SafeArea(top: false,
        child: SingleChildScrollView(padding: EdgeInsets.fromLTRB(22, 12, 22, MediaQuery.viewInsetsOf(ctx).bottom + 20),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            const Center(child: VSheetHandle()),
            Text(tr ? 'Devreden bakiye' : 'Opening balance', style: VText.title(c)),
            const SizedBox(height: 8),
            Text(tr ? 'Ayın ilk günündeki net nakit tutarını gir. Bu ayki gelir ve ödemeleri ekleme. Kaydettiğin tutar bu ayın başlangıç bakiyesinin yerini alır.'
                : 'Enter cash at the start of the month, before this month’s income and payments. This replaces the opening balance.',
                style: VText.body(c, color: c.textMuted)),
            const SizedBox(height: 16),
            TextFormField(key: const Key('opening-field'), initialValue: input,
              keyboardType: const TextInputType.numberWithOptions(decimal: true, signed: true),
              onChanged: (value) => input = value,
              decoration: InputDecoration(suffixText: market.symbol, errorText: error,
                labelText: tr ? 'Ay başı bakiyesi' : 'Starting cash', hintText: '0')),
            const SizedBox(height: 16),
            FilledButton(key: const Key('opening-save'),
              style: FilledButton.styleFrom(backgroundColor: lime, foregroundColor: charcoal, minimumSize: const Size(0, 50)),
              onPressed: saving ? null : () async {
                final raw = input.trim();
                final grouped = market.isTR ? RegExp(r'^-?[0-9]{1,3}(\.[0-9]{3})+(,[0-9]{1,2})?$')
                    : RegExp(r'^-?[0-9]{1,3}(,[0-9]{3})+(\.[0-9]{1,2})?$');
                final number = grouped.hasMatch(raw) ? raw.replaceAll(market.isTR ? '.' : ',', '') : raw;
                if (!RegExp(r'^-?[0-9]{1,12}([.,][0-9]{1,2})?$').hasMatch(number)) {
                  update(() => error = tr ? 'Geçerli bir tutar gir.' : 'Enter a valid amount.');
                  return;
                }
                update(() => saving = true);
                try {
                  await Finance.setOpening(month, MarketSettings.parseDecimal(number));
                  if (ctx.mounted) Navigator.pop(ctx);
                } catch (_) {
                  if (ctx.mounted) update(() {
                    saving = false;
                    error = tr ? 'Kaydedilemedi. Tekrar dene.' : 'Could not save. Try again.';
                  });
                }
              }, child: Text(context.l10n.save)),
          ])))),
    );
  }

  Future<void> _details(BuildContext context) async {
    final tr = context.dateLocale == 'tr';
    final c = context.vc;
    final calendar = await showModalBottomSheet<bool>(
      context: context, backgroundColor: c.bg, isScrollControlled: true, useSafeArea: true,
      builder: (sheet) => SafeArea(top: false, child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(24, 10, 24, 20),
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
          const Center(child: VSheetHandle()),
          Text(tr ? 'Aylık bütçe' : 'Monthly budget', style: VText.title(c)),
          const SizedBox(height: 12),
          InkWell(key: const Key('opening-edit'), onTap: () => Navigator.pop(sheet, false),
            child: SizedBox(height: 48, child: Row(children: [
              Expanded(child: Row(children: [
                Flexible(child: Text(tr ? 'Devreden bakiye' : 'Opening balance', style: VText.body(c))),
                const SizedBox(width: 6), Icon(VIconsLine.pencilSimple, color: c.accent, size: 17),
              ])),
              Expanded(child: FittedBox(alignment: Alignment.centerRight, fit: BoxFit.scaleDown,
                  child: Text(ledgerMoney(split.opening), style: VText.amount(c, size: 18)))),
            ]))),
          for (final (label, value) in [
            (tr ? 'Planlanan gelir' : 'Expected income', split.income),
            (tr ? 'Hesaba geçen' : 'Received', received),
            (tr ? 'Beklenen gelir' : 'Still expected', Finance.cents(split.income - received)),
            (tr ? 'Net nakit harcama' : 'Net cash spending', split.spent),
            (tr ? 'Ödenen borçlar' : 'Debt paid', split.paid),
            (tr ? 'Güncel nakit' : 'Current cash', split.currentCash(received)),
            (tr ? 'Bekleyen ödemeler' : 'Payments due', split.due),
            (tr ? 'Bugün kullanılabilir' : 'Available today', split.available(received)),
            (tr ? 'Ay sonunda kalan' : 'Month-end balance', split.left),
          ])
            Padding(padding: const EdgeInsets.symmetric(vertical: 6), child: Row(children: [
              Expanded(child: Text(label, style: VText.body(c))),
              const SizedBox(width: 8),
              Expanded(child: FittedBox(alignment: Alignment.centerRight, fit: BoxFit.scaleDown, child: Text(ledgerMoney(value), style: VText.amount(c, size: 18)))),
            ])),
          const SizedBox(height: 12),
          Text(tr ? 'Güncel nakit, devreden bakiye ve hesaba geçen gelirden gerçekleşen giderler düşülerek hesaplanır. Bekleyen ödemeler için para ayrılır.'
              : 'Current cash includes the opening balance and received income less actual outflows. Pending payments are reserved.',
              style: VText.label(c)),
          if (onTap != null) ...[
            const SizedBox(height: 20),
            SizedBox(width: double.infinity, child: FilledButton.icon(
              style: FilledButton.styleFrom(backgroundColor: lime, foregroundColor: charcoal, minimumSize: const Size(0, 50)),
              onPressed: () => Navigator.pop(sheet, true), icon: const Icon(VIconsLine.calendarBlank),
              label: Text(context.l10n.homePaymentCalendar))),
          ],
        ]))),
    );
    if (!context.mounted) return;
    if (calendar == false) await editOpening(context, month);
    if (calendar == true) onTap?.call();
  }

  @override
  Widget build(BuildContext context) {
    final tr = context.dateLocale == 'tr';
    final c = context.vc;
    final title = tr ? 'Aylık bütçe' : 'Monthly budget';
    final income = '${context.l10n.income}  ${ledgerMoney(split.income)}';
    final incoming = "${tr ? 'Hesaba geçen' : 'Received'}  ${ledgerMoney(received)}";
    final pending = "${tr ? 'Beklenen' : 'Expected'}  ${ledgerMoney(Finance.cents(split.income - received))}";
    final openingLabel = "${tr ? 'Devreden' : 'Opening'}  ${ledgerMoney(split.opening)}";
    final cashLabel = "${tr ? 'Nakit' : 'Cash'}  ${ledgerMoney(split.currentCash(received))}";
    final deficit = split.left < 0;
    final names = [
      split.out < 0 ? (tr ? 'Net iade' : 'Net refund') : (tr ? 'Ödenen' : 'Paid'),
      tr ? 'Bekleyen' : 'Pending',
      deficit ? (tr ? 'Açık' : 'Shortfall') : (tr ? 'Kalan' : 'Left'),
    ];
    final values = [split.out.abs(), split.due, split.left.abs()].map(ledgerMoney).toList();
    final amounts = split.segments;
    final colors = [lime, const Color(0xFFC4ABFF), deficit ? const Color(0xFFFF999F) : const Color(0xFF8593A8)];
    final small = VText.caption(c, color: const Color(0xFFDBE1EB));
    final narrow = MediaQuery.sizeOf(context).width < 355 || MediaQuery.textScalerOf(context).scale(14) > 17;
    return Padding(padding: const EdgeInsets.symmetric(horizontal: 16), child: Semantics(
      button: true, onTap: () => _details(context), excludeSemantics: true,
      label: [title, income, openingLabel, incoming, pending, cashLabel, for (var i = 0; i < 3; i++) '${names[i]} ${values[i]}'].join(', '),
      child: GestureDetector(onTap: () => _details(context), child: Container(
        padding: const EdgeInsets.fromLTRB(17, 14, 17, 15),
        decoration: BoxDecoration(borderRadius: BorderRadius.circular(22), border: Border.all(color: Colors.white12),
          gradient: const LinearGradient(colors: [Color(0xFF263246), Color(0xFF111720)], end: Alignment.bottomRight)),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Row(children: [
            Expanded(child: FittedBox(fit: BoxFit.scaleDown, alignment: Alignment.centerLeft,
              child: Text(title, style: VText.title(c, size: 18).copyWith(color: Colors.white)))),
            const SizedBox(width: 8),
            Expanded(child: FittedBox(fit: BoxFit.scaleDown, alignment: Alignment.centerRight, child: Text(income, style: small.copyWith(fontWeight: FontWeight.w600)))),
            const SizedBox(width: 4), const Icon(VIconsLine.caretRight, color: Colors.white60, size: 13),
          ]),
          const SizedBox(height: 6),
          if (narrow) ...[
            Text(incoming, style: small), Text(pending, style: small),
          ] else
            Row(children: [
              Expanded(child: FittedBox(alignment: Alignment.centerLeft, fit: BoxFit.scaleDown, child: Text(incoming, style: small))),
              const SizedBox(width: 6),
              Expanded(child: FittedBox(alignment: Alignment.centerRight, fit: BoxFit.scaleDown, child: Text(pending, style: small))),
            ]),
          if (split.opening != 0) ...[
            const SizedBox(height: 4),
            if (narrow) ...[Text(openingLabel, style: small), Text(cashLabel, style: small)]
            else Row(children: [
              Expanded(child: FittedBox(alignment: Alignment.centerLeft, fit: BoxFit.scaleDown, child: Text(openingLabel, style: small))),
              const SizedBox(width: 6),
              Expanded(child: FittedBox(alignment: Alignment.centerRight, fit: BoxFit.scaleDown, child: Text(cashLabel, style: small))),
            ]),
          ],
          const SizedBox(height: 10),
          ClipRRect(borderRadius: BorderRadius.circular(14), child: SizedBox(height: 19, child: Row(children: [
            for (var i = 0; i < 3; i++)
              if (amounts[i] > 0) Expanded(flex: amounts[i], child: ColoredBox(
                key: ValueKey('budget-segment-$i'), color: colors[i],
                child: CustomPaint(painter: i == 0 ? const BudgetStripe() : null, child: const SizedBox.expand()))),
          ]))),
          const SizedBox(height: 10),
          if (narrow)
            for (var i = 0; i < 3; i++)
              Row(children: [
                Container(width: 8, height: 8, decoration: BoxDecoration(shape: BoxShape.circle, color: colors[i])), const SizedBox(width: 6),
                Expanded(child: Text(names[i], style: small)),
                Flexible(child: FittedBox(fit: BoxFit.scaleDown, child: Text(values[i], style: VText.amount(c, color: Colors.white)))),
              ])
          else
            Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              for (var i = 0; i < 3; i++)
                Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Row(children: [
                    Container(width: 8, height: 8, decoration: BoxDecoration(shape: BoxShape.circle, color: colors[i])), const SizedBox(width: 5),
                    Flexible(child: Text(names[i], style: small)),
                  ]),
                  const SizedBox(height: 3),
                  FittedBox(fit: BoxFit.scaleDown, child: Text(values[i], style: VText.amount(c, size: 15,
                    color: deficit && i == 2 ? colors[i] : Colors.white))),
                ])),
            ]),
        ]),
      )),
    ));
  }
}
