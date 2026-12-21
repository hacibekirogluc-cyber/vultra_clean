import 'dart:math' as math;

import 'package:flutter/material.dart';
import '../theme/vultra.dart';

import '../debt.dart';
import '../finance.dart';
import '../l10n/labels.dart';
import '../market.dart';


/// Ayın hesabı: gelir; harcanan, ödenen ve ödenecek olana bölünür.
/// Geriye kalan, ana sayfadaki "Ay sonunda kalan" tutarıdır ([Finance.monthEnd]).
class MonthSplit {
  const MonthSplit({required this.income, required this.spent, required this.paid, required this.due});

  final double income;

  /// Bu ay nakit (kartsız) harcanan.
  final double spent;

  /// Bu ay ödenmiş borçlar.
  final double paid;

  /// Bu ay daha ödenecek borçlar.
  final double due;

  double get left => income - spent - paid - due;

  factory MonthSplit.of({required double income, required double cashSpending, required List<Debt> debts, required DateTime now}) {
    double paid = 0;
    double due = 0;
    for (final d in debts) {
      final double amount = Finance.monthlyOutflow(d.toJson(), now);
      final settled = d.paidAmount ?? (d.isPaidThisMonth ? amount : 0.0);
      paid += settled;
      due += math.max(0.0, amount - settled);
    }
    return MonthSplit(income: income, spent: cashSpending, paid: paid, due: due);
  }
}

/// Ana sayfanın üstünde ayın kısa hesabı: kutusuz, kart ışığının üstünde.
/// Çubuk geliri gösterir; açık kalan kısım ay sonunda kalandır.
class MonthSummary extends StatelessWidget {
  const MonthSummary({super.key, required this.split, required this.month, this.onTap});

  final MonthSplit split;
  final DateTime month;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final m = MarketSettings.instance;
    final tr = context.dateLocale == 'tr';
    final used = split.income - split.left;
    final ratio = split.income > 0 ? used / split.income : 0.0;
    return Padding(padding: const EdgeInsets.symmetric(horizontal: 16), child: Semantics(
      button: true, onTap: onTap, excludeSemantics: true,
      label: '${l.income} ${m.money(split.income)}, ${l.spentLabel} ${m.money(split.spent)}, ${l.homePaid} ${m.money(split.paid)}, ${l.summaryDue} ${m.money(split.due)}',
      child: GestureDetector(onTap: onTap, child: BudgetBand(
        label: tr ? 'Aylık bütçe' : 'Monthly budget', ratio: ratio,
        left: "${tr ? 'Ayrılan' : 'Allocated'}  ${m.moneyWhole(used)}",
        right: '${l.income}  ${m.moneyWhole(split.income)}',
      )),
    ));
  }
}
