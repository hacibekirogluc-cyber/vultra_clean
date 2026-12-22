import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive_flutter/hive_flutter.dart';
import 'package:timezone/timezone.dart' as tz;
import 'package:vultra_clean/alert_plan.dart';
import 'package:vultra_clean/debt.dart';
import 'package:vultra_clean/finance.dart';
import 'package:vultra_clean/l10n/labels.dart';

void main() {
  late Box incomes;
  setUp(() async {
    incomes = await Hive.openBox('incomes', bytes: Uint8List(0));
  });
  tearDown(Hive.close);
  Debt card(int day) => Debt(bankName: 'Demo', amount: 8000, payDay: day, type: DebtType.creditCard);
  tz.TZDateTime time(int day, int hour) => tz.TZDateTime(tz.UTC, 2027, 2, day, hour);
  List<PlannedAlert> plan(List<Debt> debts, {bool smart = true, bool premium = true, tz.TZDateTime? now}) =>
      planAlerts(now: now ?? time(5, 10), debts: debts, incomes: incomes, cash: 4000, smart: smart, premium: premium);
  Map<String, dynamic> salary(int day) => {'title': 'Secret', 'amount': 30000, 'incomeDay': day,
    'date': '2027-02-01', 'isRecurring': true};

  test('Ödeme, nakit açığı ve onaylanmamış gelir tekilleşir', () async {
    await incomes.addAll([salary(18), salary(18)]);
    final items = plan([card(15), card(15)]);
    expect(items.map((a) => a.kind), [AlertKind.gap, AlertKind.payment, AlertKind.income]);
    expect(items.map((a) => a.at), [time(14, 18), time(15, 10), time(19, 9)]);
    expect(items.map((a) => a.id).toSet(), hasLength(3));
    expect(plan([card(15), card(15)]).map((a) => a.id), items.map((a) => a.id));
    for (final alert in items) {
      expect(alert.copy(true).toString(), isNot(contains('Demo')));
      expect(alert.copy(false).toString(), isNot(contains('Secret')));
    }
  });

  test('Ödenen borç ve tahsil edilen gelir için eski uyarı kalmaz', () async {
    await incomes.add({...salary(18), 'receivedMonths': Finance.receiptMonths({}, 2027, 2, true)});
    final alerts = plan([card(15)..isPaidThisMonth = true]);
    expect(alerts.every((a) => a.kind == AlertKind.payment && a.at.month != 2), isTrue);
    expect(plan([card(15)..amount = 0]), isEmpty);
  });

  test('Premium ödeme hatırlatması ile akıllı uyarı tercihi bağımsızdır', () async {
    await incomes.add(salary(18));
    expect(plan([card(15)], smart: false).single.kind, AlertKind.payment);
    expect(plan([card(15)], premium: false).map((a) => a.kind), [AlertKind.gap, AlertKind.income]);
    expect(plan([card(15)], smart: false, premium: false), isEmpty);
  });

  test('Kısa ay ve takip eden ayın ilk sabahı', () async {
    await incomes.add(salary(31));
    final march = tz.TZDateTime(tz.UTC, 2027, 3, 1, 9);
    expect(plan([]).single.at, march);
    expect(plan([], now: time(29, 8)).first.at, march);
    expect(plan([], now: time(29, 10)).any((a) => a.at == march), isFalse);
    expect(plan([card(31)]).where((a) => a.kind == AlertKind.payment).first.at, time(28, 10));
  });

  test('Gelir ödemeden önce gelirse açık oluşmaz ve eski saat tekrarlanmaz', () async {
    await incomes.add(salary(10));
    expect(plan([card(15)]).any((a) => a.kind == AlertKind.gap), isFalse);
    expect(plan([], now: time(11, 10)), isEmpty);
  });

  test('Biten taksitler için plan yapılmaz', () {
    final loan = Debt(bankName: 'Demo', amount: 50, payDay: 15, type: DebtType.loan,
        monthlyInstallment: 50, totalMonths: 2, paidMonths: 2);
    expect(plan([loan]), isEmpty);
  });
}
