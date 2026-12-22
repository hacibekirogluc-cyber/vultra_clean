import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../cash_calendar.dart';
import '../debt.dart';
import '../l10n/labels.dart';
import '../theme/app_theme.dart';
import '../theme/vultra.dart';

class CalendarForecast extends StatelessWidget {
  const CalendarForecast({super.key, required this.plan, required this.month, required this.openDebt, required this.openIncome});
  final CashCalendar plan;
  final DateTime month;
  final ValueChanged<Debt> openDebt;
  final VoidCallback openIncome;

  @override
  Widget build(BuildContext context) {
    final c = context.vc;
    final tr = context.dateLocale == 'tr';
    final gap = plan.firstGap;
    String day(int d) => DateFormat('d MMM', context.dateLocale).format(DateTime(month.year, month.month, d));
    String money(int cents) => ledgerMoney(cents / 100);
    final label = VText.caption(c, color: const Color(0xFFD4DBE6));
    final warning = gap != null;
    final headline = warning
        ? (tr ? 'İlk nakit açığı · ${day(gap)}' : 'First shortfall · ${day(gap)}')
        : (tr ? 'En düşük bakiye · ${day(plan.peakDay)}' : 'Lowest balance · ${day(plan.peakDay)}');
    Widget stat(String name, int amount) => Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text(name, style: label),
      FittedBox(fit: BoxFit.scaleDown, child: Text(money(amount), style: VText.amount(c, color: Colors.white))),
    ]));
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Container(padding: const EdgeInsets.all(18),
        decoration: BoxDecoration(borderRadius: BorderRadius.circular(23),
          gradient: const LinearGradient(colors: [Color(0xFF253246), Color(0xFF10151F)], end: Alignment.bottomRight)),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(headline, key: const Key('cash-headline'), style: VText.heading(c).copyWith(color: Colors.white)),
          const SizedBox(height: 5),
          FittedBox(fit: BoxFit.scaleDown, child: Text(money(warning ? plan.firstGapAmount : plan.minimum), key: const Key('cash-low'),
            style: VText.display(c, size: 34).copyWith(color: warning ? const Color(0xFFFFAFAF) : lime))),
          if (warning && plan.firstGapAmount < -plan.minimum)
            Text(tr ? 'En yüksek açık · ${day(plan.peakDay)} · ${money(-plan.minimum)}'
                : 'Peak gap · ${day(plan.peakDay)} · ${money(-plan.minimum)}', style: label),
          const Divider(color: Colors.white24, height: 26),
          Row(children: [
            stat(tr ? 'Güncel nakit' : 'Current cash', plan.start),
            const SizedBox(width: 10),
            stat(tr ? 'Tahmini ay sonu' : 'Projected month end', plan.end),
          ]),
        ])),
      if (plan.unscheduled.isNotEmpty)
        TextButton(onPressed: openIncome, child: Text(tr
            ? 'Günü eksik veya geçmiş gelirler tahmine dahil edilmedi. Özet’te kontrol et.'
            : 'Income with missing or past dates is excluded. Review in Overview.', style: VText.label(c, color: c.accent))),
      if (plan.points.isNotEmpty) ...[
        const SizedBox(height: 14),
        Row(children: [
          Expanded(child: Text(tr ? 'Nakit akışı' : 'Cash flow', style: VText.title(c, size: 19))),
          Text(tr ? 'Son bakiye' : 'Balance', style: VText.caption(c)),
        ]),
        const SizedBox(height: 6),
        for (final p in plan.points)
          InkWell(onTap: p.event.debt == null ? openIncome : () => openDebt(p.event.debt!),
            child: Padding(padding: const EdgeInsets.symmetric(vertical: 8), child: Row(children: [
              SizedBox(width: 52, child: Text(day(p.event.day), style: VText.label(c))),
              const SizedBox(width: 6),
              Expanded(flex: 3, child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(p.event.title.isEmpty ? context.l10n.income : p.event.title,
                  maxLines: 2, overflow: TextOverflow.ellipsis, style: VText.body(c, weight: FontWeight.w600)),
                Text("${p.event.cents > 0 ? '+' : ''}${money(p.event.cents)}",
                  style: VText.caption(c, color: p.event.cents > 0 ? c.success : c.textMuted)),
              ])),
              const SizedBox(width: 6),
              Expanded(flex: 2, child: FittedBox(fit: BoxFit.scaleDown, alignment: Alignment.centerRight,
                  child: Text(money(p.balance), style: VText.amount(c, color: p.balance < 0 ? c.danger : c.text)))),
            ]))),
        Text(tr ? 'Gecikmiş ödemeler bugün, aynı günkü ödemeler gelirden önce hesaplanır.'
            : 'Overdue bills count today. Same-day payments precede income.', style: VText.caption(c)),
      ],
      const SizedBox(height: 18),
    ]);
  }
}
