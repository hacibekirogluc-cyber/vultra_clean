import 'dart:convert';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vultra_clean/statement/issuers.dart';
import 'package:vultra_clean/statement/statement.dart';
import 'package:vultra_clean/statement/statement_import.dart';
import 'package:vultra_clean/statement/statement_reader.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const channel = MethodChannel('vultra/statement');
  final messenger = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  late List<String> lines;
  setUp(() {
    lines = [
      'Akbank Axess', 'Kart No: 1111 **** **** 1234',
      'Hesap Kesim Tarihi: 14.12.2026', 'Son Ödeme Tarihi: 24.12.2026',
      'Dönem Borcu: 1.015,25 TL', 'Asgari Ödeme Tutarı: 210,00 TL',
      'Kart Limiti: 5.000,00 TL', 'Aylık Akdi Faiz Oranı: %3,58',
      'İşlem Tarihi Açıklama Tutar (TL)', 'Önceki Dönem Borcu 1.000,00',
      '01.12.2026 Kart Ödemesi -200,00', '02.12.2026 Test Market 1/3 Taksit 250,00',
      '03.12.2026 İade Deneme -40,00', 'Dönem Faizi 5,25', 'Toplam 1.015,25',
    ];
    messenger.setMockMethodCallHandler(channel, (call) async =>
      {'status':'ok', 'json':jsonEncode({'tableRows':lines})});
  });
  tearDown(() => messenger.setMockMethodCallHandler(channel, null));
  for (final variant in [
    ('Akbank Axess', 'Akbank', 'Dönem Borcu'),
    ('Türkiye İş Bankası Maximum', 'İş Bankası', 'Hesap Özeti Borcu'),
    ('Yapı Kredi World', 'Yapı Kredi', 'Toplam Dönem Borcu'),
    ('QNB Finansbank', 'QNB', 'Ekstre Borcu'),
  ]) {
    test('pick and unlock synthetic TL ${variant.$1}', () async {
      lines[0] = variant.$1;
      lines[4] = '${variant.$3}: 1.015,25 TL';
      final (status, result) = await StatementReader.pick();
      expect(status, ReadStatus.ok);
      final st = result!;
      expect(st.bank, variant.$2);
      expect(StatementIssuers.same(st.bank, variant.$1), isTrue);
      expect(st.last4, '1234');
      expect(st.difference, 0);
      expect(st.debt, 101525);
      expect(st.rate, 3.58);
      expect(st.minimum, 21000);
      expect(st.limit, 500000);
      expect(st.cut, DateTime(2026,12,14));
      expect(st.due, DateTime(2026,12,24));
      expect(st.entries.map((e)=>e.kind), [EntryKind.carried,EntryKind.payment,
        EntryKind.purchase,EntryKind.refund,EntryKind.interest]);
      expect(st.entries[2].title, 'Test Market');
      expect(st.entries[2].date, DateTime(2026,12,2));
      expect(st.entries[2].installmentNo, 1);
      expect(st.entries[2].installmentOf, 3);
      expect(st.entries[2].installmentEach, 25000);
      expect(StatementPlan.build(st, debts: [], existing: {}).canApply, isTrue);
      final again = (await StatementReader.unlock('synthetic')).$2!;
      expect(StatementPlan.build(again, debts: [], existing: {1:{'statementId':st.id}}).canApply, isFalse);
    });
  }
  test('bank aliases do not cross issuers or product names', () {
    expect(StatementIssuers.same('Garanti BBVA', 'Türkiye Garanti Bankası'), isTrue);
    expect(StatementIssuers.same('Yapı Kredi', 'YapıKredi'), isTrue);
    expect(StatementIssuers.same('QNB', 'Garanti BBVA'), isFalse);
    expect(StatementIssuers.same('İş Bankası', 'Maximum'), isFalse);
    expect(StatementIssuers.same('Akbank', 'Akbank QNB'), isFalse);
  });
  test('invalid dates are not normalized', () async {
    for (final date in ['31.11.2026','02/12-2026','15.12.2026']) {
      lines[11] = '$date Test Market 250,00';
      expect(await StatementReader.pick(), (ReadStatus.unknownBank, null));
    }
  });
  test('one cent difference is preview only', () async {
    lines[13] = 'Dönem Faizi 5,24';
    final st = (await StatementReader.pick()).$2!;
    expect(st.difference, -1);
    expect(StatementPlan.build(st, debts: [], existing: {}).canApply, isFalse);
  });
  test('unknown, mixed, malformed or ambiguous layouts are blocked', () async {
    final base = lines.toList();
    for (final change in {0:'Banka',1:'Kart No: 1234',3:'Son Ödeme Tarihi: 31.11.2026',
      4:'Dönem Borcu: 1.015,25 USD',5:'QNB',8:'İşlem Tarihi Açıklama Puan Tutar TL',
      10:'01.12.2026 Ödeme 200,00',11:'02.12.2026 Market 4/3 Taksit 250,00',
      12:'İade 40,00',13:'Bilinmeyen 5,25',14:'Toplam 9,00'}.entries) {
      lines = base.toList()..[change.key] = change.value;
      expect(await StatementReader.pick(), (ReadStatus.unknownBank, null), reason:change.value);
    }
  });
}
