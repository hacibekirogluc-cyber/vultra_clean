import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

/// Anlık piyasa verisi. Tüm kurlar TL cinsinden tutulur; diğer ana para
/// birimlerine dönüşüm [rate] ile yapılır.
class MarketQuotes {
  const MarketQuotes({
    this.usdTry = 0,
    this.eurTry = 0,
    this.gbpTry = 0,
    this.goldGramTry = 0,
    this.brentUsd = 0,
  });

  static const double gramsPerTroyOunce = 31.1034768;

  final double usdTry;
  final double eurTry;
  final double gbpTry;
  final double goldGramTry;
  final double brentUsd;

  bool get hasData => usdTry > 0;

  double get eurUsd => usdTry > 0 ? eurTry / usdTry : 0;
  double get gbpUsd => usdTry > 0 ? gbpTry / usdTry : 0;
  double get goldOunceUsd => usdTry > 0 ? goldGramTry * gramsPerTroyOunce / usdTry : 0;

  /// 1 [unit]'in TL karşılığı. Bilinmeyen birim ya da eksik veri için 0.
  double tryPerUnit(String unit) {
    switch (unit) {
      case 'TRY':
        return 1;
      case 'USD':
        return usdTry;
      case 'EUR':
        return eurTry;
      case 'GBP':
        return gbpTry;
      case 'XAU': // gram altın
        return goldGramTry;
      case 'XAU_OZ': // ons altın
        return goldGramTry * gramsPerTroyOunce;
      default:
        return 0;
    }
  }

  /// 1 [unit]'in [baseCurrency] (TRY ya da USD) karşılığı.
  double rate(String unit, String baseCurrency) {
    if (unit == baseCurrency) return 1;
    final double inTry = tryPerUnit(unit);
    if (baseCurrency == 'TRY') return inTry;
    return usdTry > 0 ? inTry / usdTry : 0;
  }

  MarketQuotes fillFrom(MarketQuotes other) => MarketQuotes(
        usdTry: usdTry > 0 ? usdTry : other.usdTry,
        eurTry: eurTry > 0 ? eurTry : other.eurTry,
        gbpTry: gbpTry > 0 ? gbpTry : other.gbpTry,
        goldGramTry: goldGramTry > 0 ? goldGramTry : other.goldGramTry,
        brentUsd: brentUsd > 0 ? brentUsd : other.brentUsd,
      );
}

class CurrencyService {
  // Ana kaynak: Bigpara (resmî olmayan uç; döviz, gram altın ve Brent içerir).
  static const String _bigparaUrl = 'https://api.bigpara.hurriyet.com.tr/doviz/headerlist/anasayfa';
  // Yedek kaynak: Avrupa Merkez Bankası verisi (frankfurter.dev). Altın içermez.
  static const String _ecbUrl = 'https://api.frankfurter.dev/v1/latest?base=USD&symbols=TRY,EUR,GBP';
  static const Duration _timeout = Duration(seconds: 10);

  /// Son başarılı veri; ekranlar arası paylaşılır.
  static MarketQuotes last = const MarketQuotes();

  Future<MarketQuotes> fetch() async {
    MarketQuotes quotes = await _fromBigpara();
    final bool missingFx = quotes.usdTry <= 0 || quotes.eurTry <= 0 || quotes.gbpTry <= 0;
    if (missingFx) {
      quotes = quotes.fillFrom(await _fromEcb());
    }
    if (quotes.hasData) {
      last = quotes.fillFrom(last);
    }
    return last;
  }

  Future<MarketQuotes> _fromBigpara() async {
    try {
      final response = await http.get(Uri.parse(_bigparaUrl)).timeout(_timeout);
      if (response.statusCode != 200) return const MarketQuotes();
      final dynamic json = jsonDecode(response.body);
      final List list = (json is List) ? json : (json['data'] ?? []);

      double usd = 0, eur = 0, gbp = 0, gold = 0, brent = 0;
      for (final item in list) {
        final String s = (item['SEMBOL'] ?? '').toString().toUpperCase();
        final double p = _parse(item['SATIS']);
        if (s == 'USDTRY') usd = p;
        if (s == 'EURTRY') eur = p;
        if (s == 'GBPTRY') gbp = p;
        if (s == 'GLDGR') gold = p;
        if (s == 'BRENT') brent = p;
      }
      return MarketQuotes(usdTry: usd, eurTry: eur, gbpTry: gbp, goldGramTry: gold, brentUsd: brent);
    } catch (e) {
      debugPrint('Bigpara kur hatası: $e');
      return const MarketQuotes();
    }
  }

  Future<MarketQuotes> _fromEcb() async {
    try {
      final response = await http.get(Uri.parse(_ecbUrl)).timeout(_timeout);
      if (response.statusCode != 200) return const MarketQuotes();
      final Map rates = (jsonDecode(response.body)['rates'] ?? {}) as Map;
      final double usdTry = _parse(rates['TRY']);
      final double usdEur = _parse(rates['EUR']);
      final double usdGbp = _parse(rates['GBP']);
      return MarketQuotes(
        usdTry: usdTry,
        eurTry: usdEur > 0 ? usdTry / usdEur : 0,
        gbpTry: usdGbp > 0 ? usdTry / usdGbp : 0,
      );
    } catch (e) {
      debugPrint('ECB kur hatası: $e');
      return const MarketQuotes();
    }
  }

  static double _parse(dynamic value) {
    if (value == null) return 0.0;
    if (value is num) return value.toDouble();
    return double.tryParse(value.toString().replaceAll(',', '.')) ?? 0.0;
  }
}
