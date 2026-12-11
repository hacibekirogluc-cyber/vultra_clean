import 'dart:ui' show ImageFilter;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:hive_flutter/hive_flutter.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_auth/firebase_auth.dart';

import 'l10n/labels.dart';
import 'market.dart';
import 'premium.dart';
import 'account_data.dart';
import 'ads.dart';
import 'app_lock.dart';
import 'finance.dart';
import 'quick_expense.dart';
import 'widgets/market_picker.dart';
import 'widgets/keyboard_kit.dart';
import 'theme/app_theme.dart';

// EKRAN IMPORTLARI
import 'screens/home_screen.dart';
import 'screens/analysis_screen.dart';
import 'notification_service.dart';
import 'screens/dashboard_screen.dart';
import 'screens/transactions_screen.dart';
import 'screens/banka_screen.dart';
import 'screens/login_screen.dart';
import 'screens/onboarding_screen.dart';
import 'screens/quick_setup_screen.dart';

// --- DEBT SINIFI (ana sayfa için sade model; banka ekranındaki tam modelle aynı JSON) ---
class Debt {
  String bankName;
  double amount;
  String type;
  int payDay;
  double monthlyInstallment;
  bool isPaidThisMonth;

  /// Banka ekranının tuttuğu diğer alanlar (limit, vade, ödenen taksit...).
  /// Ana sayfadan ödeme yapılıp kaydedildiğinde kaybolmasınlar diye aynen saklanır.
  final Map<String, dynamic> _extra;

  Debt({
    required this.bankName,
    required this.amount,
    required this.type,
    required this.payDay,
    this.monthlyInstallment = 0.0,
    this.isPaidThisMonth = false,
    Map<String, dynamic>? extra,
  }) : _extra = extra ?? const {};

  factory Debt.fromJson(Map<String, dynamic> json) => Debt(
    bankName: json['bankName'],
    amount: (json['amount'] as num).toDouble(),
    type: json['type'],
    payDay: json['payDay'],
    monthlyInstallment: ((json['monthlyInstallment'] ?? 0) as num).toDouble(),
    isPaidThisMonth: json['isPaidThisMonth'] ?? false,
    extra: Map<String, dynamic>.from(json),
  );

  Map<String, dynamic> toJson() => {
    ..._extra,
    'bankName': bankName,
    'amount': amount,
    'type': type,
    'payDay': payDay,
    'monthlyInstallment': monthlyInstallment,
    'isPaidThisMonth': isPaidThisMonth,
  };
}

// --- GLOBAL DEĞİŞKEN ---
List<Debt> myDebts = [];

void main() async {
  WidgetsFlutterBinding.ensureInitialized();

  await Firebase.initializeApp();
  await initializeDateFormatting();

  try {
    await NotificationService.init();
  } catch (e) {
    debugPrint("Bildirim başlatma hatası: $e");
  }

  await Hive.initFlutter();
  final incomes = await Hive.openBox('incomes');
  final investments = await Hive.openBox('investments');
  final spending = await Hive.openBox('spending');
  await Hive.openBox('settings');
  await Hive.openBox('transactions');

  final prefs = await SharedPreferences.getInstance();
  final bool hasExistingData = prefs.containsKey('saved_debts') ||
      incomes.isNotEmpty || investments.isNotEmpty || spending.isNotEmpty;
  await MarketSettings.instance.load(hasExistingData: hasExistingData);
  await PremiumService.instance.init();
  NotificationService.syncPaymentReminders(); // Premium ise ödeme günü hatırlatmaları
  await Finance.resetMonthlyIfNeeded();
  await AppLockSettings.instance.load();
  await QuickExpenseInbox.importPending(); // Eylem Düğmesi ile eklenenler
  await QuickSetupCard.load();
  AdsService.instance.init(); // beklemeden: izin formu ilk ekranın üstünde açılır

  runApp(const VultraApp());
}

class VultraApp extends StatelessWidget {
  const VultraApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      onGenerateTitle: (context) => context.l10n.appTitle,
      localizationsDelegates: const [
        AppLocalizations.delegate,
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      supportedLocales: AppLocalizations.supportedLocales,
      // Cihaz dili Türkçe değilse İngilizce
      localeResolutionCallback: (locale, supported) =>
          (locale?.languageCode == 'tr') ? const Locale('tr') : const Locale('en'),
      // Uygulama yalnızca koyu temada.
      theme: VTheme.dark(),
      darkTheme: VTheme.dark(),
      themeMode: ThemeMode.dark,
      builder: (context, child) => AppLockGate(child: KeyboardKit(child: child ?? const SizedBox.shrink())),
      home: const AuthWrapper(),
      routes: {
        '/login': (context) => const LoginScreen(),
        '/dashboard': (context) => const RootShell(),
      },
    );
  }
}

class AuthWrapper extends StatelessWidget {
  const AuthWrapper({super.key});

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<User?>(
      stream: FirebaseAuth.instance.authStateChanges(),
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return Scaffold(backgroundColor: context.vc.bg, body: const Center(child: CircularProgressIndicator()));
        }
        if (snapshot.hasData && snapshot.data != null) {
          return _AccountGate(key: ValueKey(snapshot.data!.uid));
        }
        return const LoginScreen();
      },
    );
  }
}

/// Ana ekrandan önce cihazdaki verinin oturum açık hesaba ait olmasını
/// sağlar (aynı telefonda başka hesapla girilince eski veri görünmesin).
class _AccountGate extends StatefulWidget {
  const _AccountGate({super.key});

  @override
  State<_AccountGate> createState() => _AccountGateState();
}

class _AccountGateState extends State<_AccountGate> {
  late final Future<void> _ready = AccountData.ensureForCurrentUser();

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<void>(
      future: _ready,
      builder: (context, snap) {
        if (snap.connectionState != ConnectionState.done) {
          return Scaffold(backgroundColor: context.vc.bg, body: const Center(child: CircularProgressIndicator()));
        }
        return const RootShell();
      },
    );
  }
}

class RootShell extends StatefulWidget {
  const RootShell({super.key});

  /// Seçili sekme. Ekranlar buradan sekme değiştirebilir (ör. "Tümü" → Harcamalar).
  static final ValueNotifier<int> tab = ValueNotifier(0);

  static void goTo(int index) => tab.value = index;

  @override
  State<RootShell> createState() => _RootShellState();
}

class _RootShellState extends State<RootShell> with WidgetsBindingObserver {
  /// Açılmış sekmeler bellekte kalır: geri dönüşte veri ve kurlar baştan
  /// yüklenmez, geçiş anında olur (eski sürümdeki takılmanın ana nedeni).
  final Set<int> _built = {0};

  int get _index => RootShell.tab.value;

  @override
  void initState() {
    super.initState();
    RootShell.tab.value = 0;
    RootShell.tab.addListener(_onTab);
    WidgetsBinding.instance.addObserver(this);
    MarketSettings.instance.addListener(_onMarketChanged);
    // İlk açılış: para birimi (yeni kullanıcı), ardından uygulama turu.
    WidgetsBinding.instance.addPostFrameCallback((_) => _firstRunFlow());
  }

  Future<void> _firstRunFlow() async {
    if (!mounted) return;
    if (!MarketSettings.instance.isChosen) {
      await showMarketPicker(context, firstRun: true);
    }
    if (!mounted) return;
    if (await Onboarding.shouldShow() && mounted) {
      await Onboarding.show(context);
    }
  }

  @override
  void dispose() {
    RootShell.tab.removeListener(_onTab);
    WidgetsBinding.instance.removeObserver(this);
    MarketSettings.instance.removeListener(_onMarketChanged);
    super.dispose();
  }

  void _onTab() {
    if (!mounted) return;
    setState(() => _built.add(_index));
    if (_index == 4) InterstitialAds.instance.naturalBreak(); // Analiz açıldı
  }

  void _onMarketChanged() {
    if (mounted) setState(() {});
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _importQuickExpenses();
  }

  /// Uygulama arka plandayken Eylem Düğmesi / Siri ile eklenenleri al.
  Future<void> _importQuickExpenses() async {
    final int added = await QuickExpenseInbox.importPending();
    if (added > 0 && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(context.l10n.quickAddedSnack(added))));
    }
  }

  Widget _screenForIndex(int i) {
    switch (i) {
      case 0: return const HomeScreen();
      case 1: return const DashboardScreen();
      case 2: return const TransactionsScreen();
      case 3: return const BankaScreen();
      default: return const AnalysisScreen();
    }
  }

  /// Banner Plan, Harcamalar ve Analiz'de; ana sayfa ve Borçlar reklamsız.
  bool get _bannerTab => _index == 1 || _index == 2 || _index == 4;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: AdsService.instance,
      builder: (context, _) {
        final bool showBanner = _bannerTab && AdsService.instance.canShowAds;
        return Scaffold(
          backgroundColor: context.vc.bg,
          // İçerik buzlu menünün arkasından akar; banner varken menü düz zeminde.
          extendBody: !showBanner,
          // Pazar değişince ekranlar yeni para birimiyle baştan kurulsun.
          body: KeyedSubtree(
            key: ValueKey(MarketSettings.instance.market),
            child: IndexedStack(
              index: _index,
              children: [
                for (int i = 0; i < 5; i++)
                  _built.contains(i) ? _screenForIndex(i) : const SizedBox.shrink(),
              ],
            ),
          ),
          bottomNavigationBar: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (showBanner) const VBannerAd(),
              _buildBottomNavBar(),
            ],
          ),
        );
      },
    );
  }

  Widget _buildBottomNavBar() {
    final l = context.l10n;
    return SafeArea(
      top: false,
      minimum: const EdgeInsets.fromLTRB(14, 0, 14, 10),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(26),
        child: BackdropFilter(
          filter: ImageFilter.blur(sigmaX: 26, sigmaY: 26),
          child: Container(
            height: 66,
            decoration: BoxDecoration(
              color: const Color(0xC7121622),
              borderRadius: BorderRadius.circular(26),
              border: Border.all(color: Colors.white.withValues(alpha: 0.09), width: 0.5),
            ),
            child: Row(
              children: [
                _navItem(0, VIcons.house, VIconsLine.house, l.navHome),
                _navItem(1, VIcons.wallet, VIconsLine.wallet, l.navPlan),
                _navItem(2, VIcons.listBullets, VIconsLine.listBullets, l.navSpending),
                _navItem(3, VIcons.creditCard, VIconsLine.creditCard, l.navAccounts),
                _navItem(4, VIcons.chartBar, VIconsLine.chartBar, l.navAnalysis),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _navItem(int i, IconData selectedIcon, IconData icon, String label) {
    final c = context.vc;
    final bool isSelected = _index == i;
    final Color color = isSelected ? Colors.white : c.textSubtle;
    return Expanded(
      child: GestureDetector(
        onTap: () {
          if (_index != i) HapticFeedback.selectionClick();
          RootShell.goTo(i);
        },
        behavior: HitTestBehavior.opaque,
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(isSelected ? selectedIcon : icon, size: 24, color: isSelected ? c.accent : color),
            const SizedBox(height: 4),
            Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(fontSize: 10.5, fontWeight: isSelected ? FontWeight.w600 : FontWeight.w500, color: color),
            ),
          ],
        ),
      ),
    );
  }
}
