import 'merchants.dart' show fold;
import 'statement.dart';

// Only explicitly labelled, single-card TL tables. Never infer an issuer
// from a merchant, a payment description or a product name alone.
const _brands = {
  'AKBANK': 'Akbank', 'AKBANK AXESS': 'Akbank',
  'IS BANKASI': 'İş Bankası', 'TURKIYE IS BANKASI': 'İş Bankası',
  'TURKIYE IS BANKASI MAXIMUM': 'İş Bankası', 'IS BANKASI MAXIMUM': 'İş Bankası',
  'YAPI KREDI': 'Yapı Kredi', 'YAPI KREDI WORLD': 'Yapı Kredi',
  'YAPI VE KREDI BANKASI': 'Yapı Kredi',
  'QNB': 'QNB', 'QNB FINANSBANK': 'QNB', 'QNB CARDFINANS': 'QNB',
};

DateTime? _date(String s) {
  if (!RegExp(r'^\d{2}([./-])\d{2}\1\d{4}$').hasMatch(s)) return null;
  final parts = s.split(RegExp(r'[./-]'));
  if (parts.length != 3 || parts.last.length != 4) return null;
  final d = int.tryParse(parts.first), m = int.tryParse(parts[1]), y = int.tryParse(parts.last);
  if (d == null || m == null || y == null || y < 1900) return null;
  final value = DateTime(y, m, d);
  return value.day == d && value.month == m && value.year == y ? value : null;
}

int? _money(String raw) {
  final s = raw.replaceFirst(RegExp(r'\s*(TL|₺)$'), '').trim();
  if (!RegExp(r'^(?:[0-9]+|[0-9]{1,3}(?:\.[0-9]{3})+),[0-9]{2}$').hasMatch(s)) return null;
  final digits = s.replaceAll(RegExp('[.,]'), '');
  return digits.length <= 13 ? int.tryParse(digits) : null;
}

const _fields = {
  'KART NUMARASI': 'card', 'KART NO': 'card', 'KREDI KARTI NUMARASI': 'card',
  'HESAP KESIM TARIHI': 'cut', 'EKSTRE TARIHI': 'cut', 'HESAP OZETI TARIHI': 'cut',
  'SON ODEME TARIHI': 'due', 'SON ODEME GUNU': 'due',
  'DONEM BORCU': 'debt', 'DONEM BORCUNUZ': 'debt', 'EKSTRE BORCU': 'debt',
  'HESAP OZETI BORCU': 'debt', 'TOPLAM DONEM BORCU': 'debt',
  'KART LIMITI': 'limit', 'KREDI KARTI LIMITI': 'limit',
  'ASGARI ODEME TUTARI': 'minimum', 'MINIMUM ODEME TUTARI': 'minimum',
  'AYLIK AKDI FAIZ ORANI': 'rate',
};

Statement? readTable(List<String> lines) {
  if (lines.isEmpty || lines.length > 4000) return null;
  final fields = <String,String>{};
  final entries = <StatementEntry>[];
  String? bank;
  var started = false, ended = false;
  int? printedTotal;
  for (final raw in lines) {
    if (raw.length > 500) return null;
    final line = raw.trim().replaceAll(RegExp(r'\s+'), ' ');
    if (line.isEmpty) continue;
    final s = fold(line);
    if (ended) return null;
    if (!started) {
      final issuer = _brands[s.replaceFirst(RegExp(r' (KREDI KARTI )?(HESAP OZETI|EKSTRESI)$'), '')];
      if (issuer != null) {
        if (bank != null) return null;
        bank = issuer;
        continue;
      }
      if (RegExp(r'^ISLEM TARIHI (ISLEM )?ACIKLAMA(SI)? (ISLEM )?TUTAR(I)? \(?TL\)?$').hasMatch(s)) {
        if (bank == null) return null;
        started = true;
        continue;
      }
      if (const ['KREDI KARTI HESAP OZETI','HESAP OZETI','KREDI KARTI EKSTRESI'].contains(s)) continue;
      final pair = RegExp(r'^([A-Z ]+?) *(?:: *| )([%*X0-9].*)$').firstMatch(s);
      final key = pair == null ? null : _fields[pair[1]!.trim()];
      if (key == null || fields.containsKey(key)) return null;
      fields[key] = pair![2]!;
      continue;
    }
    final total = RegExp(r'^(?:GENEL TOPLAM|TOPLAM|DONEM BORCU) (.+)$').firstMatch(s);
    if (total != null) {
      printedTotal = _money(total[1]!);
      if (printedTotal == null) return null;
      ended = true;
      continue;
    }
    final row = RegExp(r'^(?:(\d{2}[./-]\d{2}[./-]\d{4}) )?(.+) ([+-]?[\d.,]+)(?: TL| ₺)?$').firstMatch(s);
    if (row == null) return null;
    final date = row[1] == null ? null : _date(row[1]!);
    if (row[1] != null && date == null) return null;
    if (s.length != line.length) return null;
    final label = row[2]!;
    if (RegExp(r'\d,\d{2}|\b(USD|EUR|GBP|PUAN|TOPLAM|BAKIYE|DEVREDEN TAKSIT)\b').hasMatch(label)) return null;
    final amount = _money(row[3]!.replaceFirst(RegExp(r'^[+-]'), ''));
    if (amount == null || amount == 0) return null;
    final kind = switch (label) {
      'ONCEKI DONEM BORCU' || 'ONCEKI HESAP OZETI BORCU' || 'DEVREDEN BORC' => EntryKind.carried,
      'ODEME' || 'ODEMENIZ' || 'KART ODEMESI' || 'ODEMENIZ ICIN TESEKKUR EDERIZ' => EntryKind.payment,
      'AKDI FAIZ' || 'DONEM FAIZI' || 'GECIKME FAIZI' || 'BSMV' || 'KKDF' => EntryKind.interest,
      'KART AIDATI' || 'YILLIK KART UCRETI' => EntryKind.fee,
      'NAKIT AVANS' => EntryKind.cash,
      _ when label.startsWith('IADE ') || label.endsWith(' IADE') => EntryKind.refund,
      _ => EntryKind.purchase,
    };
    final credit = kind == EntryKind.payment || kind == EntryKind.refund;
    if (credit != RegExp(r'^[+-]').hasMatch(row[3]!)) return null;
    if (kind == EntryKind.carried && entries.isNotEmpty) return null;
    if (date == null && kind != EntryKind.carried && kind != EntryKind.interest && kind != EntryKind.fee) return null;
    if (kind == EntryKind.purchase && RegExp(r'FAIZ|VERGI|ODEME|IADE|AVANS|AIDAT|UCRETI|DEVIR|BORC|IPTAL').hasMatch(label)) return null;
    final part = RegExp(r' (?:TAKSIT )?(\d{1,3})/(\d{1,3})(?: TAKSIT)?$').firstMatch(label);
    if (part == null && RegExp(r'TAKSIT|\d/\d').hasMatch(label)) return null;
    if (part != null && kind != EntryKind.purchase) return null;
    final start = row[1] == null ? 0 : row[1]!.length + 1;
    final title = line.substring(start, start + (part?.start ?? label.length));
    final entry = StatementEntry(title: title,
      kind: kind, date: date, cents: credit ? -amount : amount,
      installmentNo: part == null ? null : int.parse(part[1]!),
      installmentOf: part == null ? null : int.parse(part[2]!),
      installmentEach: part == null ? null : amount);
    if (!entry.valid) return null;
    entries.add(entry);
  }
  final card = RegExp(r'^\d{0,6}[*X]{4,12}(\d{4})$').firstMatch((fields['card'] ?? '').replaceAll(' ', ''));
  final cut = _date(fields['cut'] ?? ''), due = _date(fields['due'] ?? '');
  final debt = _money(fields['debt'] ?? '');
  final minimum = _money(fields['minimum'] ?? ''), limit = _money(fields['limit'] ?? '');
  final rateMatch = RegExp(r'^% *(\d{1,2},\d{2})$').firstMatch(fields['rate'] ?? '');
  if (bank == null || card == null || cut == null || due == null || due.isBefore(cut) ||
      debt == null || printedTotal != debt || entries.isEmpty ||
      entries.any((e) => e.date?.isAfter(cut) ?? false) ||
      (fields.containsKey('minimum') && (minimum == null || minimum > debt)) ||
      (fields.containsKey('limit') && limit == null) ||
      (fields.containsKey('rate') && rateMatch == null)) return null;
  // Nonzero differences remain visible in preview. StatementPlan blocks saving.
  return Statement(bank: bank, last4: card[1], cut: cut, due: due, debt: debt,
      minimum: minimum, limit: limit, entries: entries,
      rate: rateMatch == null ? null : double.parse(rateMatch[1]!.replaceAll(',', '.')));
}
