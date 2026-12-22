import 'dart:math' as math;

import 'package:hive_flutter/hive_flutter.dart';
import 'package:timezone/timezone.dart' as tz;

import 'cash_calendar.dart';
import 'debt.dart';
import 'finance.dart';

enum AlertKind { payment, gap, income }

class PlannedAlert {
  const PlannedAlert(this.kind, this.at, {this.monthly = false});
  final AlertKind kind;
  final tz.TZDateTime at;
  final bool monthly;

  // Group events of the same kind and day, independently of record order.
  int get id => (kind.index + 1) * 100000000 + at.year * 10000 + at.month * 100 + at.day;

  (String, String) copy(bool tr) => switch (kind) {
    AlertKind.payment => tr
        ? ('Bugün ödeme günü', 'Bekleyen ödemelerini Vultra takviminde kontrol et.')
        : ('Payment due today', 'Review pending payments in your Vultra calendar.'),
    AlertKind.gap => tr
        ? ('Yarın nakit açığı olabilir', 'Yaklaşan ödemelerini ve beklenen gelirlerini kontrol et.')
        : ('Possible cash shortfall tomorrow', 'Check upcoming payments and expected income.'),
    AlertKind.income => tr
        ? ('Beklenen gelir', 'Dün beklediğin gelir hesaba geçtiyse Özet’te işaretle.')
        : ('Expected income', 'If yesterday’s income arrived, mark it received in Overview.'),
  };
}

List<PlannedAlert> planAlerts({
  required tz.TZDateTime now,
  required List<Debt> debts,
  required Box incomes,
  required double cash,
  required bool smart,
  required bool premium,
}) {
  final alerts = <int, PlannedAlert>{};
  final current = DateTime(now.year, now.month, now.day);
  tz.TZDateTime at(int month, int day, int hour) =>
      tz.TZDateTime(now.location, now.year, month, day, hour);
  void add(PlannedAlert item) {
    if (!item.at.isAfter(now)) return;
    if (alerts[item.id]?.monthly != true) alerts[item.id] = item;
  }

  if (smart) {
    final forecast = CashCalendar.build(now: current, cash: cash, incomes: incomes, debts: debts.where((d) => !d.closedLoan && (!d.isLoan || d.paidMonths < d.totalMonths)));
    final gap = forecast.firstGap;
    if (gap != null && gap > now.day) {
      add(PlannedAlert(AlertKind.gap, at(now.month, gap - 1, 18)));
    }
    // Include yesterday across month/year boundaries. A missed receipt
    // means unconfirmed in Vultra, not proof of a late bank transfer.
    for (final m in [DateTime(now.year, now.month - 1), current]) {
      for (final entry in Finance.incomeEntries(incomes, m.year, m.month)) {
        final item = entry.value;
        final day = item['incomeDay'];
        if (day is! int || day < 1 || day > 31 ||
            Finance.receivedIn(item, m.year, m.month) ||
            Finance.incomeValue(incomes, item, m.year, m.month) <= 0) {
          continue;
        }
        final last = DateTime(m.year, m.month + 1, 0).day;
        add(PlannedAlert(AlertKind.income,
            tz.TZDateTime(now.location, m.year, m.month, math.min(day, last) + 1, 9)));
      }
    }
  }

  if (premium) {
    for (final debt in debts) {
      if (debt.closedLoan || debt.amount <= 0 ||
          (debt.isLoan && debt.paidMonths >= debt.totalMonths)) {
        continue;
      }
      final exact = debt.statement?.due;
      final hasExact = exact != null && !DateTime(exact.year, exact.month, exact.day)
          .isBefore(DateTime(now.year, now.month)) && !debt.isPaidThisMonth;
      if (!hasExact && (debt.payDay < 1 || debt.payDay > 31)) continue;
      final first = debt.nextDue(current);
      final recurring = !debt.isLoan && !hasExact && !debt.isPaidThisMonth &&
          debt.payDay <= 28 && debt.due > 0;
      final count = hasExact ? 1 : debt.isLoan ? math.min(3, debt.totalMonths - debt.paidMonths) : 3;
      for (var i = 0; i < count; i++) {
        final target = DateTime(first.year, first.month + i);
        if (target.year == now.year && target.month == now.month && !debt.isDueThisMonth(current)) continue;
        final last = DateTime(target.year, target.month + 1, 0).day;
        final date = tz.TZDateTime(now.location, target.year, target.month,
            i == 0 ? first.day : math.min(last, debt.payDay), 10);
        if (!date.isAfter(now)) continue;
        add(PlannedAlert(AlertKind.payment, date, monthly: recurring));
        if (recurring) break;
      }
    }
  }
  // A recurring payment already covers other bills on that day of month.
  final recurring = alerts.values.where((a) => a.monthly).toList();
  final result = alerts.values.where((a) => a.kind != AlertKind.payment || a.monthly ||
      !recurring.any((r) => r.at.day == a.at.day && r.at.isBefore(a.at))).toList()
    ..sort((a, b) => a.at.compareTo(b.at));
  return result.take(60).toList();
}
