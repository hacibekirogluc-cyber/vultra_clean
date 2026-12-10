import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:google_mobile_ads/google_mobile_ads.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'premium.dart';
import 'theme/app_theme.dart';

/// Ücretsiz sürümdeki reklamlar (AdMob).
///
/// - Premium kullanıcıya hiç reklam yüklenmez.
/// - Reklam birimi kimliği derlemede `--dart-define=ADMOB_BANNER_IOS=...` ile
///   verilir (Codemagic ortam değişkeni). Verilmezse: geliştirmede Google'ın
///   test reklamı gösterilir, yayın derlemesinde reklam kapalı kalır.
/// - Açılışta Google'ın izin formu (UMP) gerekiyorsa gösterilir; uygulama
///   izleme (ATT) sorusu da AdMob'daki "IDFA açıklama mesajı" ayarıyla bu
///   akışın içinde sorulur.
class AdsService extends ChangeNotifier {
  AdsService._();
  static final AdsService instance = AdsService._();

  static const String _bannerFromEnv = String.fromEnvironment('ADMOB_BANNER_IOS');
  // Google'ın herkese açık test banner kimliği (iOS).
  static const String _testBanner = 'ca-app-pub-3940256099942544/2934735716';

  bool _ready = false;
  bool _privacyOptionsRequired = false;

  static String? get bannerUnitId {
    if (!Platform.isIOS) return null;
    if (_bannerFromEnv.isNotEmpty) return _bannerFromEnv;
    return kReleaseMode ? null : _testBanner;
  }

  /// Reklam gösterilebilir mi: birim var, izin akışı bitti, kullanıcı Premium değil.
  bool get canShowAds => _ready && bannerUnitId != null && !PremiumService.instance.isPremium;

  /// Profil'de "Gizlilik seçenekleri" satırı gösterilsin mi.
  bool get privacyOptionsRequired => _privacyOptionsRequired;

  /// Açılışta çağrılır; uygulamanın açılmasını bekletmez.
  void init() {
    if (bannerUnitId == null) return;
    PremiumService.instance.addListener(notifyListeners);
    unawaited(_gatherConsentAndStart());
  }

  Future<void> _gatherConsentAndStart() async {
    final completer = Completer<void>();
    ConsentInformation.instance.requestConsentInfoUpdate(
      ConsentRequestParameters(),
      () async {
        await ConsentForm.loadAndShowConsentFormIfRequired((FormError? e) {
          if (e != null) debugPrint('İzin formu hatası: ${e.message}');
        });
        if (!completer.isCompleted) completer.complete();
      },
      (FormError e) {
        debugPrint('İzin bilgisi alınamadı: ${e.message}');
        if (!completer.isCompleted) completer.complete();
      },
    );
    await completer.future;

    _privacyOptionsRequired = await ConsentInformation.instance.getPrivacyOptionsRequirementStatus() ==
        PrivacyOptionsRequirementStatus.required;

    // Önceki oturumdan izin varsa form hatası olsa bile reklam istenebilir.
    if (await ConsentInformation.instance.canRequestAds()) {
      await MobileAds.instance.initialize();
      _ready = true;
      unawaited(InterstitialAds.instance.start());
    }
    notifyListeners();
  }

  /// Profil'deki "Gizlilik seçenekleri": izin tercihini yeniden açar.
  Future<void> showPrivacyOptions() async {
    await ConsentForm.showPrivacyOptionsForm((FormError? e) {
      if (e != null) debugPrint('Gizlilik formu hatası: ${e.message}');
    });
  }
}

/// Tam ekran (geçiş) reklamlar: yalnızca doğal duraklama anlarında ve seyrek.
///
/// Kurallar:
/// - Uygulama ilk açıldıktan sonraki 24 saat hiç gösterilmez.
/// - İki reklam arasında en az 4 dakika ve en az 3 doğal duraklama olur.
/// - Premium'da, izin yokken ya da birim tanımlı değilken hiç yüklenmez.
/// - Eylem Düğmesi / Arkaya Dokun / Siri kısayolu hiçbir zaman tetiklemez.
/// Birim kimliği `--dart-define=ADMOB_INTERSTITIAL_IOS=...` ile verilir.
class InterstitialAds {
  InterstitialAds._();
  static final InterstitialAds instance = InterstitialAds._();

  static const String _fromEnv = String.fromEnvironment('ADMOB_INTERSTITIAL_IOS');
  // Google'ın herkese açık test geçiş reklamı kimliği (iOS).
  static const String _testUnit = 'ca-app-pub-3940256099942544/4411468910';
  static const String _kFirstSeen = 'ads_first_seen_ms';
  static const Duration _grace = Duration(hours: 24);
  static const Duration _cooldown = Duration(minutes: 4);
  static const int _breaksBetween = 3;

  static String? get unitId {
    if (!Platform.isIOS) return null;
    if (_fromEnv.isNotEmpty) return _fromEnv;
    return kReleaseMode ? null : _testUnit;
  }

  InterstitialAd? _ad;
  bool _loading = false;
  bool _showing = false;
  DateTime? _firstSeen;
  DateTime? _lastShown;
  int _breaks = 0;

  bool get _allowed => unitId != null && AdsService.instance.canShowAds;

  /// İzin akışı bittikten sonra çağrılır.
  Future<void> start() async {
    if (unitId == null) return;
    final prefs = await SharedPreferences.getInstance();
    int? ms = prefs.getInt(_kFirstSeen);
    if (ms == null) {
      ms = DateTime.now().millisecondsSinceEpoch;
      await prefs.setInt(_kFirstSeen, ms);
    }
    _firstSeen = DateTime.fromMillisecondsSinceEpoch(ms);
    _load();
  }

  void _load() {
    if (_loading || _ad != null || !_allowed) return;
    _loading = true;
    InterstitialAd.load(
      adUnitId: unitId!,
      request: const AdRequest(),
      adLoadCallback: InterstitialAdLoadCallback(
        onAdLoaded: (ad) {
          _loading = false;
          _ad = ad;
        },
        onAdFailedToLoad: (error) {
          _loading = false;
          debugPrint('Geçiş reklamı yüklenemedi: ${error.message}');
        },
      ),
    );
  }

  /// Doğal bir duraklama anı (kayıt bitti, ödeme yapıldı, Analiz açıldı).
  /// Kurallar uygunsa, açılan sayfa kapandıktan sonra reklam gösterilir.
  void naturalBreak() {
    if (!_allowed) {
      _ad?.dispose();
      _ad = null;
      return;
    }
    _breaks++;
    final now = DateTime.now();
    final first = _firstSeen;
    final bool ok = !_showing &&
        first != null &&
        now.difference(first) >= _grace &&
        _breaks >= _breaksBetween &&
        (_lastShown == null || now.difference(_lastShown!) >= _cooldown);
    if (!ok) {
      _load();
      return;
    }
    final ad = _ad;
    if (ad == null) {
      _load();
      return;
    }
    _ad = null;
    _showing = true;
    _lastShown = now;
    _breaks = 0;
    ad.fullScreenContentCallback = FullScreenContentCallback(
      onAdDismissedFullScreenContent: (a) {
        a.dispose();
        _showing = false;
        _load();
      },
      onAdFailedToShowFullScreenContent: (a, e) {
        a.dispose();
        _showing = false;
        _load();
      },
    );
    // Alt sayfanın kapanma animasyonu bitsin.
    Future.delayed(const Duration(milliseconds: 450), () {
      if (AdsService.instance.canShowAds) {
        ad.show();
      } else {
        ad.dispose();
        _showing = false;
      }
    });
  }
}

/// Ekranın altındaki banner. Premium'da ya da reklam yokken hiç yer kaplamaz.
class VBannerAd extends StatefulWidget {
  const VBannerAd({super.key});

  @override
  State<VBannerAd> createState() => _VBannerAdState();
}

class _VBannerAdState extends State<VBannerAd> {
  BannerAd? _ad;
  bool _loaded = false;
  bool _loading = false;

  AdsService get _ads => AdsService.instance;

  @override
  void initState() {
    super.initState();
    _ads.addListener(_onAdsChanged);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _maybeLoad();
  }

  void _onAdsChanged() {
    if (!mounted) return;
    if (!_ads.canShowAds) {
      _disposeAd();
      setState(() {});
    } else {
      _maybeLoad();
    }
  }

  Future<void> _maybeLoad() async {
    if (_loading || _ad != null || !_ads.canShowAds) return;
    _loading = true;
    // Standart ince banner (320×50): ekranı olabildiğince az kaplar.
    final AdSize size = AdSize.banner;
    final ad = BannerAd(
      adUnitId: AdsService.bannerUnitId!,
      size: size,
      request: const AdRequest(),
      listener: BannerAdListener(
        onAdLoaded: (_) {
          if (mounted) setState(() => _loaded = true);
        },
        onAdFailedToLoad: (ad, error) {
          debugPrint('Banner yüklenemedi: ${error.message}');
          ad.dispose();
          if (mounted) setState(() { _ad = null; _loaded = false; });
        },
      ),
    );
    _ad = ad;
    _loading = false;
    await ad.load();
  }

  void _disposeAd() {
    _ad?.dispose();
    _ad = null;
    _loaded = false;
  }

  @override
  void dispose() {
    _ads.removeListener(_onAdsChanged);
    _disposeAd();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final ad = _ad;
    if (!_ads.canShowAds || ad == null || !_loaded) return const SizedBox.shrink();
    final c = context.vc;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
      child: Container(
        width: double.infinity,
        height: ad.size.height.toDouble(),
        alignment: Alignment.center,
        clipBehavior: Clip.antiAlias,
        decoration: BoxDecoration(color: c.surface, borderRadius: BorderRadius.circular(VRadius.md)),
        // Kenarlık yerleşimi etkilemesin diye ön plana çizilir.
        foregroundDecoration: BoxDecoration(
          borderRadius: BorderRadius.circular(VRadius.md),
          border: Border.all(color: c.border),
        ),
        child: SizedBox(
          width: ad.size.width.toDouble(),
          height: ad.size.height.toDouble(),
          child: AdWidget(ad: ad),
        ),
      ),
    );
  }
}
