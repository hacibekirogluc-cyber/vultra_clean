import 'dart:math' as math;

import 'debt.dart';
import 'finance.dart';
import 'statement/statement_import.dart';

/// Known commitments, excluding unbilled purchases and future variable costs.
class PaymentMonth {
  PaymentMonth(this.month);
  final DateTime month;
  int _loan = 0;
  int _statement = 0;
  int _installments = 0;
  double get loans => _loan / 100;
  double get statements => _statement / 100;
  double get installments => _installments / 100;
  double get total => (_loan + _statement + _installments) / 100;
}

abstract final class PaymentPlan {
  static int _offset(DateTime start, DateTime date) =>
      12 * (date.year - start.year) + date.month - start.month;

  static DateTime? lastLoanMonth(Iterable<Debt> debts, DateTime now) {
    DateTime? last;
    for (final d in debts) {
      if (!d.isLoan || d.closedLoan || d.amount <= 0) continue;
      final remaining = d.totalMonths - d.paidMonths;
      if (remaining <= 0) continue;
      final end = DateTime(now.year, now.month + remaining - (d.isPaidThisMonth ? 0 : 1));
      if (last == null || end.isAfter(last)) last = end;
    }
    return last;
  }

  static List<PaymentMonth> upcoming(DateTime now, Iterable<Debt> debts, Iterable<dynamic> entries) {
    final months = List.generate(3, (i) => PaymentMonth(DateTime(now.year, now.month + i + 1)));
    final byCard = <String, List<Map>>{};
    for (final row in entries.whereType<Map>()) {
      final id = Finance.cardOf(row);
      if (id != null && row['installmentNo'] != null) (byCard[id] ??= []).add(row);
    }
    for (final d in debts) {
      if (d.closedLoan) continue;
      if (d.isLoan && d.amount > 0 && d.monthlyInstallment > 0) {
        // Work on a snapshot. An unpaid or partially paid current installment
        // is already included in this month's budget.
        var left = d.totalMonths - d.paidMonths;
        double balance = d.amount;
        final rate = d.loanMonthlyRate;
        if (!d.isPaidThisMonth) {
          left--;
          if (rate != null) {
            balance = Finance.cents(balance + Finance.remainingInterest(d.toJson()) - d.due);
          }
        }
        for (final month in months) {
          if (left <= 0 || balance <= 0) break;
          double payment = d.monthlyInstallment;
          if (rate != null) {
            final payoff = Finance.cents(balance + Finance.cents(balance * rate));
            payment = left == 1 ? payoff : math.min(payment, payoff);
            balance = Finance.cents(payoff - payment);
          }
          month._loan += (payment * 100).round();
          left--;
        }
      }
      final statement = d.statement;
      if (!d.isCard || statement == null) continue;
      final offset = _offset(now, statement.due);
      if (offset > 0 && offset <= months.length && d.amount > 0) {
        months[offset - 1]._statement += (d.amount * 100).round();
      }
      // Use the due month, not the month when the PDF was issued.
      final items = (byCard[d.id] ?? const <Map>[]).where((r) => r['statementId'] == statement.id);
      for (final (date, value) in futureInstallments(items, statement.due)) {
        final index = _offset(now, date) - 1;
        if (index >= 0 && index < months.length) months[index]._installments += (value * 100).round();
      }
    }
    return months;
  }
}
