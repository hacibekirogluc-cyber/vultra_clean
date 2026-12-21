import 'package:flutter_test/flutter_test.dart';
import 'package:vultra_clean/debt.dart';
import 'package:vultra_clean/l10n/labels.dart';
import 'package:vultra_clean/payment_plan.dart';
import 'package:vultra_clean/widgets/month_summary.dart';

void main() {
  final now = DateTime(2026, 12, 18);
  Debt loan({int months = 3, double balance = 300, bool paid = false}) => Debt(
    bankName: 'Test', amount: balance, payDay: 28, type: DebtType.loan,
    totalMonths: months, monthlyInstallment: 100, isPaidThisMonth: paid,
  )..loanMonthlyRate = 0;
  Debt card() => Debt(id: 'x', bankName: 'Test', amount: 800, payDay: 4, type: DebtType.creditCard,
      statement: CardStatement(id: 'new', cut: DateTime(2026, 12, 24), due: DateTime(2027, 1, 4), debt: 800));
  Map row(String id, String owner) => {'card': owner, 'statementId': id, 'installmentNo': 2,
      'installmentOf': 4, 'installmentEach': 75.15};

  test('Ekstre ocakta, sonraki iki taksit şubat ve martta', () {
    final d = card();
    final months = PaymentPlan.upcoming(now, [d], [row('new', 'x'), row('old', 'x'), row('new', 'y')]);
    expect(months.first.month, DateTime(2027, 1));
    expect(months.map((m) => m.total), [800, 75.15, 75.15]);
    expect(MonthSplit.of(income: 1000, cashSpending: 0, debts: [d], now: now).left, 1000);
  });

  test('Ödenen taksit tekrar sayılmaz, son taksit kuruşa kadar kapanır', () {
    final d = loan(balance: 300.01, paid: true);
    final plan = PaymentPlan.upcoming(now, [d], []);
    expect(plan.map((m) => m.loans), [100, 100, 100.01]);
    expect(d.amount, 300.01);
    expect(d.paidMonths, 0);
  });

  test('Kısmi ödeme bu ayın kalan tutarıyla tamamlanır', () {
    final d = loan()..applyPayment(35);
    final split = MonthSplit.of(income: 300, cashSpending: 25, debts: [d], now: now);
    expect(split.left, 175);
    expect(split.segments, [6000, 6500, 17500]);
    expect(split.paid, 35);
    expect(split.due, 65);
    expect(PaymentPlan.upcoming(now, [d], []).map((m) => m.loans), [100, 100, 0]);
  });

  test('Faizli son taksit kalan anapara ve tek aylık faizi içerir', () {
    final d = loan(months: 2, balance: 190)..loanMonthlyRate = .05;
    expect(PaymentPlan.upcoming(now, [d], []).first.total, 104.48);
  });

  test('Bitiş tarihi en uzun açık krediye göre hesaplanır', () {
    final debts = [loan(months: 1, balance: 100), loan(months: 7, balance: 700),
      loan(months: 2, balance: 200, paid: true)];
    expect(PaymentPlan.lastLoanMonth(debts, now), DateTime(2027, 6));
    expect(PaymentPlan.lastLoanMonth([debts.first], now), DateTime(2026, 12));
    expect(PaymentPlan.lastLoanMonth([debts.last], now), DateTime(2027, 2));
  });

  test('Kapanan kredi nakit bütçesinde kalır, gelecek aylara taşınmaz', () {
    final d = loan(months: 1, balance: 100)..applyPayment(100, installment: true);
    expect(PaymentPlan.upcoming(now, [d], []).every((m) => m.total == 0), isTrue);
    expect(PaymentPlan.lastLoanMonth([d], now), isNull);
    expect(MonthSplit.of(income: 150, cashSpending: 30, debts: [d], now: now).left, 20);
  });

  test('Bütçe açığı bekleyen ödemeyi gizlemez', () {
    const split = MonthSplit(income: 100, spent: 35, paid: 50, due: 40);
    expect(split.left, -25);
    expect(split.segments, [8500, 4000, 0]);
  });

  test('Net iade kalan tutarı artırır, çubuk negatif olmaz', () {
    const split = MonthSplit(income: 200, spent: -30.25, paid: 10, due: 20);
    expect(split.left, 200.25);
    expect(split.segments, [0, 2000, 20025]);
  });
}
