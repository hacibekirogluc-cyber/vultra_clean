import 'package:flutter_test/flutter_test.dart';

import 'package:vultra_clean/main.dart';

void main() {
  group('Debt JSON', () {
    test('toJson ve fromJson veriyi kaybetmeden döner', () {
      final debt = Debt(
        bankName: 'Garanti',
        amount: 12500.5,
        type: 'Kredi Kartı',
        payDay: 15,
        monthlyInstallment: 1250,
        isPaidThisMonth: true,
      );

      final copy = Debt.fromJson(debt.toJson());

      expect(copy.bankName, 'Garanti');
      expect(copy.amount, 12500.5);
      expect(copy.type, 'Kredi Kartı');
      expect(copy.payDay, 15);
      expect(copy.monthlyInstallment, 1250);
      expect(copy.isPaidThisMonth, isTrue);
    });

    test('tam sayı olarak kaydedilmiş tutarları okur', () {
      final copy = Debt.fromJson({
        'bankName': 'Ziraat',
        'amount': 3000,
        'type': 'Kredi',
        'payDay': 1,
        'monthlyInstallment': 500,
      });

      expect(copy.amount, 3000.0);
      expect(copy.isPaidThisMonth, isFalse);
    });

    test('banka ekranının ek alanlarını kaydederken korur', () {
      final copy = Debt.fromJson({
        'bankName': 'Chase',
        'amount': 900,
        'type': 'Kredi',
        'payDay': 5,
        'monthlyInstallment': 120,
        'limit': 5000.0,
        'totalMonths': 36,
        'paidMonths': 4,
        'loanKind': 'auto',
      });
      copy.amount = 780;
      copy.isPaidThisMonth = true;

      final json = copy.toJson();
      expect(json['amount'], 780);
      expect(json['isPaidThisMonth'], isTrue);
      expect(json['totalMonths'], 36);
      expect(json['paidMonths'], 4);
      expect(json['loanKind'], 'auto');
    });
  });
}
