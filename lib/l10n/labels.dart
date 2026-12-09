import 'package:flutter/widgets.dart';

import '../market.dart';
import 'app_localizations.dart';

export 'app_localizations.dart';

extension L10nContext on BuildContext {
  AppLocalizations get l10n => AppLocalizations.of(this);

  /// DateFormat için dil kodu ('tr' ya da 'en').
  String get dateLocale => Localizations.localeOf(this).languageCode;
}

/// İlk harfi büyütür; Türkçede i → İ.
String capFirst(String s, String lang) {
  if (s.isEmpty) return s;
  final String first = (lang == 'tr' && s[0] == 'i') ? 'İ' : s[0].toUpperCase();
  return first + s.substring(1);
}

/// Kategoriler ve borç türleri kayıtlarda Türkçe kimliklerle saklanıyor
/// ("Market", "Kredi Kartı"...). Mevcut veriyi bozmamak için kimlikler
/// değişmez; ekranda bu fonksiyonlarla çevrilir.
String categoryLabel(AppLocalizations l, String id) {
  switch (id) {
    case 'Kira':
      return l.catRent;
    case 'Yemek':
      return l.catFood;
    case 'Market':
      return l.catGroceries;
    case 'Kahve':
      return l.catCoffee;
    case 'Yakıt':
      return l.catFuel;
    case 'Fatura':
      return l.catBills;
    case 'Maaş':
      return l.catSalary;
    case 'Ulaşım':
      return l.catTransport;
    case 'Abonelik':
      return l.catSubscription;
    case 'Sağlık':
      return l.catHealth;
    case 'Eğlence':
      return l.catFun;
    case 'Giyim':
      return l.catClothing;
    case 'Eğitim':
      return l.catEducation;
    case 'Seyahat':
      return l.catTravel;
    case 'Hediye':
      return l.catGift;
    case 'Diğer':
      return l.catOther;
    default:
      return id; // kullanıcı tanımlı ya da bilinmeyen kategori
  }
}

/// Saklanan borç türü kimlikleri.
class DebtType {
  static const String creditCard = 'Kredi Kartı';
  static const String loan = 'Kredi';
  static const String overdraft = 'Ek Hesap';
}

String debtTypeLabel(AppLocalizations l, String type) {
  switch (type) {
    case DebtType.creditCard:
      return l.debtCreditCard;
    case DebtType.loan:
      return l.debtLoan;
    case DebtType.overdraft:
      return MarketSettings.instance.isTR ? l.debtOverdraftTR : l.debtLineOfCredit;
    default:
      return type;
  }
}

/// ABD'de kredinin alt türü (yalnızca gösterim; 'loanKind' alanında saklanır).
const List<String> usLoanKinds = ['personal', 'auto', 'mortgage', 'student'];

String loanKindLabel(AppLocalizations l, String kind) {
  switch (kind) {
    case 'personal':
      return l.loanPersonal;
    case 'auto':
      return l.loanAuto;
    case 'mortgage':
      return l.loanMortgage;
    case 'student':
      return l.loanStudent;
    default:
      return l.debtLoan;
  }
}

String assetUnitLabel(AppLocalizations l, String unit) {
  switch (unit) {
    case 'TRY':
      return 'TL';
    case 'XAU':
      return l.unitGoldGram;
    case 'XAU_OZ':
      return l.unitGoldOunce;
    default:
      return unit;
  }
}
