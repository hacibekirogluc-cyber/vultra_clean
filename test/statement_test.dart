import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive_flutter/hive_flutter.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:vultra_clean/debt.dart';
import 'package:vultra_clean/finance.dart';
import 'package:vultra_clean/statement/merchants.dart';
import 'package:vultra_clean/statement/statement.dart';
import 'package:vultra_clean/statement/statement_import.dart';

// Buradaki bütün isim ve tutarlar uydurmadır.

StatementEntry buy(String title, int cents, String date, {String section = '', int? no, int? of, int? each}) => StatementEntry(
      title: title,
      cents: cents,
      kind: EntryKind.purchase,
      date: DateTime.parse(date),
      section: section,
      installmentNo: no,
      installmentOf: of,
      installmentEach: each,
    );

Statement sample({String cut = '2026-12-02', String due = '2026-12-12', List<StatementEntry>? entries}) {
  final list = entries ??
      [
        buy('MIGROS TICARET', 64250, '2026-11-20'),
        buy('OPET ORNEK', 145000, '2026-11-22'),
        buy('ZARA ORNEK', 152000, '2026-09-05', no: 3, of: 6, each: 152000),
        buy('MRK TIC LTD STI', 43000, '2026-11-25'),
        buy('TEKNOSA', 500000, '2026-11-10'),
        StatementEntry(title: 'TEKNOSA', cents: -500000, kind: EntryKind.refund, date: DateTime(2026, 11, 12)),
        const StatementEntry(title: 'FAIZ', cents: 10000, kind: EntryKind.interest),
        const StatementEntry(title: 'BSMV', cents: 3000, kind: EntryKind.interest),
        StatementEntry(title: 'ODEME', cents: -200000, kind: EntryKind.payment, date: DateTime(2026, 11, 10)),
        const StatementEntry(title: 'ONCEKI DONEM', cents: 300000, kind: EntryKind.carried),
      ];
  return Statement(
    bank: 'Garanti BBVA',
    last4: '0000',
    cut: DateTime.parse(cut),
    due: DateTime.parse(due),
    debt: list.fold(0, (s, e) => s + e.cents),
    limit: 4000000,
    minimum: 103450,
    rate: 3.5,
    entries: list,
  );
}

void main() {
  group('Kategori tahmini', () {
    test('bilinen işyerleri', () {
      expect(guessCategory('MIGROS TICARET'), 'Market');
      expect(guessCategory('OPET ORNEK'), 'Yakıt');
      expect(guessCategory('NETFLIX.COM'), 'Abonelik');
      expect(guessCategory('ORNEK ECZANESI'), 'Sağlık');
    });

    test('sözcük içindeki benzerlik yanıltmaz', () {
      expect(guessCategory('ORNEK MAGAZACILIK'), isNull);
    });

    test('kural yoksa ekstredeki grup kullanılır', () {
      expect(guessCategory('ORNEK LTD', section: 'Süpermarket'), 'Market');
      expect(guessCategory('ORNEK LTD'), isNull);
    });

    test('kullanıcının cevabı hatırlanır', () {
      final memory = {merchantKey('MRK TIC LTD STI 12 IZMIR'): 'Hediye'};
      expect(guessCategory('MRK TIC LTD STI 44 ANKARA', memory: memory), 'Hediye');
    });

    test('okunur işyeri adı', () {
      expect(prettyMerchant('MIGROS  TICARET'), 'Migros Ticaret');
      expect(prettyMerchant('IŞIK ÇİÇEK'), 'Işık Çiçek');
    });
  });

  group('Aktarma planı', () {
    test('iade edilen alışveriş çıkar, kategorisi bilinmeyen sorulur', () {
      final plan = StatementPlan.build(sample(), debts: [], existing: {});
      expect(plan.spending, hasLength(4));
      expect(plan.spending.any((s) => s.entry.title == 'TEKNOSA'), isFalse);
      expect(plan.unanswered.single.entry.title, 'MRK TIC LTD STI');
      expect(plan.interestCents, 13000);
      expect(plan.statement.difference, 0);
      expect(plan.alreadyImported, isFalse);
    });

    test('elle girilmiş aynı harcama bulunur, kategorisi korunur', () {
      final plan = StatementPlan.build(sample(), debts: [], existing: {
        7: {'amount': 642, 'category': 'Yemek', 'date': '2026-11-21T18:30:00.000'},
        8: {'amount': 642, 'category': 'Yemek', 'date': '2026-11-28T18:30:00.000'},
        9: {'amount': 1450, 'category': 'Yakıt', 'date': '2026-11-22T09:00:00.000', 'source': 'statement'},
      });
      final same = plan.spending.where((s) => s.duplicate != null).toList();
      expect(same, hasLength(1));
      expect(same.single.duplicateKey, 7);
      expect(same.single.category, 'Yemek');
      expect(same.single.willMerge, isFalse); // Kullanıcı seçmeden mevcut kayıt değişmez.
    });

    test('kart, son dört haneyle ya da hanesi boş aynı banka kartıyla eşleşir', () {
      Debt card(String id, String? last4) => Debt(id: id, bankName: 'Garanti BBVA', amount: 0, payDay: 1, type: 'Kredi Kartı', last4: last4);
      expect(StatementPlan.findCard(sample(), [card('a', null), card('b', '0000')])?.id, 'b');
      expect(StatementPlan.findCard(sample(), [card('c', '9999'), card('a', null)])?.id, 'a');
      expect(StatementPlan.findCard(sample(), [card('c', '9999')]), isNull);
      final ambiguous = StatementPlan.build(sample(), debts: [card('a', null), card('b', null)], existing: {});
      expect(ambiguous.ambiguousCard, isTrue);
      expect(ambiguous.canApply, isFalse);
    });
  });

  group('Deftere ekleme', () {
    final now = DateTime(2026, 12, 5);

    setUp(() async {
      SharedPreferences.setMockInitialValues({});
      await Hive.openBox('spending', bytes: Uint8List(0));
    });
    tearDown(Hive.close);

    Box box() => Hive.box('spending');

    test('harcamalar ve kart eklenir, geri alınca her şey eski haline döner', () async {
      final int manual = await box().add({'amount': 642, 'category': 'Market', 'note': 'Haftalık', 'date': '2026-11-20T18:30:00.000'});
      final plan = await StatementPlan.prepare(sample());
      plan.spending.singleWhere((s) => s.duplicateKey == manual).merge = true;
      final undo = await plan.apply(interestNote: 'Faiz', now: now);

      // 4 harcama (biri elle girilenle birleşti) + faiz
      expect(box().length, 5);
      expect(box().get(manual)['amount'], 642.5);
      expect(box().get(manual)['note'], 'Haftalık');
      expect(box().values.every((v) => Finance.cardOf(v) == undo.cardId), isTrue);

      final card = (await DebtStore.load()).single;
      expect(card.id, undo.cardId);
      expect(card.amount, sample().debt / 100);
      expect(card.limit, 40000);
      expect(card.minimumPayment, 1034.5);
      expect(card.payDay, 12);
      expect(card.isDueThisMonth(now), isTrue);

      // Süren taksit alışveriş gününe değil bu döneme yazılır.
      final installment = box().values.firstWhere((v) => v['installmentNo'] == 3);
      expect(Finance.dateOf(installment), DateTime(2026, 12, 2));
      expect(futureInstallments([installment as Map], DateTime(2026, 12, 2)), [
        (DateTime(2027, 1), 1520.0),
        (DateTime(2027, 2), 1520.0),
        (DateTime(2027, 3), 1520.0),
      ]);

      await undo.run();
      expect(box().length, 1);
      expect(box().get(manual)['amount'], 642);
      expect(await DebtStore.load(), isEmpty);
    });

    test('aynı ekstre iki kez yüklenince harcamalar çoğalmaz', () async {
      await (await StatementPlan.prepare(sample())).apply(interestNote: 'Faiz', now: now);
      final again = await StatementPlan.prepare(sample());
      expect(again.alreadyImported, isTrue);
      expect(again.canApply, isFalse);
      await expectLater(again.apply(interestNote: 'Faiz', now: now), throwsStateError);
      expect(box().length, 5);
      expect(await DebtStore.load(), hasLength(1));
    });

    test('toplamı tutmayan ekstre mevcut kayıtlara dokunmaz', () async {
      final original = sample();
      final invalid = Statement(bank: original.bank, last4: original.last4,
          cut: original.cut, due: original.due, debt: original.debt + 1,
          entries: original.entries);
      final key = await box().add({'amount': 123, 'category': 'Market'});
      final plan = await StatementPlan.prepare(invalid);
      expect(plan.canApply, isFalse);
      await expectLater(plan.apply(interestNote: 'Faiz', now: now), throwsStateError);
      expect(box().length, 1);
      expect(box().get(key)['amount'], 123);
      expect(await DebtStore.load(), isEmpty);
    });

    test('önizleme açıkken başka yerde yapılan aktarım ikinci kez yazılmaz', () async {
      final first = await StatementPlan.prepare(sample());
      final stale = await StatementPlan.prepare(sample());
      await first.apply(interestNote: 'Faiz', now: now);
      await expectLater(stale.apply(interestNote: 'Faiz', now: now), throwsStateError);
      expect(box().length, 5);
      expect(await DebtStore.load(), hasLength(1));
    });

    test('eski ekstre güncel borcu ezmez', () async {
      await (await StatementPlan.prepare(sample())).apply(interestNote: 'Faiz', now: now);
      final double debt = (await DebtStore.load()).single.amount;
      final old = sample(cut: '2026-11-02', due: '2026-11-12', entries: [buy('MIGROS ESKI', 10000, '2026-10-20')]);
      await (await StatementPlan.prepare(old)).apply(interestNote: 'Faiz', now: now);
      expect((await DebtStore.load()).single.amount, debt);
      expect(box().length, 6);
    });
  });
}
