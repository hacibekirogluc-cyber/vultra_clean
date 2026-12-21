import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive_flutter/hive_flutter.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:vultra_clean/debt.dart';
import 'package:vultra_clean/finance.dart';
import 'package:vultra_clean/statement/issuers.dart';
import 'package:vultra_clean/statement/statement.dart';
import 'package:vultra_clean/statement/statement_import.dart';

void main() {
  final now = DateTime(2026, 12, 21);
  Statement bill(List<StatementEntry> rows, {int month = 12}) => Statement(
    bank: 'Garanti BBVA', last4: '0000', cut: DateTime(2026, month, 20),
    due: DateTime(2026, month, 28), debt: rows.fold<int>(0, (s, e) => s + e.cents), entries: rows,
  );
  StatementEntry purchase({int month = 12, String name = 'MIGROS'}) => StatementEntry(
    title: name, cents: 10000, kind: EntryKind.purchase, date: DateTime(2026, month, 1),
  );
  StatementEntry refund(int cents, {String name = 'MIGROS'}) => StatementEntry(
    title: name, cents: -cents, kind: EntryKind.refund, date: DateTime(2026, 12, 2),
  );
  Future<ImportUndo> save(StatementPlan plan) => plan.apply(interestNote: 'Faiz', now: now);
  Box box() => Hive.box('spending');
  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await Hive.openBox('spending', bytes: Uint8List(0));
  });
  tearDown(Hive.close);

  test('Kısmi iadeler net kart harcamasına girer, nakdi etkilemez', () async {
    final plan = await StatementPlan.prepare(bill([purchase(), refund(1001), refund(2000)]));
    expect(plan.netSpendingCents, 6999);
    await save(plan);
    final totals = Finance.monthSpendingSplit(box(), 2026, 12);
    expect(totals.cash, 0);
    expect(totals.card, closeTo(69.99, .0001));
    expect((await DebtStore.load()).single.amount, 69.99);
    expect(box().values.where((e) => e['refund'] == true), hasLength(2));
  });

  test('Farklı aylardaki alışveriş ve iade kendi aylarında kalır', () async {
    await save(await StatementPlan.prepare(bill([purchase(month: 11), refund(10000)])));
    expect(Finance.monthSpending(box(), 2026, 11), 100);
    expect(Finance.monthSpending(box(), 2026, 12), -100);
  });

  test('Benzer şube adları kesin iptal sayılmaz', () async {
    final plan = await StatementPlan.prepare(bill([
      purchase(name: 'MARKET MAGAZA 1'), refund(10000, name: 'MARKET MAGAZA 2'),
    ]));
    expect(plan.spending, hasLength(2));
  });

  test('İptal dışında satırı olmayan eski ekstre tekrar alınmaz', () async {
    final old = bill([purchase(month: 11), StatementEntry(title: 'MIGROS', cents: -10000, kind: EntryKind.refund, date: DateTime(2026, 11, 2))], month: 11);
    await save(await StatementPlan.prepare(old));
    expect(box().isEmpty, isTrue);
    await save(await StatementPlan.prepare(bill([purchase()])));
    expect((await StatementPlan.prepare(old)).alreadyImported, isTrue);
  });

  test('Aynı anda iki aktarım tek kayıt oluşturur', () async {
    final plan = await StatementPlan.prepare(bill([purchase()]));
    final first = save(plan);
    await expectLater(save(plan), throwsStateError);
    await first;
    expect(box().length, 1);
  });

  test('Önizlemeden sonra değişen manuel harcama ezilmez', () async {
    final key = await box().add({'date': '2026-12-01', 'amount': 100});
    final plan = await StatementPlan.prepare(bill([purchase()]));
    plan.spending.single.merge = true;
    await box().put(key, {'date': '2026-12-01', 'amount': 125});
    await expectLater(save(plan), throwsStateError);
    expect(box().get(key)['amount'], 125);
    expect(await DebtStore.load(), isEmpty);
  });

  test('Aktarımdan sonra yapılan ödeme geri alma ile silinmez', () async {
    final undo = await save(await StatementPlan.prepare(bill([purchase()])));
    await DebtStore.pay(undo.cardId, 10);
    expect(await undo.run(), isFalse);
    expect((await DebtStore.load()).single.amount, 90);
    expect(box().length, 1);
  });

  test('Geri al sonradan eklenen diğer hesabı korur', () async {
    final undo = await save(await StatementPlan.prepare(bill([purchase()])));
    final rows = await Finance.loadDebtMaps();
    rows.add({'id': 'other', 'amount': 75});
    await Finance.saveDebtMaps(rows);
    expect(await undo.run(), isTrue);
    expect((await Finance.loadDebtMaps()).single['id'], 'other');
    expect(box().isEmpty, isTrue);
  });

  test('Eksik taksit bilgisiyle kayıt yapılmaz', () async {
    final plan = await StatementPlan.prepare(bill([
      const StatementEntry(title: 'A', cents: 100, kind: EntryKind.purchase, installmentNo: 2),
    ]));
    expect(plan.forecast, isEmpty);
    await expectLater(save(plan), throwsStateError);
    expect(box().isEmpty, isTrue);
  });

  test('Önizleme yeni yılda kalan taksitleri kuruşla toplar', () async {
    final plan = await StatementPlan.prepare(bill([
      for (final cents in [10, 20])
        StatementEntry(title: 'A', cents: cents, kind: EntryKind.purchase,
            installmentNo: 2, installmentOf: 4, installmentEach: cents),
    ]));
    expect(plan.forecast, [(DateTime(2027, 1), .30), (DateTime(2027, 2), .30)]);
    expect(plan.netSpendingCents, 30);
  });

  test('Bilinmeyen işlem türü harcama sayılmaz', () {
    expect(() => StatementEntry.fromJson({'title': 'X', 'kind': 'other', 'cents': 100}), throwsStateError);
  });

  test('Banka adı tam sözcükle eşleşir, benzer adla yanlış kart seçilmez', () {
    expect(StatementIssuers.same('Garanti BBVA', 'Garanti • Bonus'), isTrue);
    expect(StatementIssuers.same('Garanti BBVA', 'Garantili Kart'), isFalse);
    expect(StatementIssuers.same('Türkiye A', 'Türkiye B'), isFalse);
    expect(StatementIssuers.supports('Tanımsız Banka'), isFalse);
  });

  test('Elle girilmiş ve iade edilmiş harcama kullanıcı onayıyla dengelenir', () async {
    final key = await box().add({'date': '2026-12-01', 'amount': 100, 'note': 'Test'});
    final plan = await StatementPlan.prepare(bill([purchase(), refund(10000)]));
    plan.spending.singleWhere((s) => s.duplicateKey == key).merge = true;
    final undo = await save(plan);
    expect(Finance.monthSpending(box(), 2026, 12), 0);
    expect(await undo.run(), isTrue);
    expect(box().length, 1);
    expect(box().get(key)['note'], 'Test');
  });
}
