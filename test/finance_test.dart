import 'package:flutter_test/flutter_test.dart';

import 'package:vultra_clean/categories.dart';
import 'package:vultra_clean/finance.dart';

void main() {
  group('Ek hesap faizi (TR)', () {
    test('aylık faize KKDF ve BSMV eklenir', () {
      final debt = {'type': 'Ek Hesap', 'amount': 6300, 'interestRate': 4.25};
      // 6.300 × %4,25 = 267,75 faiz; ×1,30 = 348,08
      expect(Finance.overdraftInterestOnly(debt), closeTo(267.75, 0.01));
      expect(Finance.overdraftMonthlyCost(debt), closeTo(348.08, 0.01));
      expect(Finance.monthlyDue(debt), closeTo(348.08, 0.01));
    });

    test('oran ya da kullanım yoksa faiz sıfır', () {
      expect(Finance.overdraftMonthlyCost({'type': 'Ek Hesap', 'amount': 5000}), 0);
      expect(Finance.overdraftMonthlyCost({'type': 'Ek Hesap', 'amount': 0, 'interestRate': 4}), 0);
    });
  });

  test('kredinin aylık ödemesi taksittir', () {
    expect(Finance.monthlyDue({'type': 'Kredi', 'amount': 50000, 'monthlyInstallment': 2500}), 2500);
  });

  group('Kategoriler', () {
    test('bilinmeyen kategori Diğer olur', () {
      expect(SpendCategories.of('yok').id, 'Diğer');
      expect(SpendCategories.of(null).id, 'Diğer');
    });

    test('maaş harcama eklerken seçilemez', () {
      expect(SpendCategories.pickable.any((c) => c.id == 'Maaş'), isFalse);
    });

    test('hizmet adından logo bulunur', () {
      expect(brandFor('Spotify Premium'), isNotNull);
      expect(brandFor('YouTube Music'), isNotNull);
      expect(brandFor('Market alışverişi'), isNull);
      expect(brandFor(''), isNull);
    });
  });
}
