import 'dart:convert';

import 'package:hive_flutter/hive_flutter.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../debt.dart';
import '../finance.dart';
import '../l10n/labels.dart' show DebtType;
import 'merchants.dart';
import 'statement.dart';

/// Deftere yazılacak tek harcama ve kullanıcının onun için verdiği kararlar.
class PlannedSpending {
  PlannedSpending(this.entry, {this.category, this.duplicateKey, this.duplicate});

  final StatementEntry entry;

  /// Tahmin edilen ya da seçilen kategori; null ise kullanıcıya sorulur.
  String? category;

  /// Elle daha önce girilmiş, aynısı olabilecek kayıt.
  final dynamic duplicateKey;
  final Map? duplicate;

  /// true: tek kayıtta birleştir. false: ikisi de kalsın.
  bool merge = false; // Belirsiz eşleşme kullanıcı açıkça seçmedikçe mevcut kaydı değiştirmez.

  double get amount => entry.cents / 100;
  String get title => prettyMerchant(entry.title);
  bool get willMerge => duplicate != null && merge;
}

/// Geri almak için eski hal.
class ImportUndo {
  ImportUndo._(this._debts);

  final List<Map<String, dynamic>> _debts;

  /// Ekstrenin işlendiği kart.
  String cardId = '';
  final List<dynamic> _added = [];
  final Map<dynamic, Map> _replaced = {};

  Future<void> run() async {
    final box = Hive.box('spending');
    await box.deleteAll(_added);
    await box.putAll(_replaced);
    await Finance.saveDebtMaps(_debts);
  }
}

/// Okunan ekstrenin deftere nasıl işleneceği. Kullanıcı kontrol ekranında
/// değiştirir, [apply] kaydeder.
class StatementPlan {
  StatementPlan._(this.statement, this.spending, this.card, this.alreadyImported, this.ambiguousCard);

  static const String memoryKey = 'merchant_categories';

  final Statement statement;
  final List<PlannedSpending> spending;

  /// Ekstrenin ait olduğu kayıtlı kart; yoksa yeni kart eklenir.
  final Debt? card;
  final bool alreadyImported;
  final bool ambiguousCard;

  // Eksik okunan veya önceden işlenmiş ekstre veriyi değiştirmemeli.
  bool get canApply => statement.difference == 0 && !alreadyImported && !ambiguousCard &&
      RegExp(r'^\d{4}$').hasMatch(statement.last4 ?? '') &&
      !statement.due.isBefore(statement.cut);

  int get interestCents => statement.sum(EntryKind.interest) + statement.sum(EntryKind.fee);

  /// Kategorisi bilinmeyen harcamalar.
  Iterable<PlannedSpending> get unanswered => spending.where((s) => s.category == null);

  static Future<StatementPlan> prepare(Statement statement) async {
    final prefs = await SharedPreferences.getInstance();
    return build(
      statement,
      debts: await DebtStore.load(),
      existing: Map<dynamic, dynamic>.from(Hive.box('spending').toMap()),
      memory: readMemory(prefs),
    );
  }

  static Map<String, String> readMemory(SharedPreferences prefs) {
    final String? raw = prefs.getString(memoryKey);
    return raw == null ? {} : Map<String, String>.from(jsonDecode(raw) as Map);
  }

  static StatementPlan build(Statement statement, {required List<Debt> debts, required Map<dynamic, dynamic> existing, Map<String, String> memory = const {}}) {
    final Debt? card = findCard(statement, debts);
    final bool already = card?.statement?.id == statement.id || existing.values.any((v) => v is Map && v['statementId'] == statement.id);

    final manual = <dynamic, Map>{
      for (final e in existing.entries)
        if (e.value is Map && (e.value as Map)['source'] != 'statement') e.key: e.value as Map,
    };
    final spending = <PlannedSpending>[];
    for (final entry in _withoutCancelled(statement.entries)) {
      final dynamic key = _findDuplicate(entry, manual, card?.id);
      final Map? duplicate = key == null ? null : manual.remove(key);
      spending.add(PlannedSpending(
        entry,
        // Elle girilen kaydın kategorisi kullanıcının kendi seçimi; o kazanır.
        category: duplicate?['category']?.toString() ?? guessCategory(entry.title, section: entry.section, memory: memory),
        duplicateKey: key,
        duplicate: duplicate,
      ));
    }
    spending.sort((a, b) => b.entry.cents.compareTo(a.entry.cents));
    return StatementPlan._(statement, spending, card, already, _cardCandidates(statement, debts).length > 1);
  }

  /// Aynı dönemde alınıp iade edilen harcamalar deftere hiç girmez.
  static List<StatementEntry> _withoutCancelled(List<StatementEntry> entries) {
    final purchases = entries.where((e) => e.kind == EntryKind.purchase).toList();
    for (final refund in entries.where((e) => e.kind == EntryKind.refund)) {
      final int i = purchases.indexWhere((p) => p.cents == -refund.cents && merchantKey(p.title) == merchantKey(refund.title));
      if (i >= 0) purchases.removeAt(i);
    }
    return purchases;
  }

  /// Elle girilen tutarlar kuruşsuz olduğu için 1 liradan az fark ve en çok
  /// iki gün kayma aynı harcama sayılır. İlerleyen taksitler aranmaz.
  static dynamic _findDuplicate(StatementEntry entry, Map<dynamic, Map> manual, String? cardId) {
    final DateTime? date = entry.date;
    if (date == null || (entry.installmentNo ?? 1) > 1) return null;
    final totals = [entry.cents / 100, if (entry.installmentEach != null) entry.installmentEach! * entry.installmentOf! / 100];
    for (final e in manual.entries) {
      final String? owner = Finance.cardOf(e.value);
      if (owner != null && owner != cardId) continue;
      final DateTime? d = Finance.dateOf(e.value);
      if (d == null || DateTime(d.year, d.month, d.day).difference(date).inHours.abs() > 49) continue;
      final double amount = ((e.value['amount'] ?? 0) as num).toDouble();
      if (totals.any((t) => (t - amount).abs() < 1)) return e.key;
    }
    return null;
  }

  static List<Debt> _cardCandidates(Statement statement, List<Debt> debts) {
    final String bank = fold(statement.bank.split(' ').first);
    final cards = debts.where((d) => d.isCard && fold(d.bankName).contains(bank));
    final exact = cards.where((d) => d.last4 != null && d.last4 == statement.last4).toList();
    return exact.isNotEmpty ? exact : cards.where((d) => d.last4 == null).toList();
  }

  static Debt? findCard(Statement statement, List<Debt> debts) {
    final candidates = _cardCandidates(statement, debts);
    return candidates.length == 1 ? candidates.single : null;
  }

  /// Harcamaları ve kart bilgisini kaydeder.
  Future<ImportUndo> apply({required String interestNote, DateTime? now}) async {
    if (!canApply) throw StateError('Statement cannot be safely imported.');
    final box = Hive.box('spending');
    final undo = ImportUndo._(await Finance.loadDebtMaps());
    final debts = undo._debts.map(Debt.fromJson).toList();

    // Önizleme sırasında kart listesi değişmişse yanlış karta yazma.
    final candidates = _cardCandidates(statement, debts);
    if (candidates.length > 1 ||
        (candidates.length == 1 ? candidates.single.id : null) != card?.id) {
      throw StateError('Card match changed.');
    }

    // Önizleme açıkken aynı ekstre başka bir akışta kaydedilmiş olabilir.
    if (debts.any((d) => d.statement?.id == statement.id) ||
        box.values.any((v) => v is Map && v['statementId'] == statement.id)) {
      throw StateError('Statement already imported.');
    }

    try {
      final Debt target = _updateCard(debts, now ?? DateTime.now());
      await DebtStore.save(debts); // yeni karta kimlik burada verilir
      final String cardId = undo.cardId = target.id;

      for (final s in spending) {
        final data = _record(s, cardId);
        if (s.willMerge) {
          undo._replaced[s.duplicateKey] = s.duplicate!;
          await box.put(s.duplicateKey, data);
        } else {
          undo._added.add(await box.add(data));
        }
      }
      if (interestCents > 0) {
        undo._added.add(await box.add({
          'category': 'Diğer',
          'note': interestNote,
          'amount': interestCents / 100,
          'date': statement.cut.toIso8601String(),
          'source': 'statement',
          'statementId': statement.id,
          'card': cardId,
        }));
      }
      return undo;
    } catch (_) {
      // Bir yazma başarısız olursa kısmen kaydedilmiş veriyi geri al.
      await undo.run();
      rethrow;
    }
  }

  Map<String, dynamic> _record(PlannedSpending s, String cardId) {
    final e = s.entry;
    final String manualNote = s.willMerge ? (s.duplicate!['note'] ?? '').toString() : '';
    // Süren taksit, alışverişin eski tarihine değil bu döneme yazılır.
    final DateTime date = (e.installmentNo ?? 1) > 1 ? statement.cut : (e.date ?? statement.cut);
    return {
      'category': s.category ?? 'Diğer',
      'note': manualNote.isNotEmpty ? manualNote : s.title,
      'amount': s.amount,
      'date': date.toIso8601String(),
      'source': 'statement',
      'statementId': statement.id,
      'card': cardId,
      if (e.installmentNo != null) ...{
        'installmentNo': e.installmentNo,
        'installmentOf': e.installmentOf,
        'installmentEach': e.installmentEach! / 100,
      },
      if (e.foreign != null) 'foreign': e.foreign,
    };
  }

  Debt _updateCard(List<Debt> debts, DateTime now) {
    final int i = card == null ? -1 : debts.indexWhere((d) => d.id == card!.id);
    final bool isNew = i < 0;
    final Debt d = isNew
        ? Debt(id: 'd${now.microsecondsSinceEpoch}s', bankName: statement.bank, amount: 0, payDay: statement.due.day, type: DebtType.creditCard)
        : debts[i];
    if (isNew) debts.add(d);

    d.last4 ??= statement.last4;
    // Eski bir ekstre yalnızca harcamalarını ekler; güncel borcu ezmez.
    final DateTime? known = d.statement?.cut;
    final bool current = !statement.due.isBefore(DateTime(now.year, now.month)) &&
        (known == null || !statement.cut.isBefore(known));
    if (!current) return d;

    d
      ..amount = statement.debt / 100
      ..payDay = statement.due.day
      ..statementDay = statement.cut.day
      ..lastPaymentOffset = statement.due.difference(statement.cut).inDays
      ..statement = CardStatement(
        id: statement.id,
        cut: statement.cut,
        due: statement.due,
        debt: statement.debt / 100,
        minimum: statement.minimum == null ? null : statement.minimum! / 100,
        rate: statement.rate,
      );
    if (statement.limit != null) d.limit = statement.limit! / 100;
    // Son ödemesi gelecek aydaysa bu ay yapılmış ödeme hesapta kalır.
    // Ekstre kesiminden sonra kaydedilmiş ödemeleri ikinci kez isteme.
    if (statement.due.year == now.year && statement.due.month == now.month) {
      final history = d.toJson()['paymentHistory'];
      if (history is List) {
        final paid = history.whereType<Map>().where((row) {
          final date = Finance.dateOf(row);
          return date != null && date.isAfter(statement.cut) && !date.isAfter(now);
        }).fold<double>(0, (sum, row) => sum + (row['amount'] as num).toDouble());
        d.amount = Finance.cents((d.amount - paid).clamp(0.0, double.infinity).toDouble());
        d.isPaidThisMonth = d.amount == 0 || d.due == 0;
      }
    }
    return d;
  }

  /// Kullanıcının verdiği kategori cevaplarını bir dahaki ekstre için saklar.
  Future<void> remember(Map<String, String> answers) async {
    if (answers.isEmpty) return;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(memoryKey, jsonEncode({...readMemory(prefs), ...answers}));
  }
}

/// Kartın süren taksitlerinin gelecek aylara düşen toplamları, en yakın aydan.
List<(DateTime, double)> futureInstallments(Iterable<Map> items, DateTime cut) {
  final Map<int, double> byOffset = {};
  for (final item in items) {
    final int no = ((item['installmentNo'] ?? 0) as num).toInt();
    final int of = ((item['installmentOf'] ?? 0) as num).toInt();
    final double each = ((item['installmentEach'] ?? 0) as num).toDouble();
    if (no <= 0) continue;
    for (int k = 1; k <= of - no; k++) {
      byOffset[k] = (byOffset[k] ?? 0) + each;
    }
  }
  final offsets = byOffset.keys.toList()..sort();
  return [for (final k in offsets) (DateTime(cut.year, cut.month + k), byOffset[k]!)];
}
