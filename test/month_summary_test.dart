import 'package:flutter_test/flutter_test.dart';
import 'package:vultra_clean/debt.dart';
import 'package:vultra_clean/finance.dart';
import 'package:vultra_clean/widgets/month_summary.dart';

void main() {
  final now = DateTime(2026, 12, 20);
  final debts = [
    Debt(id: 'g', bankName: 'Garanti BBVA', amount: 14250, limit: 40000, payDay: 31, type: 'Kredi Kartı'),
    Debt(id: 'i', bankName: 'İş Bankası', amount: 127380, monthlyInstallment: 5790, payDay: 17, type: 'Kredi', totalMonths: 36, paidMonths: 14),
    Debt(id: 'a', bankName: 'Akbank', amount: 0, limit: 30000, payDay: 9, type: 'Kredi Kartı', isPaidThisMonth: true, paidAmount: 8910),
    Debt(id: 't', bankName: 'TEB', amount: 5000, limit: 12000, interestRate: 4.25, payDay: 28, type: 'Ek Hesap'),
  ];

  test('ayın hesabı ay sonunda kalanla aynı tutarda kapanır', () {
    final split = MonthSplit.of(income: 52000, cashSpending: 565, debts: debts, now: now);
    final double end = Finance.monthEnd(income: 52000, cashSpending: 565, debts: debts.map((d) => d.toJson()), now: now);
    final double teb = Finance.overdraftMonthlyCost(debts.last.toJson());

    expect(split.spent, 565);
    expect(split.paid, closeTo(8910, 0.001));
    // Geciken kredi taksiti, kart borcu ve ek hesap faizi daha ödenecek.
    expect(split.due, closeTo(5790 + 14250 + teb, 0.001));
    expect(split.left, closeTo(end, 0.001));
  });

  test('borç yoksa gelirin tamamı kalır', () {
    final split = MonthSplit.of(income: 30000, cashSpending: 0, debts: const [], now: now);
    expect(split.paid, 0);
    expect(split.due, 0);
    expect(split.left, 30000);
  });
}
