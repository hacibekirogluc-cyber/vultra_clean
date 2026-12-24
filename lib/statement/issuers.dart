import 'merchants.dart' show fold;

/// Kart eşleştirme adları. PDF düzeni ayrıca doğrulanır.
abstract final class StatementIssuers {
  static const _aliases = {
    'akbank': ['AKBANK'],
    'isbank': ['IS BANKASI', 'ISBANK'],
    'yapi': ['YAPI KREDI', 'YAPIKREDI', 'YAPI VE KREDI BANKASI'],
    'qnb': ['QNB', 'FINANSBANK'],
    'garanti': ['GARANTI', 'GARANTI BBVA', 'TURKIYE GARANTI BANKASI'],
  };

  static String _normalize(String name) =>
      fold(name).replaceAll(RegExp(r'[^A-Z0-9]+'), ' ').trim();

  static String? _key(String name) {
    final normalized = ' ${_normalize(name)} ';
    final candidates = _aliases.entries.where((bank) =>
        bank.value.any((alias) => normalized.contains(' $alias ')));
    return candidates.length == 1 ? candidates.single.key : null;
  }

  static bool supports(String name) => _key(name) != null;

  static bool same(String first, String second) {
    final key = _key(first);
    if (key != null) return key == _key(second);
    return _normalize(first).isNotEmpty && _normalize(first) == _normalize(second);
  }
}
