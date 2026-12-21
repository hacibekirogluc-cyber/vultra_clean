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
import 'update_notice.dart';
import 'theme/theme_settings.dart';
import 'widgets/expense_sheet.dart';

export 'debt.dart' show Debt;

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
  await ThemeSettings.instance.load();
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

  static final ThemeData _light = VTheme.light();
  static final ThemeData _dark = VTheme.dark();

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<ThemeMode>(
      valueListenable: ThemeSettings.instance,
      builder: (context, mode, _) => _app(mode),
    );
  }

  Widget _app(ThemeMode mode) {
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
      // Açık ve koyu görünüm; varsayılan telefonun ayarı (Profil › Görünüm).
      theme: _light,
      darkTheme: _dark,
      themeMode: mode,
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

  /// Cüzdanda bir kart açıkken alt menü aşağı çekilir.
  static final ValueNotifier<bool> barHidden = ValueNotifier(false);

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
    RootShell.barHidden.value = false;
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
    final bool shown = await Onboarding.showIfNeeded(context);
    if (!shown && mounted) await UpdateNotice.check(context);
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
    await Finance.resetMonthlyIfNeeded();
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

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: AdsService.instance,
      builder: (context, _) {
        // İnce banner tüm sekmelerde (Premium'da ve izin yoksa gizli).
        final bool showBanner = AdsService.instance.canShowAds;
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
              ValueListenableBuilder<bool>(
                valueListenable: RootShell.barHidden,
                builder: (context, hidden, _) => _hideable(hidden, collapse: showBanner, child: _buildBottomNavBar()),
              ),
            ],
          ),
        );
      },
    );
  }

  /// Menüyü gizler: içerik arkasından akıyorsa kayar, banner varken yer açar.
  Widget _hideable(bool hidden, {required bool collapse, required Widget child}) {
    final duration = MediaQuery.disableAnimationsOf(context) ? Duration.zero : const Duration(milliseconds: 420);
    if (collapse) {
      return AnimatedSize(
        duration: duration,
        curve: Curves.easeOutCubic,
        alignment: Alignment.topCenter,
        child: hidden ? SizedBox(width: double.infinity, height: MediaQuery.paddingOf(context).bottom) : child,
      );
    }
    return IgnorePointer(
      ignoring: hidden,
      child: AnimatedSlide(offset: hidden ? const Offset(0, 1.5) : Offset.zero, duration: duration, curve: Curves.easeOutCubic, child: child),
    );
  }

  /// Buzlu cam menü ve yanında harcama ekleme düğmesi.
  Widget _buildBottomNavBar() {
    final l = context.l10n;
    final c = context.vc;
    return SafeArea(
      top: false,
      minimum: const EdgeInsets.fromLTRB(12, 0, 12, 12),
      child: MediaQuery.withClampedTextScaling(
        maxScaleFactor: 1.1,
        child: Row(
          children: [
            Expanded(
              child: VGlass(
                radius: 26,
                height: 60,
                blur: 20,
                padding: const EdgeInsets.all(5),
                child: Row(
                  children: [
                    _navItem(0, VIcons.house, VIconsLine.house, l.navHome),
                    _navItem(1, VIcons.wallet, VIconsLine.wallet, l.navPlan),
                    _navItem(2, VIcons.listBullets, VIconsLine.listBullets, l.navSpending),
                    _navItem(3, VIcons.creditCard, VIconsLine.creditCard, l.navAccounts),
                    _navItem(4, VIcons.chartPieSlice, VIconsLine.chartPieSlice, l.navAnalysis),
                  ],
                ),
              ),
            ),
            const SizedBox(width: 8),
            Semantics(
              button: true,
              label: l.homeAddExpense,
              child: GestureDetector(
                onTap: () {
                  HapticFeedback.lightImpact();
                  showExpenseSheet(context);
                },
                child: VGlass(
                  radius: 28,
                  width: 56,
                  height: 56,
                  blur: 20,
                  child: Icon(VIconsLine.plus, size: 26, color: c.text),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _navItem(int i, IconData selectedIcon, IconData icon, String label) {
    final c = context.vc;
    final bool isSelected = _index == i;
    final Color color = isSelected ? c.text : c.textMuted;
    void select() {
      if (_index != i) HapticFeedback.selectionClick();
      RootShell.goTo(i);
    }
    return Expanded(
      child: Semantics(
        selected: isSelected,
        button: true,
        label: label,
        onTap: select,
        excludeSemantics: true,
        child: GestureDetector(
          onTap: select,
          behavior: HitTestBehavior.opaque,
          child: AnimatedContainer(
            duration: MediaQuery.disableAnimationsOf(context) ? Duration.zero : const Duration(milliseconds: 220),
            curve: Curves.easeOutCubic,
            decoration: BoxDecoration(
              color: c.text.withValues(alpha: isSelected ? 0.08 : 0),
              borderRadius: BorderRadius.circular(22),
            ),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(isSelected ? selectedIcon : icon, size: 21, color: color),
                const SizedBox(height: 3),
                FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(label, maxLines: 1, style: TextStyle(fontFamily: VText.systemFamily(11), fontSize: 10.5, height: 1.2, fontWeight: FontWeight.w600, color: color)),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
