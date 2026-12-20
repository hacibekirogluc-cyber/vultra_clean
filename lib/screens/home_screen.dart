import 'dart:math' as math;

import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/cupertino.dart' show CupertinoSliverRefreshControl;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:hive_flutter/hive_flutter.dart';
import 'package:intl/intl.dart';

import '../categories.dart';
import '../currency_service.dart';
import '../debt.dart';
import '../finance.dart';
import '../l10n/labels.dart';
import '../main.dart' show RootShell;
import '../market.dart';
import '../statement/statement_reader.dart';
import '../theme/app_theme.dart';
import '../widgets/bank_card.dart';
import '../widgets/debt_detail.dart';
import '../widgets/expense_sheet.dart';
import '../widgets/statement_sheet.dart';
import 'banka_screen.dart';
import 'profile_screen.dart';
import 'quick_setup_screen.dart';

/// Ana sayfa: cüzdan.
///
/// Üstte ay sonunda kalan para ve ayın çizgisi; altında cepte üst üste duran
/// kartlar. Karta dokununca kart yukarı uçar, ayrıntısı açılır.
class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> with SingleTickerProviderStateMixin {
  /// Cüzdanda görünen en fazla kart ve kartların üst üste binme payı.
  static const int _maxCards = 5;
  static const double _step = 58;
  static const double _trayHeight = 88;

  final Box _incomes = Hive.box('incomes');
  final Box _investments = Hive.box('investments');
  final Box _spending = Hive.box('spending');

  List<Debt> _debts = [];
  MarketQuotes _quotes = CurrencyService.last;

  late final AnimationController _open = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 560),
    reverseDuration: const Duration(milliseconds: 420),
  );
  late final CurvedAnimation _flight = CurvedAnimation(
    parent: _open,
    curve: const Cubic(0.22, 1.12, 0.36, 1),
    reverseCurve: const Cubic(0.22, 1, 0.36, 1).flipped,
  );

  final GlobalKey _stackKey = GlobalKey();
  final GlobalKey _walletKey = GlobalKey();

  /// Açık kart ve uçuşun başladığı yükseklik.
  String? _openId;
  double _from = 0;

  MarketSettings get _m => MarketSettings.instance;

  @override
  void initState() {
    super.initState();
    Finance.debtsRevision.addListener(_loadDebts);
    _loadDebts();
    _refreshQuotes();
  }

  @override
  void dispose() {
    Finance.debtsRevision.removeListener(_loadDebts);
    _flight.dispose();
    _open.dispose();
    super.dispose();
  }

  Future<void> _loadDebts() async {
    final debts = await DebtStore.load();
    if (!mounted) return;
    setState(() => _debts = debts);
    if (_openId != null && !debts.any((d) => d.id == _openId)) _closeCard(); // kredi bitti ya da silindi
  }

  Future<void> _refreshQuotes() async {
    final q = await CurrencyService().fetch();
    if (mounted) setState(() => _quotes = q);
  }

  Future<void> _refresh() async {
    await Future.wait([_loadDebts(), _refreshQuotes()]);
  }

  // --- KART AÇMA -----------------------------------------------------------

  void _openCard(Debt d, int index) {
    if (_openId != null) return;
    final wallet = _walletKey.currentContext?.findRenderObject() as RenderBox?;
    final stack = _stackKey.currentContext?.findRenderObject() as RenderBox?;
    if (wallet == null || stack == null) return;
    HapticFeedback.lightImpact();
    setState(() {
      _openId = d.id;
      _from = wallet.localToGlobal(Offset.zero, ancestor: stack).dy + index * _step;
    });
    RootShell.barHidden.value = true;
    if (MediaQuery.disableAnimationsOf(context)) {
      _open.value = 1;
    } else {
      _open.forward(from: 0);
    }
  }

  Future<void> _closeCard() async {
    RootShell.barHidden.value = false;
    if (MediaQuery.disableAnimationsOf(context)) {
      _open.value = 0;
    } else {
      await _open.reverse();
    }
    if (mounted) setState(() => _openId = null);
  }

  void _editOpenCard(Debt d) {
    _closeCard();
    RootShell.goTo(3);
    BankaScreen.editRequest.value = d.id;
  }

  /// Ekstre yüklendikten sonra ilgili kart cüzdanda açılır.
  Future<void> _upload() async {
    final String? cardId = await uploadStatement(context);
    if (cardId == null || !mounted) return;
    await _loadDebts();
    if (!mounted) return;
    final cards = _walletCards(DateTime.now());
    final int i = cards.indexWhere((d) => d.id == cardId);
    if (i < 0) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _openCard(cards[i], i);
    });
  }

  // --- HESAPLAR ------------------------------------------------------------

  double get _totalDebt => _debts.fold(0.0, (s, d) => s + math.max(0.0, d.amount));

  /// Ödeme sırası: en yakın bekleyen ödeme önde, ödenenler arkada.
  List<Debt> _byDue(DateTime now) => [..._debts]..sort((a, b) {
      final int wait = (a.due > 0 && !a.isPaidThisMonth ? 0 : 1) - (b.due > 0 && !b.isPaidThisMonth ? 0 : 1);
      return wait != 0 ? wait : a.nextDue(now).compareTo(b.nextDue(now));
    });

  /// Arkadan öne: son eleman cebin hemen üstündeki kart.
  List<Debt> _walletCards(DateTime now) => _byDue(now).take(_maxCards).toList().reversed.toList();

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Listenable.merge([_incomes.listenable(), _investments.listenable(), _spending.listenable()]),
      builder: (context, _) => _build(context),
    );
  }

  Widget _build(BuildContext context) {
    final l = context.l10n;
    final c = context.vc;
    final now = DateTime.now();
    final double top = MediaQuery.paddingOf(context).top;

    final double income = Finance.monthlyNetIncome(_incomes, now.year, now.month);
    final split = Finance.monthSpendingSplit(_spending, now.year, now.month);
    final double remaining = Finance.monthEnd(income: income, cashSpending: split.cash, debts: _debts.map((d) => d.toJson()), now: now);
    final double payments = income - split.cash - remaining;
    final double assets = Finance.assetsValue(_investments, now.year, now.month, _quotes);
    final double dueNow = _debts.where((d) => d.isDueThisMonth(now)).fold(0.0, (s, d) => s + d.due);

    final cards = _walletCards(now);
    final int openIndex = _debts.indexWhere((d) => d.id == _openId);
    final Debt? open = openIndex < 0 ? null : _debts[openIndex];

    return PopScope(
      canPop: _openId == null,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _closeCard();
      },
      child: AnnotatedRegion<SystemUiOverlayStyle>(
        value: VTheme.overlay(c),
        child: Material(
          color: c.bg,
          child: Stack(
            key: _stackKey,
            children: [
              IgnorePointer(
                ignoring: _openId != null,
                child: ExcludeSemantics(
                  excluding: _openId != null,
                  child: CustomScrollView(
                    physics: const AlwaysScrollableScrollPhysics(parent: BouncingScrollPhysics()),
                    slivers: [
                      CupertinoSliverRefreshControl(onRefresh: _refresh),
                      _moving(up: true, child: _hero(l, c, now, top: top, income: income, remaining: remaining, due: dueNow)),
                      if (cards.isEmpty)
                        VSliverBox(padding: const EdgeInsets.fromLTRB(16, 22, 16, 0), child: _emptyWallet(l, c))
                      else
                        SliverToBoxAdapter(child: _wallet(l, c, now, cards, dueNow)),
                      _moving(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            if (_debts.length > _maxCards)
                              TextButton(onPressed: () => RootShell.goTo(3), child: Text(l.homeMoreAccounts(_debts.length - _maxCards))),
                            ValueListenableBuilder<bool>(
                              valueListenable: QuickSetupCard.visible,
                              builder: (context, show, _) => show ? _quickSetupCard(l, c) : const SizedBox.shrink(),
                            ),
                            VSectionHeader(l.homeActivity, action: _spending.isEmpty ? null : l.seeAll, onAction: () => RootShell.goTo(2)),
                            Padding(padding: const EdgeInsets.symmetric(horizontal: 16), child: _ledger(l, c)),
                            Padding(
                              padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
                              child: _budget(l, c, now, income: income, cash: split.cash, card: split.card, payments: payments, remaining: remaining, assets: assets),
                            ),
                            SizedBox(height: 40 + MediaQuery.paddingOf(context).bottom),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              if (open != null) ..._openCardLayers(open, top),
              Positioned(top: top + 8, left: 16, right: 16, child: _topBar(l, open)),
            ],
          ),
        ),
      ),
    );
  }

  /// Kart açılırken yana çekilen bölüm: üsttekiler yukarı, alttakiler aşağı.
  Widget _moving({required Widget child, bool up = false}) {
    return SliverToBoxAdapter(
      child: AnimatedBuilder(
        animation: _flight,
        builder: (context, child) {
          final double t = _flight.value;
          return Opacity(
            opacity: (1 - t * 1.8).clamp(0.0, 1.0),
            child: Transform.translate(offset: Offset(0, t * (up ? -40 : 160)), child: child),
          );
        },
        child: child,
      ),
    );
  }

  List<Widget> _openCardLayers(Debt open, double top) {
    final double target = top + 64;
    return [
      AnimatedBuilder(
        animation: _flight,
        builder: (context, child) {
          final double t = _flight.value.clamp(0.0, 1.0);
          return Positioned(
            top: target + BankCardFace.height + 46 * (1 - t),
            left: 0,
            right: 0,
            bottom: -46 * (1 - t),
            child: Opacity(opacity: ((t - 0.25) / 0.75).clamp(0.0, 1.0), child: child),
          );
        },
        child: DebtDetailView(
          key: ValueKey(open.id),
          debt: open,
          bottomPadding: 32 + MediaQuery.paddingOf(context).bottom,
        ),
      ),
      AnimatedBuilder(
        animation: _flight,
        builder: (context, _) {
          final double t = _flight.value;
          return Positioned(
            top: _from + (target - _from) * t,
            left: 16,
            right: 16,
            child: GestureDetector(
              onTap: _closeCard,
              // Kart cepten çıkar gibi büyür: önce üst şerit, sonra tamamı.
              child: ClipRect(
                child: Align(
                  alignment: Alignment.topCenter,
                  heightFactor: (BankCardFace.strip / BankCardFace.height + t * 2).clamp(0.0, 1.0),
                  child: MediaQuery.withClampedTextScaling(maxScaleFactor: 1.15, child: BankCardFace(open, detail: t)),
                ),
              ),
            ),
          );
        },
      ),
    ];
  }

  // --- ÜST DÜĞMELER --------------------------------------------------------

  Widget _topBar(AppLocalizations l, Debt? open) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        VGlassIconButton(
          icon: open != null ? VIconsLine.caretLeft : VIconsLine.calendarBlank,
          label: open != null ? l.back : l.homePaymentCalendar,
          onTap: open != null ? _closeCard : _showCalendar,
        ),
        VGlassIconButton(
          icon: open != null ? VIconsLine.pencilSimple : VIconsLine.userCircle,
          label: open != null ? l.detailEdit : l.profileTitle,
          onTap: open != null ? () => _editOpenCard(open) : () => Navigator.push(context, MaterialPageRoute(builder: (_) => const ProfileScreen())),
        ),
      ],
    );
  }

  // --- BAŞLIK --------------------------------------------------------------

  String _greeting(AppLocalizations l) {
    final hour = DateTime.now().hour;
    if (hour < 12) return l.greetingMorning;
    if (hour < 18) return l.greetingAfternoon;
    return l.greetingEvening;
  }

  Widget _hero(AppLocalizations l, VColors c, DateTime now, {required double top, required double income, required double remaining, required double due}) {
    final bool hasIncome = income > 0;
    final double figure = hasIncome ? remaining : due;
    // Yuvarlama kuruşu 100'e taşımasın diye tutar önce tam kuruşa çevrilir.
    final int cents = (figure * 100).round();
    final String whole = _m.moneyWhole(cents ~/ 100);
    final String fraction = NumberFormat('00').format(cents.abs() % 100);
    final int days = DateUtils.getDaysInMonth(now.year, now.month);
    final double perDay = math.max(0.0, remaining) / (days - now.day + 1);
    final String name = Firebase.apps.isEmpty ? '' : (FirebaseAuth.instance.currentUser?.displayName?.split(' ').first ?? '');

    return Padding(
      padding: EdgeInsets.fromLTRB(20, top + 8, 20, 0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Üst düğmelerin arasında; sayfayla birlikte kayar.
          Container(
            height: 44,
            margin: const EdgeInsets.only(bottom: 14),
            padding: const EdgeInsets.symmetric(horizontal: 52),
            alignment: Alignment.center,
            child: name.isEmpty ? null : Text('${_greeting(l)}, $name', maxLines: 1, overflow: TextOverflow.ellipsis, style: VText.heading(c)),
          ),
          Text(hasIncome ? l.homeRemaining : l.homeDueThisMonth, style: VText.body(c, color: c.textMuted)),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(cents < 0 && cents > -100 ? '-$whole' : whole, style: VText.display(c, size: 52).copyWith(color: figure < 0 ? c.danger : c.text)),
                Padding(
                  padding: const EdgeInsets.only(left: 2, top: 7),
                  child: Text('${_m.isTR ? ',' : '.'}$fraction', style: VText.display(c, size: 24).copyWith(color: figure < 0 ? c.danger : c.text)),
                ),
              ],
            ),
          ),
          _monthLine(l, c, now, days),
          if (hasIncome)
            Row(children: [
              Expanded(child: Text(l.homeSpendToday, style: VText.body(c, color: c.textMuted))),
              Text(_m.moneyWhole(perDay.floorToDouble()), style: VText.amount(c, weight: FontWeight.w600)),
            ])
          else
            Align(
              alignment: Alignment.centerLeft,
              child: GestureDetector(
                onTap: () => RootShell.goTo(1),
                child: VChip(children: [
                  Icon(VIcons.plus, size: 14, color: c.accent),
                  const SizedBox(width: 6),
                  Text(l.homeAddIncomeHint, style: VText.label(c, color: c.text)),
                ]),
              ),
            ),
        ],
      ),
    );
  }

  /// Ay tek çizgi: geçen günler dolu, ödeme günleri bankanın renginde nokta.
  Widget _monthLine(AppLocalizations l, VColors c, DateTime now, int days) {
    return Semantics(
      button: true,
      label: l.homePaymentCalendar,
      excludeSemantics: true,
      child: GestureDetector(
        onTap: _showCalendar,
        behavior: HitTestBehavior.opaque,
        child: SizedBox(
          height: 44,
          width: double.infinity,
          child: CustomPaint(
            painter: _MonthLinePainter(
              passed: now.day / days,
              marks: [
                for (final d in _debts)
                  if (d.isDueThisMonth(now)) ((d.nextDue(now).day - 0.5) / days, cardInk(d.bankName)),
              ],
              colors: c,
            ),
          ),
        ),
      ),
    );
  }

  // --- CÜZDAN --------------------------------------------------------------

  Widget _wallet(AppLocalizations l, VColors c, DateTime now, List<Debt> cards, double dueNow) {
    final double front = (cards.length - 1) * _step;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 20, 16, 0),
      child: MediaQuery.withClampedTextScaling(
        maxScaleFactor: 1.15,
        child: SizedBox(
          key: _walletKey,
          height: front + BankCardFace.strip + _trayHeight,
          child: AnimatedBuilder(
            animation: _flight,
            builder: (context, _) {
              final double t = _flight.value;
              final double slide = t * MediaQuery.sizeOf(context).height;
              return Stack(
                clipBehavior: Clip.none,
                children: [
                  for (final (i, d) in cards.indexed)
                    Positioned(
                      top: i * _step,
                      left: 0,
                      right: 0,
                      child: Visibility(
                        visible: d.id != _openId,
                        maintainSize: true,
                        maintainAnimation: true,
                        maintainState: true,
                        child: Transform.translate(
                          offset: Offset(0, slide),
                          child: GestureDetector(
                            onTap: () => _openCard(d, i),
                            child: ClipRect(
                              clipper: const _StripClipper(),
                              child: Align(
                                alignment: Alignment.topCenter,
                                heightFactor: (BankCardFace.strip + 30) / BankCardFace.height,
                                child: BankCardFace(d, detail: 0),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  Positioned(
                    top: front + BankCardFace.strip,
                    left: -16,
                    right: -16,
                    child: Transform.translate(
                      offset: Offset(0, slide),
                      child: _tray(l, c, dueNow),
                    ),
                  ),
                ],
              );
            },
          ),
        ),
      ),
    );
  }

  /// Kartların girdiği cep: sayfanın zemini, yalnızca üst kenarı belli.
  Widget _tray(AppLocalizations l, VColors c, double dueNow) {
    const radius = BorderRadius.vertical(top: Radius.circular(22));
    return Container(
      height: _trayHeight,
      padding: const EdgeInsets.only(top: 0.7),
      decoration: BoxDecoration(
        color: c.isDark ? c.borderStrong : c.bg,
        borderRadius: radius,
        boxShadow: const [BoxShadow(color: Color(0x2E000000), blurRadius: 14, offset: Offset(0, -5))],
      ),
      child: Container(
        padding: const EdgeInsets.fromLTRB(20, 12, 16, 0),
        decoration: BoxDecoration(color: c.bg, borderRadius: radius),
        child: Row(children: [
          Expanded(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(dueNow > 0 ? l.homeDueThisMonth : l.homeNothingDue, maxLines: 1, overflow: TextOverflow.ellipsis, style: VText.label(c)),
                FittedBox(fit: BoxFit.scaleDown, alignment: Alignment.centerLeft, child: Text(_m.moneyWhole(dueNow), style: VText.display(c, size: 26))),
              ],
            ),
          ),
          const SizedBox(width: 10),
          StatementReader.isAvailable ? _pill(l.statementUpload, _upload) : _pill(l.addAction, () => RootShell.goTo(3)),
        ]),
      ),
    );
  }

  Widget _pill(String label, VoidCallback onTap) => ElevatedButton(
        style: ElevatedButton.styleFrom(
          minimumSize: const Size(0, 44),
          padding: const EdgeInsets.symmetric(horizontal: 18),
          textStyle: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600, letterSpacing: -0.2),
        ),
        onPressed: onTap,
        child: Text(label),
      );

  Widget _emptyWallet(AppLocalizations l, VColors c) {
    final bool canUpload = StatementReader.isAvailable;
    return VCard(
      padding: const EdgeInsets.fromLTRB(20, 24, 20, 14),
      child: Column(
        children: [
          SizedBox(
            height: 104,
            width: 190,
            child: Stack(children: [
              for (final (i, color) in const [Color(0xFFC01722), Color(0xFF1D4C9E), Color(0xFF006B45)].indexed)
                Positioned(
                  top: i * 22.0,
                  left: (2 - i) * 7.0,
                  right: (2 - i) * 7.0,
                  height: 60,
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      color: color,
                      borderRadius: BorderRadius.circular(9),
                      boxShadow: const [BoxShadow(color: Color(0x33000000), blurRadius: 8, offset: Offset(0, -1))],
                    ),
                  ),
                ),
            ]),
          ),
          const SizedBox(height: 12),
          Text(l.walletEmptyTitle, textAlign: TextAlign.center, style: VText.title(c)),
          const SizedBox(height: 8),
          Text(canUpload ? l.walletEmptyBodyTR : l.walletEmptyBodyUS, textAlign: TextAlign.center, style: VText.body(c, color: c.textMuted)),
          const SizedBox(height: 18),
          if (canUpload) ...[
            SizedBox(
              width: double.infinity,
              child: ElevatedButton(onPressed: _upload, child: Text(l.statementUpload)),
            ),
            TextButton(onPressed: () => RootShell.goTo(3), child: Text(l.walletAddManual)),
          ] else
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: SizedBox(width: double.infinity, child: ElevatedButton(onPressed: () => RootShell.goTo(3), child: Text(l.walletAddManual))),
            ),
        ],
      ),
    );
  }

  // --- AY ÖZETİ ------------------------------------------------------------

  Widget _budget(AppLocalizations l, VColors c, DateTime now,
      {required double income, required double cash, required double card, required double payments, required double remaining, required double assets}) {
    final String month = capFirst(DateFormat('MMMM', context.dateLocale).format(now), context.dateLocale);
    final bool hasIncome = income > 0;
    return VCard(
      padding: const EdgeInsets.all(18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(children: [
            Expanded(child: Text(l.homeBudgetTitle(month), style: VText.heading(c))),
            if (hasIncome) Text(l.homeBudgetIncome(_m.moneyWhole(income)), style: VText.label(c)),
          ]),
          if (hasIncome) ...[
            const SizedBox(height: 12),
            VMeter(height: 10, parts: [(cash / income, c.accent), (payments / income, c.warning)]),
          ],
          const SizedBox(height: 14),
          Row(children: [
            Expanded(child: _legend(c, c.accent, l.homeSpendingCash, cash)),
            const SizedBox(width: 8),
            Expanded(child: _legend(c, c.warning, l.legendDebts, payments)),
            if (hasIncome) ...[
              const SizedBox(width: 8),
              Expanded(child: _legend(c, c.track, l.legendLeft, math.max(0.0, remaining))),
            ],
          ]),
          if (card > 0) ...[
            const SizedBox(height: 14),
            Text(l.homeCardSpendNote(_m.moneyWhole(card)), style: VText.label(c)),
          ],
          if (assets > 0 || _totalDebt > 0) ...[
            const SizedBox(height: 14),
            Divider(color: c.border),
            const SizedBox(height: 12),
            _total(c, l.homeTotalDebt, _totalDebt, () => RootShell.goTo(3)),
            if (assets > 0) ...[const SizedBox(height: 10), _total(c, l.homeNetWorth, assets - _totalDebt, () => RootShell.goTo(1))],
          ],
        ],
      ),
    );
  }

  Widget _total(VColors c, String label, double value, VoidCallback onTap) => GestureDetector(
        onTap: onTap,
        behavior: HitTestBehavior.opaque,
        child: Row(children: [
          Expanded(child: Text(label, style: VText.body(c, color: c.textMuted))),
          Text(_m.moneyWhole(value), style: VText.amount(c)),
          const SizedBox(width: 6),
          Icon(VIconsLine.caretRight, size: 14, color: c.textSubtle),
        ]),
      );

  Widget _legend(VColors c, Color color, String label, double value) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(children: [
          Container(width: 9, height: 9, decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(5))),
          const SizedBox(width: 6),
          Flexible(child: Text(label, maxLines: 1, overflow: TextOverflow.ellipsis, style: VText.label(c))),
        ]),
        const SizedBox(height: 3),
        FittedBox(fit: BoxFit.scaleDown, alignment: Alignment.centerLeft, child: Text(_m.moneyWhole(value), style: VText.amount(c, size: 17))),
      ],
    );
  }

  /// "Tek tuşla harcama kur" tanıtım kartı; kurulunca ya da kapatılınca kaybolur.
  Widget _quickSetupCard(AppLocalizations l, VColors c) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
      child: VCard(
        onTap: () => openQuickSetup(context),
        padding: const EdgeInsets.fromLTRB(14, 14, 6, 14),
        child: Row(
          children: [
            const VTile(icon: VIcons.handTap, color: Color(0xFFE08A1E), size: 44),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(l.homeQsTitle, style: VText.heading(c)),
                  const SizedBox(height: 3),
                  Text(l.homeQsBody, style: VText.label(c)),
                ],
              ),
            ),
            IconButton(
              onPressed: QuickSetupCard.hide,
              tooltip: l.close,
              icon: Icon(VIcons.x, size: 18, color: c.textSubtle),
            ),
          ],
        ),
      ),
    );
  }

  // --- HAREKETLER ----------------------------------------------------------

  Widget _ledger(AppLocalizations l, VColors c) {
    // Son beş kayıt, en yeni üstte; hepsi Harcama sekmesinde.
    final entries = <MapEntry<dynamic, Map>>[];
    for (final key in _spending.keys) {
      final v = _spending.get(key);
      if (v is Map && Finance.dateOf(v) != null) entries.add(MapEntry(key, v));
    }
    if (entries.isEmpty) {
      return VEmptyState(
        icon: VIcons.receipt,
        title: l.homeNoActivityTitle,
        body: l.homeNoActivityBody,
        actionLabel: l.homeAddExpense,
        onAction: () => showExpenseSheet(context),
      );
    }
    entries.sort((a, b) => Finance.dateOf(b.value)!.compareTo(Finance.dateOf(a.value)!));

    final Map<String, String> banks = {for (final d in _debts) d.id: d.bankName};
    return VGroup(children: [
      for (final e in entries.take(5))
        VLedgerRow(
          leading: SpendTile(categoryId: e.value['category']?.toString(), note: e.value['note']?.toString(), size: 36),
          title: spendTitle(l, e.value),
          subtitle: _activityLine(l, e.value, banks[Finance.cardOf(e.value)]),
          amount: _m.money(e.value['amount'] as num),
          onTap: () => showExpenseSheet(context, existingKey: e.key, existing: e.value),
        ),
    ]);
  }

  /// "Bugün, Garanti BBVA"; nakit harcamada kartın yerine kategori.
  String _activityLine(AppLocalizations l, Map item, String? bank) {
    final now = DateTime.now();
    final date = Finance.dateOf(item)!;
    final day = DateTime(date.year, date.month, date.day);
    final String when = day == DateTime(now.year, now.month, now.day)
        ? l.today
        : day == DateTime(now.year, now.month, now.day - 1)
            ? l.yesterday
            : DateFormat('d MMMM', context.dateLocale).format(day);
    final String category = categoryLabel(l, (item['category'] ?? 'Diğer').toString());
    final String? detail = bank ?? (spendTitle(l, item) == category ? null : category);
    return detail == null ? when : l.dateAndWhen(when, detail);
  }

  // --- ÖDEME TAKVİMİ -------------------------------------------------------

  /// Ayın günleri ve altında bu ayın ödemeleri; satıra dokununca kart açılır.
  void _showCalendar() {
    final l = context.l10n;
    final now = DateTime.now();
    final int days = DateUtils.getDaysInMonth(now.year, now.month);
    final int offset = DateTime(now.year, now.month).weekday - 1; // pazartesi başlar
    final list = _byDue(now);
    DateTime dayOf(Debt d) => d.isPaidThisMonth ? DateTime(now.year, now.month, d.payDay.clamp(1, days)) : d.nextDue(now);

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (sheetContext) {
        final c = sheetContext.vc;
        return DraggableScrollableSheet(
          initialChildSize: 0.8,
          maxChildSize: 1,
          minChildSize: 0.4,
          expand: false,
          builder: (context, scroll) => ListView(
            controller: scroll,
            padding: EdgeInsets.fromLTRB(20, 12, 20, 24 + MediaQuery.paddingOf(context).bottom),
            children: [
              const VSheetHandle(),
              Text(l.homePaymentCalendar, style: VText.title(c)),
              const SizedBox(height: 4),
              Text(capFirst(DateFormat('MMMM yyyy', context.dateLocale).format(now), context.dateLocale), style: VText.body(c, color: c.textMuted)),
              const SizedBox(height: 16),
              GridView.count(
                crossAxisCount: 7,
                shrinkWrap: true,
                padding: EdgeInsets.zero,
                physics: const NeverScrollableScrollPhysics(),
                mainAxisSpacing: 6,
                crossAxisSpacing: 6,
                children: [
                  for (int i = 0; i < offset; i++) const SizedBox.shrink(),
                  for (int day = 1; day <= days; day++)
                    Builder(builder: (_) {
                      final due = list.where((d) => dayOf(d) == DateTime(now.year, now.month, day)).toList();
                      final bool paid = due.isNotEmpty && due.every((d) => d.isPaidThisMonth);
                      final Color? fill = due.isEmpty ? null : (paid ? c.success : cardInk(due.first.bankName));
                      return Container(
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          color: fill ?? c.surfaceAlt,
                          shape: BoxShape.circle,
                          border: day == now.day ? Border.all(color: c.text, width: 2) : null,
                        ),
                        child: Text('$day',
                            style: VText.amount(c, size: 14, color: fill == null ? c.text : (paid ? c.bg : Colors.white), weight: fill == null ? FontWeight.w500 : FontWeight.w700)),
                      );
                    }),
                ],
              ),
              const SizedBox(height: 20),
              if (list.isEmpty)
                Text(l.homeNoDebtsHint, style: VText.body(c, color: c.textMuted))
              else
                VGroup(children: [
                  for (final d in list)
                    VLedgerRow(
                      leading: VTile(icon: d.isLoan ? VIcons.bank : (d.isOverdraft ? VIcons.percent : VIcons.creditCard), color: cardInk(d.bankName), size: 36),
                      title: d.bankName,
                      subtitle: dueLine(context, d),
                      amount: _m.moneyWhole(d.isPaidThisMonth ? (d.paidAmount ?? d.due) : d.due),
                      amountColor: d.isPaidThisMonth ? c.success : null,
                      onTap: () {
                        Navigator.pop(sheetContext);
                        openDebtDetail(this.context, d);
                      },
                    ),
                ]),
            ],
          ),
        );
      },
    );
  }
}

/// Kartın yalnızca altını keser; üst ve yan gölgesi görünür kalır.
class _StripClipper extends CustomClipper<Rect> {
  const _StripClipper();

  @override
  Rect getClip(Size size) => Rect.fromLTRB(-30, -30, size.width + 30, size.height);

  @override
  bool shouldReclip(_StripClipper old) => false;
}

class _MonthLinePainter extends CustomPainter {
  const _MonthLinePainter({required this.passed, required this.marks, required this.colors});

  /// Ayın geçen kısmı (0..1).
  final double passed;

  /// (yer 0..1, banka rengi).
  final List<(double, Color)> marks;
  final VColors colors;

  @override
  void paint(Canvas canvas, Size size) {
    final double y = size.height / 2;
    final line = Paint()
      ..strokeWidth = 4
      ..strokeCap = StrokeCap.round;
    canvas.drawLine(Offset(2, y), Offset(size.width - 2, y), line..color = colors.track);
    canvas.drawLine(Offset(2, y), Offset((size.width * passed).clamp(2, size.width - 2), y), line..color = colors.text);
    for (final (at, color) in marks) {
      final center = Offset((size.width * at).clamp(8, size.width - 8), y);
      canvas.drawCircle(center, 9, Paint()..color = colors.bg);
      canvas.drawCircle(center, 6.5, Paint()..color = color);
      if (colors.isDark) {
        canvas.drawCircle(
          center,
          6.5,
          Paint()
            ..style = PaintingStyle.stroke
            ..color = const Color(0x66FFFFFF),
        );
      }
    }
  }

  @override
  bool shouldRepaint(_MonthLinePainter old) => old.passed != passed || old.colors != colors || old.marks.toString() != marks.toString();
}
