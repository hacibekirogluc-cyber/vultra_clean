import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive_flutter/hive_flutter.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:timezone/timezone.dart' as tz;
import 'package:vultra_clean/debt.dart';
import 'package:vultra_clean/finance.dart';
import 'package:vultra_clean/l10n/labels.dart' show DebtType;
import 'package:vultra_clean/notification_service.dart';
import 'package:vultra_clean/widgets/month_summary.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final now = DateTime(2026, 12, 21);
  Debt card() => Debt(id: 'a', bankName: 'Test', type: DebtType.creditCard,
      payDay: 24, amount: 24500, limit: 50000)..paymentTarget = 4000;

  test('Kısmi ödeme sonrası bekleyen ve bütçe aynı planı izler', () {
    final debt = card();
    expect(debt.due, 4000);
    debt.applyPayment(2500);
    final saved = Debt.fromJson(debt.toJson());
    expect(saved.amount, 22000);
    expect(saved.due, 1500);
    expect(saved.isDueThisMonth(now), isTrue);
    final split = MonthSplit.of(income: 50000, cashSpending: 20000, debts: [saved], now: now);
    expect(split.paid, 2500);
    expect(split.due, 1500);
    expect(split.left, 26000);
    saved.applyPayment(1500);
    expect(saved.isDueThisMonth(now), isFalse);
    expect(saved.amount, 20500);
    expect(Finance.monthlyOutflow(saved.toJson(), now), 4000);
  });

  test('Ödeme hedefi olmayan eski kart tam borcu kullanır', () {
    final debt = card()..paymentTarget = null;
    debt.applyPayment(1000);
    expect(debt.due, 23500);
    expect(Finance.monthlyOutflow(debt.toJson(), now), 24500);
  });

  test('Hedef yoksa asgari iki ödemeyle tamamlanabilir', () {
    final debt = card()..paymentTarget = null;
    final minimum = debt.minimumPayment;
    debt.applyPayment(1000);
    expect(debt.isPaidThisMonth, isFalse);
    debt.applyPayment(minimum - 1000);
    expect(debt.isPaidThisMonth, isTrue);
    expect(Finance.monthlyOutflow(debt.toJson(), now), minimum);
  });

  test('Faizsiz kredide eşit taksit', () {
    expect(Finance.installmentFor(12000, 0, 12), 1000);
  });

  test('Faiz, kısmi ödeme ve son taksit yuvarlaması', () {
    final payment = Finance.installmentFor(10000, .03, 12);
    expect(payment, 1004.62);
    var debt = Debt(bankName: 'Test', amount: 10000, payDay: 10,
        type: DebtType.loan, totalMonths: 12, monthlyInstallment: payment)
      ..loanMonthlyRate = .03;
    debt.applyPayment(100);
    expect(debt.amount, 10000);
    expect(debt.due, 904.62);
    for (var i = 1; i <= 12; i++) {
      debt.applyPayment(debt.due, installment: true);
      if (i == 1) expect(debt.amount, 9295.38);
      expect(debt.paidMonths, i);
      expect(debt.closedLoan, i == 12);
      final data = debt.toJson()..remove('paidAmount')..remove('interestLeft')..['isPaidThisMonth'] = false;
      debt = Debt.fromJson(data);
    }
    expect(debt.amount, 0);
  });

  test('Kapanan kredi bütçede kalır ve geri alınabilir', () async {
    SharedPreferences.setMockInitialValues({});
    final loan = Debt(id: 'b', bankName: 'Test', amount: 4000, payDay: 10,
        type: DebtType.loan, monthlyInstallment: 4000);
    await DebtStore.save([loan]);
    final before = await DebtStore.pay('b', 4000, installment: true);
    expect(await DebtStore.load(), isEmpty);
    await DebtStore.save([card()]);
    final all = await Finance.loadDebtMaps();
    expect(all.length, 2);
    expect(Finance.monthEnd(income: 50000, cashSpending: 24000, debts: all, now: now), 18000);
    await DebtStore.undo(before);
    final restored = await DebtStore.load();
    expect(restored.length, 2);
    expect(restored.firstWhere((d) => d.id == 'b').amount, 4000);
  });

  test('31 Aralık geliri ve varlığı dahil, 1 Ocak hariç', () async {
    final box = await Hive.openBox('month_boundary', bytes: Uint8List(0));
    addTearDown(Hive.close);
    for (final day in ['2026-12-31', '2027-01-01']) {
      await box.add({'date': day, 'amount': 5000, 'title': day, 'isRecurring': true});
    }
    expect(Finance.monthlyNetIncome(box, 2026, 12), 5000);
    expect(Finance.currentAssets(box, 2026, 12).length, 1);
  });

  test('31 gün ve artık yıl hatırlatması', () {
    final jan = tz.TZDateTime(tz.UTC, 2028, 1, 10);
    expect(NotificationService.nextReminder(jan, 31, false, null).day, 31);
    expect(NotificationService.nextReminder(jan, 31, true, null).day, 29);
  });
}
