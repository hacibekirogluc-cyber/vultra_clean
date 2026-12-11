import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive_flutter/hive_flutter.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:vultra_clean/account_data.dart';
import 'package:vultra_clean/finance.dart';

void main() {
  late Directory dir;

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('vultra_account_test');
    Hive.init(dir.path);
    for (final name in AccountData.boxes) {
      await Hive.openBox(name);
    }
    SharedPreferences.setMockInitialValues({});
  });

  tearDown(() async {
    await Hive.deleteFromDisk();
    await dir.delete(recursive: true);
  });

  test('başka hesapla girilince önceki hesabın verisi görünmez, geri dönünce gelir', () async {
    final prefs = await SharedPreferences.getInstance();

    await AccountData.switchTo('userA');
    await Hive.box('spending').add({'title': 'Market', 'amount': 250.0});
    await prefs.setString(Finance.debtsKey, '[{"bankName":"Garanti"}]');
    await prefs.setBool('onboarding_v2_seen', true);

    await AccountData.switchTo('userB');
    expect(Hive.box('spending').isEmpty, isTrue);
    expect(prefs.getString(Finance.debtsKey), isNull);
    expect(prefs.getBool('onboarding_v2_seen'), isTrue, reason: 'cihaz ayarı taşınmamalı');

    await Hive.box('incomes').add({'title': 'Maaş', 'amount': 1000.0});

    await AccountData.switchTo('userA');
    expect(Hive.box('spending').values.single['title'], 'Market');
    expect(Hive.box('incomes').isEmpty, isTrue);
    expect(prefs.getString(Finance.debtsKey), contains('Garanti'));

    await AccountData.switchTo('userB');
    expect(Hive.box('incomes').values.single['title'], 'Maaş');
    expect(Hive.box('spending').isEmpty, isTrue);
  });

  test('finansal verileri sıfırlama profili ve cihaz ayarlarını korur', () async {
    final prefs = await SharedPreferences.getInstance();
    await AccountData.switchTo('userA');
    await Hive.box('investments').add({'title': 'Altın', 'amount': 10.0});
    await prefs.setString(Finance.debtsKey, '[{"bankName":"Garanti"}]');
    await prefs.setString('user_name', 'Ayşe');
    await prefs.setString('market', 'tr');

    await AccountData.resetFinancialData();

    expect(Hive.box('investments').isEmpty, isTrue);
    expect(prefs.getString(Finance.debtsKey), isNull);
    expect(prefs.getString('user_name'), 'Ayşe');
    expect(prefs.getString('market'), 'tr');
  });

  test('varlık listesi ve toplam, önceki aylarda eklenen varlığı da içerir', () async {
    final box = Hive.box('investments');
    await box.add({'title': 'Altın', 'amount': 5.0, 'date': DateTime(2026, 10, 3).toIso8601String()});
    await box.add({'title': 'altın ', 'amount': 8.0, 'date': DateTime(2026, 11, 3).toIso8601String()});
    await box.add({'title': 'Dolar', 'amount': 100.0, 'date': DateTime(2027, 1, 3).toIso8601String()});

    final dec = Finance.currentAssets(box, 2026, 12);
    expect(dec.length, 1);
    expect(dec.single.value['amount'], 8.0);

    await Finance.deleteAsset(box, dec.single.key);
    expect(Finance.currentAssets(box, 2026, 12), isEmpty);
    expect(box.length, 1, reason: 'yalnızca Dolar kalmalı');
  });
}
