/// İşyeri adından kategori tahmini ve okunur ad.
///
/// Emin olunmayan işyeri için tahmin yapılmaz (null); kullanıcıya bir kez
/// sorulur, cevabı [merchantKey] ile hatırlanır.

const Map<String, String> _folds = {
  'Ç': 'C', 'Ğ': 'G', 'İ': 'I', 'Ö': 'O', 'Ş': 'S', 'Ü': 'U', 'Â': 'A', 'Î': 'I', 'Û': 'U',
  'ç': 'C', 'ğ': 'G', 'ı': 'I', 'ö': 'O', 'ş': 'S', 'ü': 'U', 'â': 'A', 'î': 'I', 'û': 'U',
};

/// Büyük harfli ve aksansız hali ("Süpermarket" → "SUPERMARKET").
String fold(String s) => s.split('').map((ch) => _folds[ch] ?? ch.toUpperCase()).join();

/// Şube numarası ve şehir değişse de aynı kalan anahtar: ilk iki sözcük.
String merchantKey(String title) {
  final words = fold(title).replaceAll(RegExp(r'[^A-Z ]'), ' ').split(' ').where((w) => w.length > 1).take(2);
  return words.isEmpty ? fold(title).trim() : words.join(' ');
}

final List<(RegExp, String)> _rules = [
  for (final (words, category) in const [
    ('STARBUCKS|KAHVE|COFFEE|ESPRESSOLAB|GLORIA JEAN', 'Kahve'),
    (r'MIGROS|MACROCENTER|MARKET|BIM |BIM$|A101|SOK |CARREFOUR|FILE |METRO GROSMARKET|KASAP|MANAV', 'Market'),
    ('RESTAURANT|RESTORAN|LOKANTA|CAFE|KAFE|KEBAP|DONER|PIZZA|BURGER|MCDONALD|GETIR|YEMEK|PASTANE|FIRIN', 'Yemek'),
    ('IZMIRIMKART|ISTANBULKART|ANKARAKART|METRO|TAKSI|BITAKSI|UBER|MARTI|OTOPARK|HGS|OGS', 'Ulaşım'),
    ('OPET|SHELL|PETROL|PO |BP |TOTAL ENERGIES|AYTEMIZ|AKARYAKIT', 'Yakıt'),
    ('AVEA|TURKCELL|VODAFONE|TURK TELEKOM|TURKNET|SUPERONLINE|ELEKTRIK|IZSU|ISKI|ASKI|DOGALGAZ|IZGAZ|IZMIRGAZ|IGDAS|GAZ ', 'Fatura'),
    ('SPOTIFY|NETFLIX|YOUTUBE|APPLE|GOOGLE|DISNEY|EXXEN|BLUTV|ICLOUD|OPENAI|CLAUDE|ADOBE', 'Abonelik'),
    ('ECZANE|HASTANE|SAGLIK|DIS KLINIK|OPTIK|MEDICAL|TIP MERKEZI', 'Sağlık'),
    ('ZARA|LC WAIKIKI|LCW|KOTON|DEFACTO|MAVI |H&M|BERSHKA|PULL BEAR|FLO |BOYNER', 'Giyim'),
    ('SINEMA|CINEMA|BILETIX|PASSO|STEAM|PLAYSTATION', 'Eğlence'),
    ('THY|TURK HAVA|PEGASUS|AJET|OTEL|HOTEL|BOOKING|AIRBNB|OBILET', 'Seyahat'),
    ('KITAP|D&R|KIRTASIYE|UDEMY|OKUL|UNIVERSITE|KURS', 'Eğitim'),
    ('HEPSIBURADA|TRENDYOL|AMAZON|IKEA|TEKNOSA|MEDIAMARKT|N11|KOCTAS|BAUHAUS', 'Diğer'),
  ])
    (RegExp('\\b($words)'), category),
];

/// Ekstredeki işyeri grubundan çıkarılan kategori; kural bulunmazsa denenir.
const List<(String, String)> _sections = [
  ('SUPERMARKET', 'Market'),
  ('CAFE', 'Yemek'),
  ('RESTORAN', 'Yemek'),
  ('AKARYAKIT', 'Yakıt'),
  ('GIYIM', 'Giyim'),
  ('SAGLIK', 'Sağlık'),
  ('EGITIM', 'Eğitim'),
  ('SEYAHAT', 'Seyahat'),
];

String? guessCategory(String title, {String section = '', Map<String, String> memory = const {}}) {
  final String? known = memory[merchantKey(title)];
  if (known != null) return known;
  final String t = fold(title);
  for (final (rule, category) in _rules) {
    if (rule.hasMatch(t)) return category;
  }
  final String s = fold(section);
  for (final (word, category) in _sections) {
    if (s.contains(word)) return category;
  }
  return null;
}

/// "MIGROS TICARET AS" → "Migros Ticaret As". Türkçe harf varsa Türkçe kuralla.
String prettyMerchant(String title) {
  final String t = title.trim().replaceAll(RegExp(r'\s+'), ' ');
  if (t != t.toUpperCase() && t != fold(t)) return t;
  final bool turkish = RegExp('[ÇĞİÖŞÜ]').hasMatch(t);
  String lower(String s) => (turkish ? s.replaceAll('İ', 'i').replaceAll('I', 'ı') : s).toLowerCase();
  return t.split(' ').map((w) => w.isEmpty ? w : w[0] + lower(w.substring(1))).join(' ');
}
