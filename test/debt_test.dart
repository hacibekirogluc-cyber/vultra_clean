import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive_flutter/hive_flutter.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:vultra_clean/debt.dart';
import 'package:vultra_clean/finance.dart';

void main() {
  final now = DateTime(2026, 12, 9);

  Debt card({double amount = 10000, double limit = 40000, bool paid = false, double? paidAmount, CardStatement? statement}) => Debt(
        id: 'k',
        bankName: 'Garanti BBVA',
        amount: amount,
        limit: limit,
        payDay: 12,
        type: 'Kredi Kartı',
        isPaidThisMonth: paid,
        paidAmount: paidAmount,
        statement: statement,
      );

  CardStatement statement(DateTime due) =>
      CardStatement(id: 's', cut: due.subtract(const Duration(days: 10)), due: due, debt: 10000, minimum: 2500, rate: 3);

  group('Asgari ödeme (TR)', () {
    test('limite göre kademeli', () {
      expect(card(limit: 100000).minimumPayment, 2000);
      expect(card(limit: 150000).minimumPayment, 3000);
      expect(card(limit: 200000).minimumPayment, 4000);
    });

    test('ekstre varsa bankanın tutarı, borçtan fazla olamaz', () {
      expect(card(statement: statement(DateTime(2026, 12, 12))).minimumPayment, 2500);
      expect(card(amount: 900, statement: statement(DateTime(2026, 12, 12))).minimumPayment, 900);
    });
  });

  group('Ay sonunda kalan', () {
    double left(Debt d) => Finance.monthEnd(income: 50000, cashSpending: 0, debts: [d.toJson()], now: now);

    test('kart ödenince kalan değişmez', () {
      final d = card();
      expect(left(d), 40000);
      d.applyPayment(10000);
      expect(d.amount, 0);
      expect(left(d), 40000);
    });

    test('asgari ödenince yalnızca ödenen düşer', () {
      final d = card()..applyPayment(2000);
      expect(d.amount, 8000);
      expect(left(d), 48000);
    });

    test('son ödemesi gelecek ay olan ekstre bu aydan düşmez', () {
      expect(left(card(statement: statement(DateTime(2027, 1, 5)))), 50000);
    });

    test('kartla yapılan harcama ayrı sayılır', () async {
      final box = await Hive.openBox('split', bytes: Uint8List(0));
      await box.addAll([
        {'amount': 300, 'date': '2026-12-03'},
        {'amount': 700, 'date': '2026-12-04', 'card': 'k'},
        {'amount': 900, 'date': '2026-11-30'},
      ]);
      expect(Finance.monthSpendingSplit(box, 2026, 12), (cash: 300.0, card: 700.0));
      expect(Finance.monthSpending(box, 2026, 12), 1000);
      await Hive.close();
    });
  });

  group('Ödeme', () {
    test('son taksit ödenince kredi biter', () {
      final loan = Debt(bankName: 'Ziraat', amount: 500, monthlyInstallment: 500, payDay: 5, type: 'Kredi', totalMonths: 12, paidMonths: 11);
      expect(loan.applyPayment(500, installment: true), isTrue);
    });

    test('ek hesapta faiz ödemek borcu azaltmaz', () {
      final kmh = Debt(bankName: 'TEB', amount: 5000, interestRate: 4, payDay: 1, type: 'Ek Hesap');
      expect(kmh.applyPayment(260, interestOnly: true), isFalse);
      expect(kmh.amount, 5000);
      expect(kmh.paidAmount, 260);
    });

    test('ödendikten sonra sıradaki gün gelecek aydır', () {
      final d = card(statement: statement(DateTime(2026, 12, 12)));
      expect(d.nextDue(now), DateTime(2026, 12, 12));
      d.applyPayment(10000);
      expect(d.nextDue(now), DateTime(2027, 1, 12));
    });

    test('kayıttan ödenir ve geri alınır', () async {
      SharedPreferences.setMockInitialValues({});
      await DebtStore.save([card()]);
      final before = await DebtStore.pay('k', 10000);
      expect((await DebtStore.load()).single.isPaidThisMonth, isTrue);
      await DebtStore.undo(before);
      final d = (await DebtStore.load()).single;
      expect(d.isPaidThisMonth, isFalse);
      expect(d.amount, 10000);
    });
  });

  test('kimliği olmayan eski kayıtlar kimlik alır ve korur', () async {
    SharedPreferences.setMockInitialValues({Finance.debtsKey: '[{"bankName":"Akbank","amount":5,"type":"Kredi Kartı","payDay":3,"ozel":"x"}]'});
    final first = (await DebtStore.load()).single;
    expect(first.id, isNotEmpty);
    expect((await DebtStore.load()).single.id, first.id);
    expect(first.toJson()['ozel'], 'x');
  });
}
