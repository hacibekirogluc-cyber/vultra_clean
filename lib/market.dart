import 'dart:ui' show PlatformDispatcher;

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Uygulamanın çalıştığı pazar. Dil (tr/en) cihazdan gelir; pazar ise ana para
/// birimini ve pazara özgü özellikleri (TR maaş vergisi, kart asgari ödemesi,
/// piyasa kartı içeriği) belirler. İkisi birbirinden bağımsızdır.
enum Market { tr, us }

class MarketSettings extends ChangeNotifier {
  MarketSettings._();
  static final MarketSettings instance = MarketSettings._();

  static const String _prefsKey = 'market';

  Market _market = Market.tr;
  bool _chosen = false;

  Market get market => _market;

  /// Kullanıcı pazarı açıkça seçti mi (ya da mevcut kullanıcı olarak TR'ye
  /// sabitlendi mi). false ise ilk açılışta seçim ekranı gösterilir.
  bool get isChosen => _chosen;

  bool get isTR => _market == Market.tr;
  bool get isUS => _market == Market.us;

  String get currencyCode => isTR ? 'TRY' : 'USD';
  String get symbol => isTR ? '₺' : r'$';
  String get numberLocale => isTR ? 'tr_TR' : 'en_US';

  /// Bu pazarda varlık eklerken seçilebilen birimler (ilk eleman ana birim).
  List<String> get assetUnits =>
      isTR ? const ['TRY', 'USD', 'EUR', 'XAU'] : const ['USD', 'EUR', 'GBP', 'XAU_OZ'];

  /// [hasExistingData]: cihazda daha önce kaydedilmiş finans verisi var mı.
  /// Pazar özelliğinden önce kaydedilen tüm tutarlar TL olduğu için mevcut
  /// kullanıcılar sessizce TR'ye sabitlenir.
  Future<void> load({required bool hasExistingData}) async {
    final prefs = await SharedPreferences.getInstance();
    final String? saved = prefs.getString(_prefsKey);
    if (saved != null) {
      _market = saved == 'us' ? Market.us : Market.tr;
      _chosen = true;
    } else if (hasExistingData) {
      _market = Market.tr;
      _chosen = true;
      await prefs.setString(_prefsKey, 'tr');
    } else {
      _market = _defaultFromDevice();
      _chosen = false;
    }
    notifyListeners();
  }

  Future<void> setMarket(Market m) async {
    _market = m;
    _chosen = true;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_prefsKey, m == Market.us ? 'us' : 'tr');
    notifyListeners();
  }

  static Market _defaultFromDevice() {
    final locale = PlatformDispatcher.instance.locale;
    if (locale.countryCode == 'TR' || locale.languageCode == 'tr') return Market.tr;
    if (locale.countryCode == 'US') return Market.us;
    return locale.languageCode == 'en' ? Market.us : Market.tr;
  }

  // --- BİÇİMLENDİRME ---

  /// Para birimi sembollü tutar: TR "₺1.234,56", ABD "$1,234.56".
  String money(num value, {int decimals = 2}) =>
      NumberFormat.currency(locale: numberLocale, symbol: symbol, decimalDigits: decimals)
          .format(value);

  /// Kuruşsuz tutar: TR "₺1.235", ABD "$1,235".
  String moneyWhole(num value) => money(value, decimals: 0);

  /// Sembolsüz, gruplu sayı (giriş alanlarında gösterim için).
  String plain(num value) => NumberFormat.decimalPattern(numberLocale).format(value);

  /// Tam sayı tutar girişini sayıya çevirir. Grup ayırıcısı pazara göre nokta
  /// ya da virgül olabildiği için yalnızca rakamlar dikkate alınır.
  static double parseWhole(String text) =>
      double.tryParse(text.replaceAll(RegExp(r'[^0-9]'), '')) ?? 0;

  /// Ondalıklı serbest girişi sayıya çevirir ("12,5" ve "12.5" ikisi de olur).
  static double parseDecimal(String text) =>
      double.tryParse(text.trim().replaceAll(' ', '').replaceAll(',', '.')) ?? 0;
}

/// Tam sayı tutar alanı için binlik gruplama; ayırıcı pazara göre değişir.
class GroupedAmountFormatter extends TextInputFormatter {
  @override
  TextEditingValue formatEditUpdate(TextEditingValue oldValue, TextEditingValue newValue) {
    final String digits = newValue.text.replaceAll(RegExp(r'[^0-9]'), '');
    if (digits.isEmpty) return const TextEditingValue();
    final String text = MarketSettings.instance.plain(int.parse(digits));
    return TextEditingValue(text: text, selection: TextSelection.collapsed(offset: text.length));
  }
}
