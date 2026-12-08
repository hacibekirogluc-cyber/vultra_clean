import 'dart:async';
import 'dart:io';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:purchases_flutter/purchases_flutter.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Premium aboneliği (RevenueCat).
///
/// - Tek yetki: [entitlementId] ("premium"). Aylık ve yıllık paket, ikisinde de
///   7 gün ücretsiz deneme (App Store Connect'te tanımlanır).
/// - Deneme ya da abonelik bitince uygulama kilitlenmez, ücretsiz sürüme döner.
/// - API anahtarı koda yazılmaz; Codemagic'te `--dart-define=RC_IOS_KEY=...` ile
///   verilir. Anahtar yoksa satın alma kapalıdır ve herkes ücretsiz sürümdedir.
class PremiumService extends ChangeNotifier {
  PremiumService._();
  static final PremiumService instance = PremiumService._();

  static const String entitlementId = 'premium';
  static const String _iosKey = String.fromEnvironment('RC_IOS_KEY');
  static const String _androidKey = String.fromEnvironment('RC_ANDROID_KEY');
  static const String _cacheKey = 'premium_active_cache';

  bool _configured = false;
  bool _isPremium = false;
  CustomerInfo? _info;
  StreamSubscription<User?>? _authSub;

  /// Satın alma bu derlemede kullanılabilir mi (anahtar verildi ve kuruldu mu)?
  bool get isAvailable => _configured;
  bool get isPremium => _isPremium;

  /// Aktif premium yetkisinin ayrıntısı (deneme mi, ne zaman yenilenecek...).
  EntitlementInfo? get entitlement => _info?.entitlements.active[entitlementId];

  /// Aboneliği yönetme sayfası (App Store); bilinmiyorsa null.
  String? get managementUrl => _info?.managementURL;

  String get _apiKey {
    if (kIsWeb) return '';
    if (Platform.isIOS || Platform.isMacOS) return _iosKey;
    if (Platform.isAndroid) return _androidKey;
    return '';
  }

  Future<void> init() async {
    // İnternet yokken de son bilinen durumla açılsın.
    final prefs = await SharedPreferences.getInstance();
    _isPremium = prefs.getBool(_cacheKey) ?? false;

    final key = _apiKey;
    if (key.isEmpty) {
      debugPrint('RevenueCat anahtarı verilmedi; satın alma kapalı.');
      _isPremium = false;
      return;
    }

    try {
      if (kDebugMode) await Purchases.setLogLevel(LogLevel.debug);
      final config = PurchasesConfiguration(key)
        ..appUserID = FirebaseAuth.instance.currentUser?.uid;
      await Purchases.configure(config);
      _configured = true;

      Purchases.addCustomerInfoUpdateListener(_apply);
      _apply(await Purchases.getCustomerInfo());

      // Firebase hesabı değişince RevenueCat kullanıcısı da değişsin; böylece
      // abonelik hesaba bağlı kalır ve cihaz değişince geri yüklenebilir.
      _authSub = FirebaseAuth.instance.authStateChanges().listen(_onAuthChanged);
    } catch (e) {
      debugPrint('RevenueCat başlatılamadı: $e');
    }
  }

  Future<void> _onAuthChanged(User? user) async {
    if (!_configured) return;
    try {
      if (user != null) {
        final current = await Purchases.appUserID;
        if (current != user.uid) {
          final result = await Purchases.logIn(user.uid);
          _apply(result.customerInfo);
        }
      } else if (!await Purchases.isAnonymous) {
        _apply(await Purchases.logOut());
      }
    } catch (e) {
      debugPrint('RevenueCat kullanıcı değişimi: $e');
    }
  }

  void _apply(CustomerInfo info) {
    _info = info;
    final bool active = info.entitlements.active.containsKey(entitlementId);
    if (active != _isPremium) {
      _isPremium = active;
      SharedPreferences.getInstance().then((p) => p.setBool(_cacheKey, active));
    }
    notifyListeners();
  }

  /// Ana teklif (RevenueCat'te "current offering"). Yoksa null.
  Future<Offering?> currentOffering() async {
    if (!_configured) return null;
    final offerings = await Purchases.getOfferings();
    return offerings.current;
  }

  /// Ürünlerde ücretsiz denemeye hâlâ uygun mu? (Daha önce deneme kullananlar
  /// uygun değildir; ekranda "7 gün ücretsiz" yazısı buna göre gösterilir.)
  Future<Map<String, bool>> trialEligibility(List<String> productIds) async {
    if (!_configured || productIds.isEmpty) return {};
    try {
      final map = await Purchases.checkTrialOrIntroductoryPriceEligibility(productIds);
      return map.map((k, v) => MapEntry(k, v.status != IntroEligibilityStatus.introEligibilityStatusIneligible));
    } catch (_) {
      return {};
    }
  }

  /// Satın alır. Kullanıcı vazgeçerse `false`, başarılıysa `true` döner;
  /// diğer hatalar [PurchaseFailure] olarak fırlatılır.
  Future<bool> buy(Package package) async {
    try {
      final result = await Purchases.purchase(PurchaseParams.package(package));
      _apply(result.customerInfo);
      return _isPremium;
    } on PlatformException catch (e) {
      final code = PurchasesErrorHelper.getErrorCode(e);
      if (code == PurchasesErrorCode.purchaseCancelledError) return false;
      throw PurchaseFailure(code, e.message);
    }
  }

  /// Önceki satın almaları geri yükler. Premium bulunduysa `true`.
  Future<bool> restore() async {
    try {
      _apply(await Purchases.restorePurchases());
      return _isPremium;
    } on PlatformException catch (e) {
      throw PurchaseFailure(PurchasesErrorHelper.getErrorCode(e), e.message);
    }
  }

  @override
  void dispose() {
    _authSub?.cancel();
    Purchases.removeCustomerInfoUpdateListener(_apply);
    super.dispose();
  }
}

class PurchaseFailure implements Exception {
  final PurchasesErrorCode code;
  final String? message;
  PurchaseFailure(this.code, this.message);

  @override
  String toString() => message ?? code.name;
}
