import 'dart:math' as math;

import 'package:hive_flutter/hive_flutter.dart';

import 'debt.dart';
import 'finance.dart';

typedef CashEvent = ({int day, String title, int cents, Debt? debt});
typedef CashPoint = ({CashEvent event, int balance});

/// Current-month liquidity. A payment due before payday may create a gap
/// even if the monthly budget is positive. All running amounts are cents.
class CashCalendar {
  CashCalendar._(this.today, this.start, this.events, this.unscheduled);

  final int today;
  final int start;
  final List<CashEvent> events;
  final List<String> unscheduled;

  late final List<CashPoint> points = _project();
  List<CashPoint> _project() {
    var balance = start;
    return [
      for (final event in events)
        (event: event, balance: balance += event.cents),
    ];
  }

  int? get firstGap {
    if (start < 0) return today;
    for (final point in points) {
      if (point.balance < 0) return point.event.day;
    }
    return null;
  }

  int get firstGapAmount {
    if (start < 0) return -start;
    for (final point in points) {
      if (point.balance < 0) return -point.balance;
    }
    return 0;
  }

  int get minimum => points.fold<int>(start, (v, p) => math.min(v, p.balance));
  int get end => points.isEmpty ? start : points.last.balance;
  int get peakDay => minimum == start ? today : points.firstWhere((p) => p.balance == minimum).event.day;

  factory CashCalendar.build({required DateTime now, required double cash, required Box incomes,
      required Iterable<Debt> debts}) {
    final last = DateTime(now.year, now.month + 1, 0).day;
    final events = <CashEvent>[];
    final unknown = <String>[];
    for (final debt in debts) {
      if (!debt.isDueThisMonth(now)) continue;
      events.add((day: math.max(now.day, debt.nextDue(now).day), title: debt.bankName,
          cents: -(debt.due * 100).round(), debt: debt));
    }
    for (final entry in Finance.incomeEntries(incomes, now.year, now.month)) {
      final item = entry.value;
      if (Finance.receivedIn(item, now.year, now.month)) continue;
      final cents = (Finance.incomeValue(incomes, item, now.year, now.month) * 100).round();
      if (cents == 0) continue;
      final day = item['incomeDay'];
      final title = (item['title'] ?? '').toString().trim();
      if (day is! int || day < now.day || day > 31) {
        unknown.add(title);
        continue;
      }
      events.add((day: math.min(day, last), title: title, cents: cents, debt: null));
    }
    events.sort((a, b) {
      final byDay = a.day.compareTo(b.day);
      if (byDay != 0) return byDay;
      // Without bank timestamps, reserve bills before same-day income.
      final bySign = a.cents.sign.compareTo(b.cents.sign);
      return bySign != 0 ? bySign : a.title.compareTo(b.title);
    });
    return CashCalendar._(now.day, (cash * 100).round(), events, unknown);
  }
}
