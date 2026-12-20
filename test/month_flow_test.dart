import 'package:flutter_test/flutter_test.dart';
import 'package:vultra_clean/debt.dart';
import 'package:vultra_clean/finance.dart';
import 'package:vultra_clean/widgets/month_curve.dart';

void main() {
  test('ayın eğrisi ay sonunda kalanla aynı yerde biter', () {
    final now = DateTime(2026, 12, 20);
    final debts = [
      Debt(id: 'g', bankName: 'Garanti BBVA', amount: 14250, limit: 40000, payDay: 31, type: 'Kredi Kartı'),
      Debt(id: 'i', bankName: 'İş Bankası', amount: 127380, monthlyInstallment: 5790, payDay: 17, type: 'Kredi', totalMonths: 36, paidMonths: 14),
      Debt(id: 'a', bankName: 'Akbank', amount: 0, limit: 30000, payDay: 9, type: 'Kredi Kartı', isPaidThisMonth: true, paidAmount: 8910),
      Debt(id: 't', bankName: 'TEB', amount: 5000, limit: 12000, interestRate: 4.25, payDay: 28, type: 'Ek Hesap'),
    ];
    final spending = [
      {'category': 'Kahve', 'amount': 165, 'date': DateTime(2026, 12, 1).toIso8601String()},
      {'category': 'Market', 'amount': 5310.4, 'date': DateTime(2026, 12, 3).toIso8601String(), 'card': 'g'},
      {'category': 'Yemek', 'amount': 400, 'date': DateTime(2026, 12, 18).toIso8601String()},
    ];
    final flow = MonthFlow.of(income: 52000, spending: spending, debts: debts, now: now);
    final double end = Finance.monthEnd(income: 52000, cashSpending: 565, debts: debts.map((d) => d.toJson()), now: now);

    expect(flow.days, 31);
    expect(flow.values.first, 52000 - 0);
    expect(flow.values.last, closeTo(end, 0.001));
    // Ödenen kart ödeme gününde, geciken kredi bugün düşer; kartla yapılan harcama düşmez.
    expect(flow.payments.map((p) => p.day), [9, 20, 28, 31]);
    expect(flow.values[3], flow.values[2]);
    expect(flow.values[9], closeTo(52000 - 165 - 8910, 0.001));
  });
}
