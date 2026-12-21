import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../l10n/labels.dart';
import '../market.dart';
import '../payment_plan.dart';
import '../theme/app_theme.dart';
import 'month_summary.dart';

class CashPlan extends StatefulWidget {
  const CashPlan({super.key, required this.split, required this.months});
  final MonthSplit split;
  final List<PaymentMonth> months;

  @override
  State<CashPlan> createState() => _CashPlanState();
}

class _CashPlanState extends State<CashPlan> {
  final _open = <DateTime>{};

  @override
  Widget build(BuildContext context) {
    final split = widget.split;
    final months = widget.months;
    final tr = context.dateLocale == 'tr';
    final c = context.vc;
    final l = context.l10n;
    final money = MarketSettings.instance.money;
    const lime = Color(0xFF9FE870);
    const ink = Color(0xFF18222F);
    const muted = Color(0xFFC8D0DB);
    Widget line(String title, double value, {bool dark = false}) => Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(children: [
        Expanded(child: Text(title, style: VText.label(c, color: dark ? muted : c.textMuted))),
        const SizedBox(width: 6),
        Flexible(child: Align(alignment: Alignment.centerRight, child: FittedBox(fit: BoxFit.scaleDown,
          child: Text(money(value), style: VText.amount(c, size: 14, color: dark ? Colors.white : c.text))))),
      ]),
    );
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Container(
        padding: const EdgeInsets.all(19),
        decoration: BoxDecoration(borderRadius: BorderRadius.circular(22),
            gradient: const LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight,
                colors: [Color(0xFF243546), ink, Color(0xFF162A26)])),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(tr ? 'Ay sonunda kalan' : 'Month-end estimate', style: VText.body(c, color: Colors.white)),
          const SizedBox(height: 4),
          FittedBox(fit: BoxFit.scaleDown, child: Text(money(split.left), key: const Key('budget-left'),
              style: VText.display(c, size: 36).copyWith(color: split.left < 0 ? const Color(0xFFFFADB2) : lime))),
          const SizedBox(height: 12),
          if (split.opening != 0) line(tr ? 'Devreden bakiye' : 'Opening balance', split.opening, dark: true),
          line(l.income, split.income, dark: true),
          line(tr ? 'Nakit harcama' : 'Cash spending', split.spent, dark: true),
          line(tr ? 'Ödenen borç' : 'Debt paid', split.paid, dark: true),
          line(tr ? 'Kalan ödemeler' : 'Still due', split.due, dark: true),
        ]),
      ),
      const SizedBox(height: 12),
      VCard(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 14),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(tr ? 'Önümüzdeki 3 ay' : 'Next 3 months', style: VText.title(c, size: 19)),
          const SizedBox(height: 6),
          for (final (i, m) in months.indexed) ...[
            if (i > 0) Divider(height: 1, color: c.border),
            ExpansionTile(
              key: ValueKey('payment-month-$i'),
              initiallyExpanded: _open.contains(m.month),
              onExpansionChanged: (open) => setState(() {
                if (open) {
                  _open.add(m.month);
                } else {
                  _open.remove(m.month);
                }
              }),
              trailing: AnimatedRotation(
                turns: _open.contains(m.month) ? .5 : 0,
                duration: MediaQuery.disableAnimationsOf(context) ? Duration.zero : const Duration(milliseconds: 180),
                child: Icon(VIconsLine.caretDown, color: c.textMuted, size: 16),
              ),
              shape: const Border(), collapsedShape: const Border(),
              tilePadding: EdgeInsets.zero, childrenPadding: const EdgeInsets.only(bottom: 10),
              title: Row(children: [
                Expanded(child: Text(capFirst(DateFormat('MMMM yyyy', context.dateLocale).format(m.month), context.dateLocale),
                  style: VText.body(c, weight: FontWeight.w500))),
                const SizedBox(width: 6),
                Flexible(child: Align(alignment: Alignment.centerRight, child: FittedBox(fit: BoxFit.scaleDown,
                  child: Text(money(m.total), style: VText.amount(c))))),
              ]),
              children: [
                line(tr ? 'Kredi taksitleri' : 'Loan payments', m.loans),
                line(tr ? 'Kesilmiş ekstre' : 'Billed balance', m.statements),
                line(tr ? 'Kart taksitleri' : 'Card installments', m.installments),
              ],
            ),
          ],
          Text(tr ? 'Kayıtlı kredi planları ve son ekstreler esas alınır. Yeni harcamalar ve ek hesap faizi dahil değildir.'
              : 'Based on loan schedules and the latest statements. Excludes new purchases and overdraft interest.',
              style: VText.caption(c)),
        ]),
      ),
    ]);
  }
}
