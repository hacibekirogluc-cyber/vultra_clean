import 'dart:convert';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:hive_flutter/hive_flutter.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'currency_service.dart';
import 'l10n/labels.dart' show DebtType;
import 'market.dart';
import 'notification_service.dart';

/// Ekranlar arası ortak hesaplar. Plan, Ana sayfa ve Analiz aynı sonucu
/// görsün diye gelir/varlık/borç hesapları burada tek yerde durur.
abstract final class Finance {
  /// Borçlar her kaydedildiğinde artar; açık ekranlar dinleyip yeniden okur
  /// (sekmeler artık bellekte kaldığı için tek başına yeniden kurulmazlar).
  static final ValueNotifier<int> debtsRevision = ValueNotifier(0);

  static const String debtsKey = 'saved_debts';

  /// Kayıtlı borçların ham JSON listesi.
  static Future<List<Map<String, dynamic>>> loadDebtMaps() async {
    final prefs = await SharedPreferences.getInstance();
    final String? raw = prefs.getString(debtsKey);
    if (raw == null || raw.isEmpty) return [];
    final debts = (jsonDecode(raw) as List).map((e) => Map<String, dynamic>.from(e as Map)).toList();
    // Eski kayıtlarda kimlik yoktu; harcamalar karta bağlanabilsin diye bir kez verilir.
    if (_ensureIds(debts)) await prefs.setString(debtsKey, jsonEncode(debts));
    return debts;
  }

  /// Kimliği olmayan borçlara kimlik verir; değişiklik olduysa true.
  static bool _ensureIds(List<Map<String, dynamic>> debts) {
    bool changed = false;
    final int stamp = DateTime.now().microsecondsSinceEpoch;
    for (int i = 0; i < debts.length; i++) {
      if ((debts[i]['id'] ?? '').toString().isEmpty) {
        debts[i]['id'] = 'd$stamp$i';
        changed = true;
      }
    }
    return changed;
  }

  /// Borçları kaydeder, hatırlatmaları günceller, ekranlara haber verir.
  static Future<void> saveDebtMaps(List<Map<String, dynamic>> debts) async {
    final prefs = await SharedPreferences.getInstance();
    _ensureIds(debts);
    await prefs.setString(debtsKey, jsonEncode(debts));
    NotificationService.syncPaymentReminders();
    debtsRevision.value++;
  }

  // Freeze each opening balance before resetting paidAmount. Store integer
  // minor units, scoped by currency. Overrides never rewrite prior months.
  static String _openingKey(DateTime date) =>
      'opening.${MarketSettings.instance.currencyCode}.${date.year * 100 + date.month}';

  static double opening(DateTime date) =>
      (Hive.box('settings').get(_openingKey(date), defaultValue: 0) as int) / 100;

  static Future<void> setOpening(DateTime date, double amount) =>
      Hive.box('settings').put(_openingKey(date), (amount * 100).round());

  static Future<void> _carry(DateTime previous, DateTime current, List<Map<String, dynamic>> debts) async {
    final settings = Hive.box('settings');
    if (!settings.containsKey(_openingKey(previous))) {
      // First upgrade: no reliable starting balance for historical months.
      if (!settings.containsKey(_openingKey(current))) await setOpening(current, 0);
      return;
    }
    for (var date = previous; date.isBefore(current); date = DateTime(date.year, date.month + 1)) {
      final next = DateTime(date.year, date.month + 1);
      if (settings.containsKey(_openingKey(next))) continue;
      final income = incomeStatus(Hive.box('incomes'), date.year, date.month);
      final spending = monthSpendingSplit(Hive.box('spending'), date.year, date.month);
      // A missed month has no active payment flags. Payment history records
      // the same transfers, so never add it to the monthly total again.
      final paid = date == previous ? debts.fold<double>(0, (sum, debt) =>
          sum + ((debt['paidAmount'] as num?)?.toDouble() ??
              (debt['isPaidThisMonth'] == true ? monthlyOutflow(debt, date) : 0.0))) : 0.0;
      await setOpening(next, opening(date) + income.received - spending.cash - paid);
    }
  }

  /// Yeni aya girildiyse "bu ay ödendi" işaretlerini sıfırlar.
  static Future<void> resetMonthlyIfNeeded({DateTime? at}) async {
    final prefs = await SharedPreferences.getInstance();
    final now = at ?? DateTime.now();
    final int lastMonth = prefs.getInt('last_update_month') ?? now.month;
    final int lastYear = prefs.getInt('last_update_year') ?? now.year;
    final previous = DateTime(lastYear, lastMonth);
    final current = DateTime(now.year, now.month);
    if (current.isBefore(previous)) return;
    if (lastMonth == now.month && lastYear == now.year) {
      if (Hive.isBoxOpen('settings') && !Hive.box('settings').containsKey(_openingKey(current))) {
        await setOpening(current, 0);
      }
      await prefs.setInt('last_update_month', now.month);
      await prefs.setInt('last_update_year', now.year);
      return;
    }
    final debts = await loadDebtMaps();
    if (Hive.isBoxOpen('settings') && Hive.isBoxOpen('incomes') && Hive.isBoxOpen('spending')) {
      await _carry(previous, current, debts);
    }
    for (final d in debts) {
      d['isPaidThisMonth'] = false;
      d.remove('paidAmount');
      d.remove('paymentTarget');
      d.remove('minimumTarget');
      d.remove('interestLeft');
    }
    if (debts.isNotEmpty) await saveDebtMaps(debts);
    await prefs.setInt('last_update_year', now.year);
    await prefs.setInt('last_update_month', now.month);
    if (debts.isEmpty) debtsRevision.value++;
  }

  // --- GELİR ---------------------------------------------------------------

  // Receipt status belongs to a single occurrence, not to the whole series.
  // Legacy records have no evidence of receipt, so remain planned.
  static bool receivedIn(Map item, int year, int month) {
    final dates = item['receivedMonths'];
    return dates is List && dates.contains(year * 100 + month);
  }

  static List<int> receiptMonths(Map item, int year, int month, bool received) {
    final dates = item['receivedMonths'];
    final months = <int>{if (dates is List) ...dates.whereType<int>()};
    final period = year * 100 + month;
    if (received) {
      months.add(period);
    } else {
      months.remove(period);
    }
    return months.toList()..sort();
  }

  static bool _activeIncome(Map item, int year, int month) {
    final date = DateTime.tryParse(item['date'].toString());
    if (date == null) return false;
    return item['isRecurring'] == true
        ? date.isBefore(DateTime(year, month + 1))
        : date.year == year && date.month == month;
  }

  // Keep the existing rule: only the latest applicable gross salary counts.
  static MapEntry<dynamic, Map>? _grossEntry(Box box, int year, int month) {
    MapEntry<dynamic, Map>? latest;
    DateTime? start;
    for (final key in box.keys) {
      final item = box.get(key);
      if (item is! Map || item['isGross'] != true || !_activeIncome(item, year, month)) continue;
      final date = DateTime.parse(item['date'].toString());
      if (start == null || !date.isBefore(start)) {
        latest = MapEntry(key, item);
        start = date;
      }
    }
    return latest;
  }

  static double grossForMonth(Box incomeBox, int month, int year) =>
      double.tryParse(_grossEntry(incomeBox, year, month)?.value['grossAmount'].toString() ?? '') ?? 0;

  static Iterable<MapEntry<dynamic, Map>> incomeEntries(Box box, int year, int month) sync* {
    final grossKey = _grossEntry(box, year, month)?.key;
    for (final key in box.keys) {
      final item = box.get(key);
      if (item is! Map || !_activeIncome(item, year, month)) continue;
      if (item['isGross'] == true && key != grossKey) continue;
      yield MapEntry(key, item);
    }
  }

  static double incomeValue(Box box, Map item, int year, int month) {
    if (item['isGross'] != true) return double.tryParse(item['amount'].toString()) ?? 0;
    final gross = double.tryParse(item['grossAmount'].toString()) ?? 0;
    return netSalaryTR(box, gross, month, year);
  }

  static ({double planned, double received, double pending}) incomeStatus(Box box, int year, int month) {
    double planned = 0, received = 0;
    for (final entry in incomeEntries(box, year, month)) {
      final amount = incomeValue(box, entry.value, year, month);
      planned += amount;
      if (receivedIn(entry.value, year, month)) received += amount;
    }
    return (planned: planned, received: cents(received), pending: cents(planned - received));
  }

  static double monthlyNetIncome(Box incomeBox, int year, int month) =>
      incomeStatus(incomeBox, year, month).planned;

  // --- TR MAAŞ VERGİSİ (yalnızca Türkiye pazarında kullanılır) --------------

  static const List<double> _brackets = [190000, 430000, 1280000, 4000000];
  static const List<double> _rates = [0.15, 0.20, 0.27, 0.35, 0.40];
  static const double _minGross = 33030.04;
  static const double _sgkCeiling = 247725.30;

  static double _cumulativeBase(Box incomeBox, int month, int year) {
    double total = 0.0;
    for (int m = 1; m < month; m++) {
      final double g = grossForMonth(incomeBox, m, year);
      if (g > 0) {
        final double base = g > _sgkCeiling ? _sgkCeiling : g;
        total += g - base * 0.14 - base * 0.01;
      }
    }
    return total;
  }

  static double netSalaryTR(Box incomeBox, double gross, int month, int year) {
    if (gross <= 0) return 0.0;
    final double base = gross > _sgkCeiling ? _sgkCeiling : gross;
    final double sgk = base * 0.14;
    final double unemployment = base * 0.01;
    final double monthlyTaxable = gross - sgk - unemployment;

    final double tax = _layeredTax(monthlyTaxable, _cumulativeBase(incomeBox, month, year));
    final double stamp = gross * 0.00759;
    final double net = gross - sgk - unemployment - tax - stamp;

    // Asgari ücret istisnası.
    final double minTaxable = _minGross * 0.85;
    final double exemption = _layeredTax(minTaxable, minTaxable * (month - 1));
    final double stampExemption = _minGross * 0.00759;
    return double.parse((net + exemption + stampExemption).toStringAsFixed(2));
  }

  static double _layeredTax(double taxable, double startCum) {
    double tax = 0;
    double remaining = taxable;
    double cum = startCum;
    for (int i = 0; i < _brackets.length; i++) {
      if (cum < _brackets[i]) {
        final double gap = _brackets[i] - cum;
        final double part = remaining > gap ? gap : remaining;
        tax += part * _rates[i];
        remaining -= part;
        cum += part;
      }
      if (remaining <= 0) break;
    }
    if (remaining > 0) tax += remaining * _rates.last;
    return tax;
  }

  // --- VARLIK --------------------------------------------------------------

  /// Seçili ay sonunda elde olan varlıklar: her varlık (ada göre) o tarihe
  /// kadarki en son kaydıyla. Varlık bir kez eklenince sonraki aylarda da
  /// durur; "Varlıklarım" listesi ve toplam aynı kümeyi kullanır.
  static List<MapEntry<dynamic, dynamic>> currentAssets(Box investmentBox, int year, int month) {
    final DateTime end = DateTime(year, month + 1);
    final Map<String, MapEntry<dynamic, dynamic>> current = {};
    final Map<String, DateTime> dates = {};
    for (final key in investmentBox.keys) {
      final item = investmentBox.get(key);
      if (item == null) continue;
      final DateTime? d = DateTime.tryParse(item['date'].toString());
      if (d == null || !d.isBefore(end)) continue;
      final String title = assetKey(item);
      final DateTime? seen = dates[title];
      if (seen == null || !d.isBefore(seen)) {
        current[title] = MapEntry(key, item);
        dates[title] = d;
      }
    }
    return current.values.toList();
  }

  /// Aynı varlığın kayıtlarını eşleştiren anahtar (ad, büyük/küçük harf duyarsız).
  static String assetKey(dynamic item) => (item['title'] ?? '').toString().toLowerCase().trim();

  /// Seçili ay sonundaki varlıkların ana para birimindeki değeri.
  static double assetsValue(Box investmentBox, int year, int month, MarketQuotes quotes) {
    final String home = MarketSettings.instance.currencyCode;
    double total = 0.0;
    for (final e in currentAssets(investmentBox, year, month)) {
      final double qty = double.tryParse(e.value['amount'].toString()) ?? 0.0;
      total += qty * quotes.rate((e.value['unit'] ?? 'TRY').toString(), home);
    }
    return total;
  }

  /// Varlığı tamamen kaldırır: aynı adlı eski kayıtlar da silinir, yoksa
  /// silinen kaydın yerine eskisi listede ve toplamda yeniden belirirdi.
  static Future<void> deleteAsset(Box investmentBox, dynamic key) async {
    final item = investmentBox.get(key);
    if (item == null) return;
    final String title = assetKey(item);
    final keys = investmentBox.keys.where((k) {
      final v = investmentBox.get(k);
      return v != null && assetKey(v) == title;
    }).toList();
    await investmentBox.deleteAll(keys);
  }

  // --- HARCAMA -------------------------------------------------------------

  static DateTime? dateOf(dynamic item) {
    final raw = item['date'];
    if (raw is DateTime) return raw;
    return DateTime.tryParse(raw.toString());
  }

  static double monthSpending(Box spendingBox, int year, int month) {
    double total = 0;
    for (final item in spendingBox.values) {
      final d = dateOf(item);
      if (d != null && d.year == year && d.month == month) {
        total += ((item['amount'] ?? 0) as num).toDouble();
      }
    }
    return total;
  }

  /// Harcamanın yapıldığı kartın kimliği ([Debt.id]); nakitse null.
  static String? cardOf(dynamic item) {
    final String id = (item['card'] ?? '').toString();
    return id.isEmpty ? null : id;
  }

  /// Ayın harcaması, nakit ve kart ayrı ayrı. Kartla yapılan harcama cebinden
  /// o an çıkmaz; ay sonu hesabına kart ödemesi olarak girer.
  static ({double cash, double card}) monthSpendingSplit(Box spendingBox, int year, int month) {
    double cash = 0, card = 0;
    for (final item in spendingBox.values) {
      final d = dateOf(item);
      if (d == null || d.year != year || d.month != month) continue;
      final double amount = ((item['amount'] ?? 0) as num).toDouble();
      if (cardOf(item) == null) {
        cash += amount;
      } else {
        card += amount;
      }
    }
    return (cash: cash, card: card);
  }

  /// Ay sonunda kalan: gelir − nakit harcama − bu ay cepten çıkan borç ödemeleri.
  static double monthEnd({double opening = 0, required double income, required double cashSpending, required Iterable<Map<String, dynamic>> debts, DateTime? now}) =>
      opening + income - cashSpending - debts.fold(0.0, (s, d) => s + monthlyOutflow(d, now ?? DateTime.now()));

  // --- BORÇ ----------------------------------------------------------------

  /// TR'de kart limitine göre asgari ödeme oranı.
  static double minimumRateTR(double limit) {
    if (limit <= 100000) return 0.20;
    if (limit < 200000) return 0.30;
    return 0.40;
  }

  /// Bu borcun [now] ayında cepten çıkardığı tutar: ödendiyse ödenen kadar,
  /// son ödemesi gelecek aya düşen ekstrede sıfır, değilse [monthlyDue].
  static double monthlyOutflow(Map<String, dynamic> d, DateTime now) {
    if (d['isPaidThisMonth'] == true) {
      return (d['paidAmount'] as num?)?.toDouble() ?? monthlyDue(d);
    }
    final paid = (d['paidAmount'] as num?)?.toDouble() ?? 0.0;
    final statement = d['statement'];
    final DateTime? due = statement is Map ? DateTime.tryParse(statement['due'].toString()) : null;
    if (due != null && !due.isBefore(DateTime(now.year, now.month + 1))) return paid;
    return cents(paid + monthlyDue(d));
  }

  /// Bu ay ödenecek tutar: kredide taksit, kartta asgari/dönem borcu,
  /// ek hesapta bu ay işleyecek faiz.
  static double monthlyDue(Map<String, dynamic> d) {
    final String type = (d['type'] ?? '').toString();
    final double amount = ((d['amount'] ?? 0) as num).toDouble();
    if (d['closedLoan'] == true) return 0;
    final paid = (d['paidAmount'] as num?)?.toDouble() ?? 0.0;
    if (type == DebtType.loan) {
      final installment = (d['monthlyInstallment'] as num?)?.toDouble() ?? 0.0;
      if (d['loanMonthlyRate'] != null) {
        final payoff = cents(amount + remainingInterest(d));
        if ((d['totalMonths'] as int) - (d['paidMonths'] as int) <= 1) return payoff;
        return max(0.0, min(payoff, cents(installment - paid)));
      }
      return max(0.0, cents(installment - paid));
    }
    if (type == DebtType.overdraft) return overdraftMonthlyCost(d);
    final target = (d['paymentTarget'] as num?)?.toDouble();
    return max(0.0, target == null ? amount : min(amount, cents(target - paid)));
  }

  static double remainingInterest(Map<String, dynamic> d) {
    final rate = (d['loanMonthlyRate'] as num?)?.toDouble() ?? 0.0;
    return (d['interestLeft'] as num?)?.toDouble() ?? cents((d['amount'] as num).toDouble() * rate);
  }

  static double cents(double value) => (value * 100).round() / 100;

  static double installmentFor(double principal, double monthlyRate, int months) {
    if (principal <= 0 || months <= 0 || monthlyRate < 0) return 0;
    if (monthlyRate == 0) return cents(principal / months);
    return cents(principal * monthlyRate / (1 - pow(1 + monthlyRate, -months)));
  }

  /// Ek hesap (KMH / line of credit) aylık faiz maliyeti.
  /// TR: girilen oran aylık faiz; üstüne %15 KKDF + %15 BSMV.
  /// ABD: girilen oran yıllık APR; aylık = APR / 12, vergi yok.
  static double overdraftMonthlyCost(Map<String, dynamic> d) {
    final double used = max(0.0, ((d['amount'] ?? 0) as num).toDouble());
    final double rate = ((d['interestRate'] ?? 0) as num).toDouble() / 100;
    if (used <= 0 || rate <= 0) return 0;
    final bool us = MarketSettings.instance.isUS;
    final double monthlyRate = us ? rate / 12 : rate;
    final double interest = used * monthlyRate;
    return us ? interest : interest * 1.30;
  }

  /// Ek hesap faizinin vergisiz kısmı (TR'de ayrı gösterilir).
  static double overdraftInterestOnly(Map<String, dynamic> d) {
    final double used = max(0.0, ((d['amount'] ?? 0) as num).toDouble());
    final double rate = ((d['interestRate'] ?? 0) as num).toDouble() / 100;
    if (used <= 0 || rate <= 0) return 0;
    return MarketSettings.instance.isUS ? used * rate / 12 : used * rate;
  }
}
