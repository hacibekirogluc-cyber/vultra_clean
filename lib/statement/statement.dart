/// Okunan kart ekstresi. PDF'i iOS tarafı okur (ios/Runner/StatementReader.swift)
/// ve buraya JSON verir. Tutarlar kuruş olarak (tam sayı) taşınır.
enum EntryKind { purchase, refund, payment, interest, fee, cash, adjustment, carried }

class StatementEntry {
  const StatementEntry({
    required this.title,
    required this.cents,
    required this.kind,
    this.date,
    this.section = '',
    this.installmentNo,
    this.installmentOf,
    this.installmentEach,
    this.foreign,
  });

  final String title;

  /// Borcu artıran satır artı, azaltan eksi.
  final int cents;
  final EntryKind kind;
  final DateTime? date;

  /// Ekstredeki işyeri grubu ("Süpermarket"); kategori tahmininde kullanılır.
  final String section;

  final int? installmentNo;
  final int? installmentOf;
  final int? installmentEach;

  /// Yurt dışı harcamada özgün tutar ("5,99 USD").
  final String? foreign;

  bool get valid {
    if (kind == EntryKind.refund && cents >= 0) return false;
    if (kind == EntryKind.purchase && cents < 0) return false;
    if (installmentNo == null && installmentOf == null && installmentEach == null) return true;
    final no = installmentNo ?? 0;
    final count = installmentOf ?? 0;
    return no >= 1 && no <= count && count <= 600 && (installmentEach ?? 0) > 0;
  }

  factory StatementEntry.fromJson(Map<String, dynamic> j) => StatementEntry(
        title: (j['title'] ?? '').toString(),
        cents: (j['cents'] as num).toInt(),
        kind: EntryKind.values.firstWhere((k) => k.name == j['kind']),
        date: DateTime.tryParse((j['date'] ?? '').toString()),
        section: (j['section'] ?? '').toString(),
        installmentNo: (j['installmentNo'] as num?)?.toInt(),
        installmentOf: (j['installmentOf'] as num?)?.toInt(),
        installmentEach: (j['installmentEach'] as num?)?.toInt(),
        foreign: j['foreign'] as String?,
      );
}

class Statement {
  const Statement({
    required this.bank,
    required this.cut,
    required this.due,
    required this.debt,
    required this.entries,
    this.last4,
    this.limit,
    this.minimum,
    this.rate,
  });

  final String bank;
  final String? last4;
  final DateTime cut;
  final DateTime due;

  /// Dönem borcu, limit ve asgari ödeme (kuruş).
  final int debt;
  final int? limit;
  final int? minimum;

  /// Aylık akdi faiz (%).
  final double? rate;

  final List<StatementEntry> entries;

  /// Aynı ekstre yeniden yüklenirse tanımak için.
  String get id => '$bank|${last4 ?? ''}|${cut.toIso8601String().substring(0, 10)}';

  int sum(EntryKind kind) => entries.where((e) => e.kind == kind).fold(0, (s, e) => s + e.cents);

  /// Satırların toplamı ile dönem borcu arasındaki fark; sıfırsa her şey okundu.
  int get difference => entries.fold(0, (s, e) => s + e.cents) - debt;

  factory Statement.fromJson(Map<String, dynamic> j) => Statement(
        bank: j['bank'].toString(),
        last4: j['last4'] as String?,
        cut: DateTime.parse(j['cut'].toString()),
        due: DateTime.parse(j['due'].toString()),
        debt: (j['debt'] as num).toInt(),
        limit: (j['limit'] as num?)?.toInt(),
        minimum: (j['minimum'] as num?)?.toInt(),
        rate: (j['rate'] as num?)?.toDouble(),
        entries: [for (final e in j['entries'] as List) StatementEntry.fromJson(Map<String, dynamic>.from(e as Map))],
      );
}
