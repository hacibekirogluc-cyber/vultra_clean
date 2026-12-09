import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter/services.dart';
import 'package:hive_flutter/hive_flutter.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:intl/intl.dart';
import 'dart:convert';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_auth/firebase_auth.dart';

import 'l10n/labels.dart';
import 'market.dart';
import 'premium.dart';
import 'ads.dart';
import 'widgets/market_picker.dart';
import 'theme/app_theme.dart';

// EKRAN IMPORTLARI
import 'screens/analysis_screen.dart';
import 'screens/profile_screen.dart';
import 'notification_service.dart';
import 'screens/dashboard_screen.dart';
import 'screens/transactions_screen.dart';
import 'screens/banka_screen.dart';
import 'screens/login_screen.dart';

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

// --- MERKEZİ VERİ KASASI ---
class AppData {
  static double totalTargets = 0.0;
  static double thisMonthInstallments = 0.0;
  static double assigned = 0.0;
  static double spent = 0.0;

  // 'name' kayıtlarda kimlik olarak saklanır; ekranda categoryLabel ile çevrilir.
  static List<Map<String, dynamic>> categories = [
    {'name': 'Kira', 'icon': Icons.key_rounded, 'color': const Color(0xFF5C6BC0)},
    {'name': 'Yemek', 'icon': Icons.fastfood_rounded, 'color': const Color(0xFFFF9800)},
    {'name': 'Market', 'icon': Icons.local_mall_rounded, 'color': const Color(0xFF4CAF50)},
    {'name': 'Kahve', 'icon': Icons.coffee_rounded, 'color': const Color(0xFF8D6E63)},
    {'name': 'Yakıt', 'icon': Icons.local_gas_station_rounded, 'color': const Color(0xFF607D8B)},
    {'name': 'Fatura', 'icon': Icons.bolt_rounded, 'color': const Color(0xFFE91E63)},
    {'name': 'Maaş', 'icon': Icons.monetization_on_rounded, 'color': const Color(0xFF4CAF50)},
  ];
}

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
  await ThemeController.instance.load();
  AdsService.instance.init(); // beklemeden: izin formu ilk ekranın üstünde açılır

  runApp(const VultraApp());
}

class VultraApp extends StatelessWidget {
  const VultraApp({super.key});

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<ThemeMode>(
      valueListenable: ThemeController.instance,
      builder: (context, mode, _) => MaterialApp(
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
        theme: VTheme.light(),
        darkTheme: VTheme.dark(),
        themeMode: mode,
        home: const AuthWrapper(),
        routes: {
          '/login': (context) => const LoginScreen(),
          '/dashboard': (context) => const RootShell(),
        },
      ),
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
          return const Scaffold(body: Center(child: CircularProgressIndicator()));
        }
        if (snapshot.hasData && snapshot.data != null) {
          return const RootShell();
        }
        return const LoginScreen();
      },
    );
  }
}

class RootShell extends StatefulWidget {
  const RootShell({super.key});
  @override
  State<RootShell> createState() => _RootShellState();
}

class _RootShellState extends State<RootShell> {
  int _index = 0;
  final GlobalKey<_HomeScreenState> _homeKey = GlobalKey();

  @override
  void initState() {
    super.initState();
    MarketSettings.instance.addListener(_onMarketChanged);
    // Yeni kullanıcıya ilk açılışta para birimi sorulur.
    if (!MarketSettings.instance.isChosen) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) showMarketPicker(context, firstRun: true);
      });
    }
  }

  @override
  void dispose() {
    MarketSettings.instance.removeListener(_onMarketChanged);
    super.dispose();
  }

  void _onMarketChanged() {
    if (mounted) setState(() {});
  }

  Widget _screenForIndex(int i) {
    switch (i) {
      case 0: return HomeScreen(key: _homeKey);
      case 1: return const DashboardScreen();
      case 2: return const TransactionsScreen();
      case 3: return const BankaScreen();
      case 4: return const AnalysisScreen();
      default: return HomeScreen(key: _homeKey);
    }
  }

  /// Banner Plan, Harcamalar ve Analiz'de; ana sayfa ve Hesaplar reklamsız.
  bool get _bannerTab => _index == 1 || _index == 2 || _index == 4;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: AdsService.instance,
      builder: (context, _) {
        final bool showBanner = _bannerTab && AdsService.instance.canShowAds;
        return Scaffold(
          // Banner varken içerik banner'ın arkasına kaymasın.
          extendBody: !showBanner,
          // Pazar değişince ekranlar yeni para birimiyle baştan kurulsun.
          body: KeyedSubtree(
            key: ValueKey(MarketSettings.instance.market),
            child: _screenForIndex(_index),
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
    final c = context.vc;
    return SafeArea(
      minimum: const EdgeInsets.fromLTRB(16, 0, 16, 12),
      child: Container(
        height: 64,
        decoration: BoxDecoration(
          color: c.raised.withValues(alpha: c.isDark ? 0.96 : 0.98),
          borderRadius: BorderRadius.circular(c.isDark ? VRadius.card : 999),
          border: Border.all(color: c.border),
          boxShadow: c.shadow,
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.spaceAround,
          children: [
            _navItem(0, Icons.home_rounded, l.navHome),
            _navItem(1, Icons.account_tree_rounded, l.navPlan),
            _navItem(2, Icons.receipt_long_rounded, l.navSpending),
            _navItem(3, Icons.account_balance_rounded, l.navAccounts),
            _navItem(4, Icons.insights_rounded, l.navAnalysis),
          ],
        ),
      ),
    );
  }

  Widget _navItem(int i, IconData icon, String label) {
    final c = context.vc;
    final bool isSelected = _index == i;
    final Color color = isSelected ? c.accent : c.textSubtle;
    return Expanded(
      child: GestureDetector(
        onTap: () {
          setState(() => _index = i);
          if (i == 0) {
            _homeKey.currentState?._loadAndRefresh();
          }
        },
        behavior: HitTestBehavior.opaque,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 22, color: color),
            const SizedBox(height: 4),
            Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 10.5,
                fontWeight: isSelected ? FontWeight.w600 : FontWeight.w500,
                color: color,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

enum _SummaryDetail { totalDebt, installments }

class _HomeScreenState extends State<HomeScreen> {
  bool _isCalendarExpanded = false;
  bool _isUpcomingExpanded = true;

  MarketSettings get _m => MarketSettings.instance;

  @override
  void initState() {
    super.initState();
    _loadAndRefresh();
  }

  String _getGreeting() {
    final l = context.l10n;
    var hour = DateTime.now().hour;
    if (hour < 12) return l.greetingMorning;
    if (hour < 18) return l.greetingAfternoon;
    return l.greetingEvening;
  }

  List<Debt> _getUpcomingDebts() {
    int today = DateTime.now().day;
    return myDebts.where((d) =>
      d.payDay >= today &&
      d.payDay <= (today + 7) &&
      !d.isPaidThisMonth
    ).toList()..sort((a, b) => a.payDay.compareTo(b.payDay));
  }

  Future<void> _loadAndRefresh() async {
    final prefs = await SharedPreferences.getInstance();
    String? savedData = prefs.getString('saved_debts');
    if (!mounted) return;

    if (savedData != null) {
      final List<dynamic> decoded = jsonDecode(savedData);
      setState(() {
        myDebts = decoded.map((d) => Debt.fromJson(d)).toList();
        _calculateTotals();
      });
    } else {
      _calculateTotals();
    }
  }

  void _calculateTotals() {
    double totalDebt = 0;
    double monthInstallment = 0;
    double totalSpending = 0;
    double totalPaid = 0;

    for (var d in myDebts) {
      totalDebt += d.amount;
      double currentInstallment = (d.type == DebtType.loan) ? d.monthlyInstallment : d.amount;
      monthInstallment += currentInstallment;
      if (d.isPaidThisMonth) {
        totalPaid += currentInstallment;
      }
    }

    try {
      if (Hive.isBoxOpen('spending')) {
        var box = Hive.box('spending');
        totalSpending = 0;
        for (var item in box.values) {
          totalSpending += (item['amount'] ?? 0);
        }
      }
    } catch (e) { debugPrint("Hive Hatası: $e"); }

    setState(() {
      AppData.totalTargets = totalDebt;
      AppData.thisMonthInstallments = monthInstallment;
      AppData.assigned = totalSpending;
      AppData.spent = totalPaid;
    });
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final c = context.vc;
    // Gündüz: başlık renk geçişinin üstünde beyaz; gece: düz zeminde normal yazı.
    final bool onHero = c.heroGradient != null;
    final Color headFg = onHero ? Colors.white : c.text;
    final Color headFgMuted = onHero ? Colors.white.withValues(alpha: 0.8) : c.textMuted;

    return Container(
      color: c.bg,
      child: Stack(
        children: [
          const VHeroBackground(height: 340),
          Scaffold(
            backgroundColor: Colors.transparent,
            appBar: AppBar(
              backgroundColor: Colors.transparent,
              systemOverlayStyle: onHero ? SystemUiOverlayStyle.light : null,
              titleSpacing: 20,
              title: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    "${_getGreeting()}, ${FirebaseAuth.instance.currentUser?.displayName ?? l.defaultUserName}",
                    style: TextStyle(color: headFgMuted, fontSize: 13, fontWeight: FontWeight.w400),
                  ),
                  Text(
                    "Vultra",
                    style: TextStyle(color: headFg, fontWeight: FontWeight.w600, fontSize: 20, letterSpacing: -0.4),
                  ),
                ],
              ),
              actions: [
                IconButton(
                  icon: Icon(Icons.refresh_rounded, color: headFg),
                  onPressed: _loadAndRefresh,
                ),
                IconButton(
                  icon: Icon(Icons.person_outline_rounded, color: headFg),
                  onPressed: () {
                    Navigator.push(
                      context,
                      MaterialPageRoute(builder: (context) => const ProfileScreen()),
                    );
                  },
                ),
                const SizedBox(width: 8),
              ],
            ),
            body: RefreshIndicator(
              onRefresh: _loadAndRefresh,
              child: SingleChildScrollView(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: Column(
                  children: [
                    const SizedBox(height: 8),
                    _buildHeroFigure(headFg, headFgMuted),
                    const SizedBox(height: 20),
                    _buildSummarySection(),
                    const SizedBox(height: 12),
                    _buildUpcomingSection(),
                    const SizedBox(height: 12),
                    _buildCollapsibleCalendar(),
                    const SizedBox(height: 110),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  /// Başlıktaki büyük rakam: bu ay ödenecek toplam ve kısa durum mesajı.
  Widget _buildHeroFigure(Color fg, Color fgMuted) {
    final l = context.l10n;
    final c = context.vc;
    final double progress = AppData.thisMonthInstallments > 0 ? (AppData.spent / AppData.thisMonthInstallments) : 0;
    final String message = progress > 0.8 ? l.motivationMostlyPaid : l.motivationOnTrack;

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(l.homeInstallments, style: TextStyle(color: fgMuted, fontSize: 13, fontWeight: FontWeight.w500)),
          const SizedBox(height: 6),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(_m.moneyWhole(AppData.thisMonthInstallments), style: VText.display(c, size: 40).copyWith(color: fg)),
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Icon(Icons.auto_awesome_rounded, size: 14, color: fgMuted),
              const SizedBox(width: 6),
              Expanded(child: Text(message, style: TextStyle(color: fgMuted, fontSize: 13))),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildSummarySection() {
    final l = context.l10n;
    final c = context.vc;
    final double progress = AppData.thisMonthInstallments > 0 ? (AppData.spent / AppData.thisMonthInstallments) : 0;
    final String monthTitle = DateFormat('MMMM yyyy', context.dateLocale).format(DateTime.now());

    return VCard(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(l.homeMonthSummary(monthTitle), style: VText.heading(c)),
          const SizedBox(height: 14),
          GridView.count(
            padding: EdgeInsets.zero,
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            crossAxisCount: 2,
            childAspectRatio: 1.75,
            mainAxisSpacing: 10,
            crossAxisSpacing: 10,
            children: [
              _infoBox(l.homeTotalDebt, _m.moneyWhole(AppData.totalTargets), Icons.account_balance_wallet_rounded, c.accent,
                  () => _showSummaryDetail(_SummaryDetail.totalDebt)),
              _infoBox(l.homeInstallments, _m.moneyWhole(AppData.thisMonthInstallments), Icons.calendar_month_rounded, c.warning,
                  () => _showSummaryDetail(_SummaryDetail.installments)),
              _infoBox(l.homeSpending, _m.moneyWhole(AppData.assigned), Icons.shopping_bag_rounded, c.danger, null),
              _infoBox(l.homePaid, _m.moneyWhole(AppData.spent), Icons.check_circle_rounded, c.success, null),
            ],
          ),
          const SizedBox(height: 18),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(l.homePaymentProgress, style: VText.caption(c)),
              Text(NumberFormat.percentPattern(context.dateLocale).format(progress.clamp(0, 1)),
                  style: VText.amount(c, size: 12, color: c.accent)),
            ],
          ),
          const SizedBox(height: 8),
          ClipRRect(
            borderRadius: BorderRadius.circular(4),
            child: TweenAnimationBuilder<double>(
              tween: Tween(begin: 0, end: progress.clamp(0, 1).toDouble()),
              duration: const Duration(milliseconds: 800),
              curve: Curves.easeOutCubic,
              builder: (context, v, _) => LinearProgressIndicator(value: v, minHeight: 6),
            ),
          ),
          const SizedBox(height: 18),
          Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: _showQuickExpense,
                  icon: const Icon(Icons.add_rounded, size: 18),
                  label: Text(l.homeAddExpense, maxLines: 1, overflow: TextOverflow.ellipsis),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: ElevatedButton.icon(
                  onPressed: () => _showSummaryDetail(_SummaryDetail.installments),
                  icon: const Icon(Icons.check_rounded, size: 18),
                  label: Text(l.homePayDebt, maxLines: 1, overflow: TextOverflow.ellipsis),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _infoBox(String title, String value, IconData icon, Color color, VoidCallback? onTap) {
    final c = context.vc;
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(VRadius.md),
        child: Ink(
          padding: const EdgeInsets.all(12),
          decoration: c.inset(radius: VRadius.md),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Row(
                children: [
                  Icon(icon, color: color, size: 16),
                  const SizedBox(width: 6),
                  Expanded(child: Text(title, maxLines: 1, overflow: TextOverflow.ellipsis, style: VText.caption(c))),
                  if (onTap != null) Icon(Icons.chevron_right_rounded, size: 16, color: c.textSubtle),
                ],
              ),
              FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerLeft,
                child: Text(value, style: VText.amount(c, size: 18)),
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _showQuickExpense() {
    final l = context.l10n;
    final TextEditingController amountCtrl = TextEditingController();
    String selectedCat = AppData.categories[1]['name'];

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      builder: (sheetContext) => Padding(
        padding: EdgeInsets.only(bottom: MediaQuery.of(sheetContext).viewInsets.bottom, left: 24, right: 24, top: 12),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const VSheetHandle(),
            Text(l.quickExpenseTitle, style: VText.title(sheetContext.vc, size: 18)),
            const SizedBox(height: 20),
            TextField(
              controller: amountCtrl,
              autofocus: true,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              decoration: InputDecoration(hintText: l.amountHint(_m.symbol)),
            ),
            const SizedBox(height: 12),
            DropdownButtonFormField<String>(
              initialValue: selectedCat,
              items: AppData.categories
                  .map((c) => DropdownMenuItem(value: c['name'] as String, child: Text(categoryLabel(l, c['name'] as String))))
                  .toList(),
              onChanged: (v) => selectedCat = v!,
            ),
            const SizedBox(height: 24),
            ElevatedButton(
              onPressed: () async {
                if (amountCtrl.text.isNotEmpty) {
                  var box = Hive.box('spending');
                  await box.add({
                    'amount': MarketSettings.parseDecimal(amountCtrl.text),
                    'category': selectedCat,
                    'date': DateTime.now().toIso8601String(),
                  });
                  if (!sheetContext.mounted) return;
                  Navigator.pop(sheetContext);
                  _loadAndRefresh();
                }
              },
              child: Text(l.save),
            ),
            const SizedBox(height: 30),
          ],
        ),
      ),
    );
  }

  void _showSummaryDetail(_SummaryDetail detail) {
    final l = context.l10n;
    final c = context.vc;
    final String title = detail == _SummaryDetail.totalDebt ? l.homeTotalDebt : l.homeInstallments;

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      builder: (sheetContext) {
        Widget content;

        if (detail == _SummaryDetail.totalDebt) {
          content = Column(
            children: myDebts.isEmpty
              ? [Padding(padding: const EdgeInsets.all(20), child: Text(l.homeNoDebts, style: VText.body(c, color: c.textMuted)))]
              : myDebts.map((d) => ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: VIconBox(Icons.account_balance_rounded, color: c.accent),
                  title: Text(d.bankName),
                  subtitle: Text(debtTypeLabel(l, d.type)),
                  trailing: Text(_m.money(d.amount), style: VText.amount(c)),
                )).toList(),
          );
        } else {
          content = Column(
            children: myDebts.isEmpty
              ? [Padding(padding: const EdgeInsets.all(20), child: Text(l.homeNoInstallments, style: VText.body(c, color: c.textMuted)))]
              : myDebts.map((d) {
                  return ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: VIconBox(Icons.calendar_today_rounded, color: d.isPaidThisMonth ? c.success : c.warning),
                    title: Text(d.bankName),
                    subtitle: Text(d.isPaidThisMonth ? l.statusPaid : l.statusAwaitingPayment),
                    trailing: d.isPaidThisMonth
                      ? Icon(Icons.check_circle_rounded, color: c.success)
                      : OutlinedButton(
                          style: OutlinedButton.styleFrom(minimumSize: const Size(64, 36), padding: const EdgeInsets.symmetric(horizontal: 14)),
                          onPressed: () async {
                            d.isPaidThisMonth = true;
                            final prefs = await SharedPreferences.getInstance();
                            await prefs.setString('saved_debts', jsonEncode(myDebts.map((e) => e.toJson()).toList()));
                            NotificationService.syncPaymentReminders();
                            if (!sheetContext.mounted) return;
                            Navigator.pop(sheetContext);
                            _loadAndRefresh();
                          },
                          child: Text(l.pay),
                        ),
                  );
                }).toList(),
          );
        }

        return DraggableScrollableSheet(
          initialChildSize: 0.5,
          maxChildSize: 0.9,
          minChildSize: 0.3,
          expand: false,
          builder: (context, scrollController) => SingleChildScrollView(
            controller: scrollController,
            padding: const EdgeInsets.fromLTRB(24, 12, 24, 24),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const VSheetHandle(),
                Text(l.detailsTitle(title), style: VText.title(c, size: 18)),
                const SizedBox(height: 12),
                const Divider(),
                const SizedBox(height: 4),
                content,
                const SizedBox(height: 30),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _sectionHeader(String title, bool expanded, VoidCallback onTap) {
    final c = context.vc;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(VRadius.card),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 14, 12, 14),
        child: Row(
          children: [
            Expanded(child: Text(title, style: VText.heading(c))),
            Icon(expanded ? Icons.keyboard_arrow_up_rounded : Icons.keyboard_arrow_down_rounded, color: c.textSubtle),
          ],
        ),
      ),
    );
  }

  Widget _buildUpcomingSection() {
    final l = context.l10n;
    final c = context.vc;
    final upcoming = _getUpcomingDebts();
    return VCard(
      padding: EdgeInsets.zero,
      child: Column(
        children: [
          _sectionHeader(l.homeUpcomingPayments, _isUpcomingExpanded,
              () => setState(() => _isUpcomingExpanded = !_isUpcomingExpanded)),
          if (_isUpcomingExpanded) ...[
            Divider(height: 1, color: c.border),
            upcoming.isEmpty
            ? Padding(padding: const EdgeInsets.all(20), child: Text(l.homeNoPayments, style: VText.caption(c)))
            : ListView.separated(
                shrinkWrap: true,
                padding: const EdgeInsets.symmetric(vertical: 4),
                physics: const NeverScrollableScrollPhysics(),
                itemCount: upcoming.length,
                separatorBuilder: (_, _) => Divider(height: 1, indent: 64, color: c.border),
                itemBuilder: (context, index) {
                  final d = upcoming[index];
                  final bool isLoan = d.type == DebtType.loan;
                  double amountToShow = isLoan ? d.monthlyInstallment : d.amount;
                  String label = isLoan ? l.loanInstallment : l.creditCardDebt;

                  return ListTile(
                    dense: true,
                    leading: Container(
                      width: 36,
                      height: 36,
                      alignment: Alignment.center,
                      decoration: c.tint(c.danger),
                      child: Text("${d.payDay}", style: VText.amount(c, size: 13, color: c.danger)),
                    ),
                    title: Text(d.bankName),
                    subtitle: Text(label),
                    trailing: Text(_m.money(amountToShow), style: VText.amount(c, size: 14)),
                  );
                },
              ),
          ],
        ],
      ),
    );
  }

  Widget _buildCollapsibleCalendar() {
    final l = context.l10n;
    final c = context.vc;
    final int today = DateTime.now().day;
    return VCard(
      padding: EdgeInsets.zero,
      child: Column(
        children: [
          _sectionHeader(l.homePaymentCalendar, _isCalendarExpanded,
              () => setState(() => _isCalendarExpanded = !_isCalendarExpanded)),
          if (_isCalendarExpanded)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
              child: GridView.builder(
                shrinkWrap: true,
                padding: EdgeInsets.zero,
                physics: const NeverScrollableScrollPhysics(),
                gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: 7,
                  mainAxisSpacing: 6,
                  crossAxisSpacing: 6,
                ),
                itemCount: 31,
                itemBuilder: (context, index) {
                  int day = index + 1;

                  List<Debt> daysDebts = myDebts.where((d) => d.payDay == day).toList();
                  bool hasDebt = daysDebts.isNotEmpty;
                  bool isFullyPaid = hasDebt && daysDebts.every((d) => d.isPaidThisMonth);

                  BoxDecoration deco = BoxDecoration(
                    color: c.surfaceAlt,
                    borderRadius: BorderRadius.circular(VRadius.xs),
                    border: day == today ? Border.all(color: c.accent) : null,
                  );
                  Color textColor = c.textSubtle;

                  if (isFullyPaid) {
                    deco = c.tint(c.success, radius: VRadius.xs);
                    textColor = c.success;
                  } else if (hasDebt) {
                    deco = c.tint(c.danger, radius: VRadius.xs);
                    textColor = c.danger;
                  }

                  return GestureDetector(
                    onTap: hasDebt ? () => _showDayDetails(day, daysDebts) : null,
                    child: Container(
                      decoration: deco,
                      child: Center(
                        child: Text("$day", style: VText.amount(c, size: 12, color: textColor, weight: FontWeight.w500)),
                      ),
                    ),
                  );
                },
              ),
            ),
        ],
      ),
    );
  }

  void _showDayDetails(int day, List<Debt> debts) {
    final l = context.l10n;
    final c = context.vc;
    showModalBottomSheet(
      context: context,
      builder: (context) => Padding(
        padding: const EdgeInsets.fromLTRB(24, 12, 24, 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const VSheetHandle(),
            Text(l.dayPaymentsTitle(day), style: VText.title(c, size: 18)),
            const SizedBox(height: 12),
            const Divider(),
            ...debts.map((d) => ListTile(
              contentPadding: EdgeInsets.zero,
              title: Text(d.bankName),
              subtitle: Text(debtTypeLabel(l, d.type)),
              trailing: Text(_m.money(d.type == DebtType.loan ? d.monthlyInstallment : d.amount), style: VText.amount(c)),
            )),
            const SizedBox(height: 20),
          ],
        ),
      ),
    );
  }
}
