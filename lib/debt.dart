import 'dart:convert';
import 'dart:math';

import 'finance.dart';
import 'l10n/labels.dart' show DebtType;
import 'market.dart';

/// Kart, kredi ya da ek hesap. `saved_debts` içindeki JSON'un karşılığı;
/// tanınmayan alanlar [_extra] ile aynen korunur.
class Debt {
  /// Kalıcı kimlik. Harcamalar karta bununla bağlanır ([Finance.cardOf]).
  String id;

  String bankName;
  double amount;
  double limit;
  double monthlyInstallment;
  int payDay;
  int statementDay;
  int lastPaymentOffset;
  String type;
  int totalMonths;
  int paidMonths;
  bool isPaidThisMonth;

  /// Bu ay yapılan ödeme. Kart ödenince borç sıfırlanır; ay sonu hesabı
  /// cepten çıkan parayı buradan bilir.
  double? paidAmount;

  /// ABD kredilerinde alt tür (personal, auto, mortgage, student); TR'de boş.
  String loanKind;

  /// Ek hesap faizi: TR'de aylık %, ABD'de yıllık APR %.
  double interestRate;

  /// Kart numarasının son dört hanesi (ekstreden).
  String? last4;

  /// Son yüklenen ekstrenin özeti; yoksa null.
  CardStatement? statement;

  final Map<String, dynamic> _extra;

  Debt({
    this.id = '',
    required this.bankName,
    required this.amount,
    this.limit = 0,
    this.monthlyInstallment = 0,
    required this.payDay,
    this.statementDay = 15,
    this.lastPaymentOffset = 10,
    required this.type,
    this.totalMonths = 1,
    this.paidMonths = 0,
    this.isPaidThisMonth = false,
    this.paidAmount,
    this.loanKind = '',
    this.interestRate = 0,
    this.last4,
    this.statement,
    Map<String, dynamic>? extra,
  }) : _extra = Map<String, dynamic>.from(extra ?? const {});

  factory Debt.fromJson(Map<String, dynamic> json) {
    double number(String key) => ((json[key] ?? 0) as num).toDouble();
    return Debt(
      id: (json['id'] ?? '').toString(),
      bankName: (json['bankName'] ?? '').toString(),
      amount: number('amount'),
      limit: number('limit'),
      monthlyInstallment: number('monthlyInstallment'),
      payDay: json['payDay'] ?? 1,
      statementDay: json['statementDay'] ?? 15,
      lastPaymentOffset: json['lastPaymentOffset'] ?? 10,
      type: json['type'] ?? DebtType.loan,
      totalMonths: json['totalMonths'] ?? 1,
      paidMonths: json['paidMonths'] ?? 0,
      isPaidThisMonth: json['isPaidThisMonth'] ?? false,
      paidAmount: (json['paidAmount'] as num?)?.toDouble(),
      loanKind: json['loanKind'] ?? '',
      interestRate: number('interestRate'),
      last4: json['last4'] as String?,
      statement: json['statement'] is Map ? CardStatement.fromJson(Map<String, dynamic>.from(json['statement'] as Map)) : null,
      extra: Map<String, dynamic>.from(json),
    );
  }

  Map<String, dynamic> toJson() {
    final json = <String, dynamic>{
      ..._extra,
      'bankName': bankName,
      'amount': amount,
      'limit': limit,
      'monthlyInstallment': monthlyInstallment,
      'payDay': payDay,
      'statementDay': statementDay,
      'lastPaymentOffset': lastPaymentOffset,
      'type': type,
      'totalMonths': totalMonths,
      'paidMonths': paidMonths,
      'isPaidThisMonth': isPaidThisMonth,
      'loanKind': loanKind,
      'interestRate': interestRate,
    };
    void optional(String key, Object? value) {
      if (value == null) {
        json.remove(key);
      } else {
        json[key] = value;
      }
    }

    optional('id', id.isEmpty ? null : id);
    optional('paidAmount', paidAmount);
    optional('last4', last4);
    optional('statement', statement?.toJson());
    return json;
  }

  bool get closedLoan => _extra['closedLoan'] == true;
  double? get loanMonthlyRate => (_extra['loanMonthlyRate'] as num?)?.toDouble();
  set loanMonthlyRate(double? value) => _extra['loanMonthlyRate'] = value;
  double? get paymentTarget => (_extra['paymentTarget'] as num?)?.toDouble();
  set paymentTarget(double? value) => _extra['paymentTarget'] = value;
  bool get isCard => type == DebtType.creditCard;
  bool get isLoan => type == DebtType.loan;
  bool get isOverdraft => type == DebtType.overdraft;

  /// Asgari ödeme:
  /// Ekstre yüklendiyse bankanın yazdığı tutar.
  /// TR kart: limit 100.000'e kadar %20, 200.000'in altında %30, üstünde %40.
  /// ABD kart: bakiyenin %2'si, en az 25$ (bakiye daha azsa bakiyenin tamamı).
  /// Ek hesap: bu ay işleyecek faiz.
  double get minimumPayment {
    if (isOverdraft) return Finance.overdraftMonthlyCost(toJson());
    if (!isCard) return amount;
    final target = (_extra['minimumTarget'] as num?)?.toDouble();
    if (target != null) return min(amount, max(0.0, Finance.cents(target - (paidAmount ?? 0))));
    final double? fromBank = statement?.minimum;
    if (fromBank != null) return min(fromBank, max(0.0, amount));
    if (MarketSettings.instance.isUS) return max(amount * 0.02, min(amount, 25.0));
    return amount * Finance.minimumRateTR(limit);
  }

  /// Bu ayın ödemesi yapılmadıysa ödenecek tutar.
  double get due => Finance.monthlyDue(toJson());

  /// Bir sonraki son ödeme günü. Ekstrenin tarihi geçmediyse odur; değilse
  /// içinde bulunulan ayın ödeme günü (ödendiyse gelecek ayınki).
  DateTime nextDue(DateTime now) {
    final DateTime? exact = statement?.due;
    final DateTime open = isPaidThisMonth ? DateTime(now.year, now.month + 1) : DateTime(now.year, now.month);
    if (exact != null && !exact.isBefore(open)) return exact;
    DateTime inMonth(int year, int month) => DateTime(year, month, payDay.clamp(1, DateTime(year, month + 1, 0).day));
    return isPaidThisMonth ? inMonth(now.year, now.month + 1) : inMonth(now.year, now.month);
  }

  /// Ödeme bu ay mı düşüyor ve hâlâ bekliyor mu.
  bool isDueThisMonth(DateTime now) {
    if (isPaidThisMonth || due <= 0) return false;
    final d = nextDue(now);
    return d.year == now.year && d.month == now.month;
  }

  /// Kalan tutara gelecek ay işleyecek yaklaşık faiz (KKDF ve BSMV dahil);
  /// oran bilinmiyorsa null.
  double? interestIfPaid(double payment) {
    final double? rate = statement?.rate;
    if (rate == null || rate <= 0) return null;
    return max(0.0, amount - payment) * rate / 100 * 1.30;
  }

  /// Kısmi ödeme kalan yükümlülüğü kapatmaz.
  bool applyPayment(double value, {bool installment = false, bool interestOnly = false}) {
    if (!value.isFinite || value <= 0 || closedLoan || isPaidThisMonth) return false;
    final interest = Finance.remainingInterest(toJson());
    final payment = Finance.cents(interestOnly ? value : min(value, amount + interest));
    if (payment <= 0) return false;
    if (isCard) _extra['minimumTarget'] ??= minimumPayment;
    final principal = interestOnly ? 0.0 : max(0.0, Finance.cents(payment - interest));
    paidAmount = Finance.cents((paidAmount ?? 0) + payment);
    amount = max(0.0, Finance.cents(amount - principal));
    if (isLoan) _extra['interestLeft'] = max(0.0, Finance.cents(interest - payment));
    _extra['paymentHistory'] = [
      ...?(_extra['paymentHistory'] as List?),
      {'date': DateTime.now().toIso8601String(), 'amount': payment, 'principal': principal},
    ];
    if (isLoan) {
      isPaidThisMonth = amount == 0 || (monthlyInstallment > 0 && paidAmount! >= monthlyInstallment);
      if (isPaidThisMonth && (installment || monthlyInstallment > 0)) paidMonths++;
      if (amount == 0 || (loanMonthlyRate == null && paidMonths >= totalMonths)) {
        amount = 0;
        _extra['closedLoan'] = true;
      }
      return closedLoan;
    }
    final minimumMet = isCard && paymentTarget == null &&
        ((_extra['minimumTarget'] as num?) ?? 0) > 0 && minimumPayment == 0;
    isPaidThisMonth = interestOnly || amount == 0 || minimumMet || (isCard && due == 0);
    return false;
  }
}

/// Yüklenen ekstrenin kartta saklanan özeti.
class CardStatement {
  const CardStatement({required this.id, required this.cut, required this.due, required this.debt, this.minimum, this.rate});

  /// Banka, kart ve kesim tarihinden oluşur; aynı ekstre iki kez yüklenirse tanınır.
  final String id;
  final DateTime cut;
  final DateTime due;
  final double debt;
  final double? minimum;

  /// Aylık akdi faiz (%).
  final double? rate;

  /// Kullanıcı ödeme gününü elle değiştirince.
  CardStatement withDueDay(int day) => CardStatement(
        id: id,
        cut: cut,
        due: DateTime(due.year, due.month, day.clamp(1, DateTime(due.year, due.month + 1, 0).day)),
        debt: debt,
        minimum: minimum,
        rate: rate,
      );

  factory CardStatement.fromJson(Map<String, dynamic> json) => CardStatement(
        id: json['id'].toString(),
        cut: DateTime.parse(json['cut'].toString()),
        due: DateTime.parse(json['due'].toString()),
        debt: (json['debt'] as num).toDouble(),
        minimum: (json['minimum'] as num?)?.toDouble(),
        rate: (json['rate'] as num?)?.toDouble(),
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'cut': cut.toIso8601String(),
        'due': due.toIso8601String(),
        'debt': debt,
        if (minimum != null) 'minimum': minimum,
        if (rate != null) 'rate': rate,
      };
}

/// Kayıtlı borçlar üzerinde tek adımlık işlemler.
abstract final class DebtStore {
  static Future<List<Debt>> load({bool includeClosed = false}) async => (await Finance.loadDebtMaps()).where((d) => includeClosed || d['closedLoan'] != true).map(Debt.fromJson).toList();

  static Future<void> save(List<Debt> debts) async {
    final rows = debts.map((d) => d.toJson()).toList();
    final ids = debts.map((d) => d.id).toSet();
    final stored = await Finance.loadDebtMaps();
    rows.addAll(stored.where((d) => d['closedLoan'] == true && !ids.contains(d['id'])));
    await Finance.saveDebtMaps(rows);
  }

  /// Ödemeyi kaydeder; geri almak için önceki halini döner ([undo]).
  static Future<List<Map<String, dynamic>>> pay(String id, double value, {bool installment = false, bool interestOnly = false}) async {
    final before = await Finance.loadDebtMaps();
    final debts = before.map(Debt.fromJson).toList();
    final int i = debts.indexWhere((d) => d.id == id);
    if (i < 0 || debts[i].closedLoan || debts[i].isPaidThisMonth) return [];
    final previousPaid = debts[i].paidAmount;
    debts[i].applyPayment(value, installment: installment, interestOnly: interestOnly);
    if (debts[i].paidAmount == previousPaid) return [];
    final updated = debts.map((d) => d.toJson()).toList();
    await Finance.saveDebtMaps(updated);
    return [{'previous': before[i], 'expected': updated[i]}];
  }

  static Future<void> undo(List<Map<String, dynamic>> before) async {
    if (before.length != 1 || before.first['expected'] is! Map) return;
    final expected = before.first['expected'] as Map;
    final rows = await Finance.loadDebtMaps();
    final i = rows.indexWhere((row) => row['id'] == expected['id']);
    if (i < 0 || jsonEncode(rows[i]) != jsonEncode(expected)) return;
    rows[i] = Map<String, dynamic>.from(before.first['previous'] as Map);
    await Finance.saveDebtMaps(rows);
  }
}
