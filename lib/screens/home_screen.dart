import 'dart:math' as math;
import 'dart:ui' as ui;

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
import '../widgets/month_curve.dart';
import '../widgets/spend_ring.dart';
import '../widgets/statement_sheet.dart';
import 'banka_screen.dart';
import 'profile_screen.dart';
import 'quick_setup_screen.dart';

/// Ana sayfa.
///
/// Üstte ay sonunda kalan para ve ayın eğrisi; altında yana kayan gerçek
/// kartlar ve renkli kutular. Karta dokununca kart yukarı uçar, sayfa kartın
/// rengine döner, ayrıntısı açılır.
class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> with SingleTickerProviderStateMixin {
  /// Ortadaki kartın genişlik payı; yanlarda öbür kartların kenarı görünür.
  static const double _cardFraction = 0.87;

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
  final PageController _cards = PageController(viewportFraction: _cardFraction);

  /// Sayfanın kaydırılma miktarı (üst çubuk için).
  final ValueNotifier<double> _offset = ValueNotifier(0);
  final ValueNotifier<double> _heroH = ValueNotifier(0);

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
    _cards.dispose();
    _offset.dispose();
    _heroH.dispose();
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

  Future<void> _openCard(Debt d, int index) async {
    if (_openId != null) return;
    if (_cards.hasClients && (_cards.page ?? 0).round() != index) {
      await _cards.animateToPage(index, duration: const Duration(milliseconds: 260), curve: Curves.easeOutCubic);
      if (!mounted || _openId != null) return;
    }
    final wallet = _walletKey.currentContext?.findRenderObject() as RenderBox?;
    final stack = _stackKey.currentContext?.findRenderObject() as RenderBox?;
    if (wallet == null || stack == null) return;
    HapticFeedback.lightImpact();
    setState(() {
      _openId = d.id;
      _from = wallet.localToGlobal(Offset.zero, ancestor: stack).dy;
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
    final cards = _byDue(DateTime.now());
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

    final cards = _byDue(now);
    final int openIndex = _debts.indexWhere((d) => d.id == _openId);
    final Debt? open = openIndex < 0 ? null : _debts[openIndex];

    return PopScope(
      canPop: _openId == null,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _closeCard();
      },
      child: AnnotatedRegion<SystemUiOverlayStyle>(
        value: VTheme.overlay(VColors.hero),
        child: Material(
          color: c.bg,
          child: Stack(
            key: _stackKey,
            children: [
              // Kart ışığı: öndeki kartın rengi, kartların altında zemine akar.
              AnimatedBuilder(
                animation: Listenable.merge([_offset, _heroH, _cards]),
                builder: (context, _) {
                  final bool wallet = cards.isNotEmpty;
                  final double solid = math.max(top + 200, _heroH.value + (wallet ? _walletHead + BankCardFace.height * 0.4 : -24));
                  final double tail = wallet ? BankCardFace.height * 0.6 + 150 : 240;
                  final double off = _offset.value;
                  if (off > solid + tail) return const SizedBox.shrink();
                  return Positioned(top: -off - VGlow.lead, left: 0, right: 0, child: VGlow(color: _glowColor(cards), solid: solid, tail: tail));
                },
              ),
              IgnorePointer(
                ignoring: _openId != null,
                child: ExcludeSemantics(
                  excluding: _openId != null,
                  child: NotificationListener<ScrollNotification>(
                    onNotification: (n) {
                      if (n.depth == 0 && n.metrics.axis == Axis.vertical) _offset.value = n.metrics.pixels;
                      return false;
                    },
                    child: CustomScrollView(
                      physics: const AlwaysScrollableScrollPhysics(parent: BouncingScrollPhysics()),
                      slivers: [
                        CupertinoSliverRefreshControl(onRefresh: _refresh),
                        _moving(
                          up: true,
                          child: VMeasure(onHeight: (v) => _heroH.value = v, child: _hero(l, now, cards, top: top, income: income, remaining: remaining, due: dueNow)),
                        ),
                        if (cards.isEmpty)
                          VSliverBox(padding: const EdgeInsets.symmetric(horizontal: 16), child: _emptyWallet(l, c))
                        else
                          _moving(child: _wallet(l, c, cards)),
                        _moving(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              _board(l, c, now),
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
                              SizedBox(height: 110 + MediaQuery.paddingOf(context).bottom),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              _scrollBar(l, income > 0 ? l.homeRemaining : l.homeDueThisMonth, income > 0 ? remaining : dueNow, top, cards),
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
    final double target = top + CardStage.cardTop;
    final double stage = CardStage.heightFor(top);
    final double inset = MediaQuery.sizeOf(context).width * (1 - _cardFraction) / 2 + 5;
    return [
      // Sayfanın üstü kartın rengine döner, altı düz zemin olur.
      AnimatedBuilder(
        animation: _flight,
        builder: (context, child) => Positioned.fill(
          child: Opacity(opacity: (_flight.value * 1.6).clamp(0.0, 1.0), child: child),
        ),
        child: Column(children: [
          CardStage(open),
          Expanded(child: ColoredBox(color: context.vc.bg, child: const SizedBox.expand())),
        ]),
      ),
      AnimatedBuilder(
        animation: _flight,
        builder: (context, child) {
          final double t = _flight.value.clamp(0.0, 1.0);
          return Positioned(
            top: stage + 46 * (1 - t),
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
        builder: (context, child) {
          final double t = _flight.value;
          final double side = math.max(0.0, inset + (16 - inset) * t);
          return Positioned(top: _from + (target - _from) * t, left: side, right: side, child: child!);
        },
        child: GestureDetector(
          onTap: _closeCard,
          child: MediaQuery.withClampedTextScaling(maxScaleFactor: 1.15, child: BankCardFace(open)),
        ),
      ),
    ];
  }

  // --- ÜST DÜĞMELER --------------------------------------------------------

  /// Öndeki kartın rengi; kaydırırken iki kartın arasında yumuşakça geçer.
  Color _glowColor(List<Debt> cards) {
    if (cards.isEmpty) return VGlow.brand;
    final double page = _cards.hasClients && _cards.position.haveDimensions ? (_cards.page ?? 0) : 0;
    final int a = page.floor().clamp(0, cards.length - 1), b = page.ceil().clamp(0, cards.length - 1);
    return Color.lerp(cardInk(cards[a].bankName), cardInk(cards[b].bankName), (page - a).clamp(0.0, 1.0))!;
  }

  /// "Kartlarım" satırının yüksekliği (kart ışığının bittiği yeri bulmak için).
  static const double _walletHead = 50;

  /// Kaydırınca beliren, kartın koyu tonunda çubuk: ay sonunda kalan hep görünür.
  Widget _scrollBar(AppLocalizations l, String label, double value, double top, List<Debt> cards) {
    const h = VColors.hero;
    return AnimatedBuilder(
      animation: Listenable.merge([_offset, _flight, _cards]),
      builder: (context, child) {
        final double t = ((_offset.value - 70) / 40).clamp(0.0, 1.0) * (1 - _flight.value).clamp(0.0, 1.0);
        if (t == 0) return const SizedBox.shrink();
        return Positioned(
          top: 0,
          left: 0,
          right: 0,
          child: Opacity(
            opacity: t,
            child: ClipRect(
              child: BackdropFilter(
                filter: ui.ImageFilter.blur(sigmaX: 24, sigmaY: 24),
                child: ColoredBox(color: VGlow.deepOf(_glowColor(cards)).withValues(alpha: 0.9), child: child),
              ),
            ),
          ),
        );
      },
      child: Container(
        height: top + 60,
        padding: EdgeInsets.fromLTRB(72, top, 72, 0),
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Text(label, style: VText.caption(h)),
            Text(_m.moneyWhole(value.floorToDouble()), style: VText.amount(h, size: 18, weight: FontWeight.w700)),
          ]),
        ),
      ),
    );
  }

  Widget _topBar(AppLocalizations l, Debt? open) {
    return Theme(
      data: Theme.of(context).copyWith(extensions: const [VColors.hero]),
      child: Row(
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
      ),
    );
  }

  // --- BAŞLIK --------------------------------------------------------------

  String _greeting(AppLocalizations l) {
    final hour = DateTime.now().hour;
    if (hour < 12) return l.greetingMorning;
    if (hour < 18) return l.greetingAfternoon;
    return l.greetingEvening;
  }

  Widget _hero(AppLocalizations l, DateTime now, List<Debt> cards, {required double top, required double income, required double remaining, required double due}) {
    const h = VColors.hero;
    final bool hasIncome = income > 0;
    final double figure = hasIncome ? remaining : due;
    // Yuvarlama kuruşu 100'e taşımasın diye tutar önce tam kuruşa çevrilir.
    final int cents = (figure * 100).round();
    final String whole = _m.moneyWhole(cents ~/ 100);
    final String fraction = NumberFormat('00').format(cents.abs() % 100);
    final int days = DateUtils.getDaysInMonth(now.year, now.month);
    final double perDay = math.max(0.0, remaining) / (days - now.day + 1);
    final String name = Firebase.apps.isEmpty ? '' : (FirebaseAuth.instance.currentUser?.displayName?.split(' ').first ?? '');
    final Color ink = figure < 0 ? h.danger : h.text;

    return VHeroBand(
      padding: EdgeInsets.only(top: top + 8),
      child: Column(
        children: [
          // Üst düğmelerin arasında; sayfayla birlikte kayar.
          Container(
            height: 44,
            padding: const EdgeInsets.symmetric(horizontal: 72),
            alignment: Alignment.center,
            child: name.isEmpty ? null : Text('${_greeting(l)}, $name', maxLines: 1, overflow: TextOverflow.ellipsis, style: VText.heading(h)),
          ),
          const SizedBox(height: 4),
          Text(hasIncome ? l.homeRemaining : l.homeDueThisMonth, style: VText.body(h, color: h.textMuted)),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20),
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(cents < 0 && cents > -100 ? '-$whole' : whole, style: VBoldTile.figure(ink, size: 54)),
                  Padding(
                    padding: const EdgeInsets.only(left: 2, top: 8),
                    child: Text('${_m.isTR ? ',' : '.'}$fraction', style: VBoldTile.figure(ink, size: 24)),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 8),
          if (hasIncome)
            VChip(children: [Text(l.homeSpendTodayPill(_m.moneyWhole(perDay.floorToDouble())), style: VText.body(h).copyWith(fontSize: 15))])
          else
            GestureDetector(
              onTap: () => RootShell.goTo(1),
              child: VChip(children: [
                Icon(VIcons.plus, size: 14, color: h.accent),
                const SizedBox(width: 6),
                Text(l.homeAddIncomeHint, style: VText.body(h).copyWith(fontSize: 15)),
              ]),
            ),
          if (hasIncome) ...[
            const SizedBox(height: 14),
            Builder(builder: (context) {
              final flow = MonthFlow.of(income: income, spending: _spending.values, debts: _debts, now: now);
              return AnimatedBuilder(
                animation: _cards,
                builder: (context, _) => MonthCurve(flow: flow, onTap: _showCalendar, tint: VGlow.baseOf(_glowColor(cards))),
              );
            }),
          ] else
            Padding(padding: const EdgeInsets.symmetric(horizontal: 20), child: _monthLine(l, now, days)),
        ],
      ),
    );
  }

  /// Gelir girilmemişken ay tek çizgi: geçen günler dolu, ödeme günleri nokta.
  Widget _monthLine(AppLocalizations l, DateTime now, int days) {
    return Semantics(
      button: true,
      label: l.homePaymentCalendar,
      excludeSemantics: true,
      child: GestureDetector(
        onTap: _showCalendar,
        behavior: HitTestBehavior.opaque,
        child: SizedBox(
          height: 60,
          width: double.infinity,
          child: CustomPaint(
            painter: _MonthLinePainter(
              passed: now.day / days,
              marks: [
                for (final d in _debts)
                  if (d.isDueThisMonth(now)) ((d.nextDue(now).day - 0.5) / days, cardInk(d.bankName)),
              ],
              colors: VColors.hero,
            ),
          ),
        ),
      ),
    );
  }

  // --- KARTLAR -------------------------------------------------------------

  /// Yana kayan kartlar; ilk kart, son ödemesi en yakın olan.
  Widget _wallet(AppLocalizations l, VColors c, List<Debt> cards) {
    final bool canUpload = StatementReader.isAvailable;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Kart ışığının üstünde: beyaz yazı, buzlu düğme.
        Theme(
          data: Theme.of(context).copyWith(extensions: const [VColors.hero]),
          child: SizedBox(
            height: _walletHead,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 2, 16, 12),
              child: Row(children: [
                Expanded(child: Text(l.homeMyCards, maxLines: 1, overflow: TextOverflow.ellipsis, style: VText.heading(VColors.hero))),
                Semantics(
                  button: true,
                  child: GestureDetector(
                    onTap: canUpload ? _upload : () => RootShell.goTo(3),
                    child: Container(
                      height: 34,
                      padding: const EdgeInsets.symmetric(horizontal: 14),
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: VColors.hero.glass,
                        borderRadius: BorderRadius.circular(17),
                        border: Border.all(color: VColors.hero.glassEdge, width: 0.5),
                      ),
                      child: Text(canUpload ? l.statementUpload : l.addAction, style: VText.body(VColors.hero).copyWith(fontSize: 15, fontWeight: FontWeight.w600)),
                    ),
                  ),
                ),
              ]),
            ),
          ),
        ),
        SizedBox(
          key: _walletKey,
          height: BankCardFace.height,
          child: MediaQuery.withClampedTextScaling(
            maxScaleFactor: 1.15,
            child: PageView.builder(
              controller: _cards,
              clipBehavior: Clip.none,
              itemCount: cards.length,
              itemBuilder: (context, i) => AnimatedBuilder(
                animation: _cards,
                builder: (context, child) {
                  final double page = _cards.hasClients && _cards.position.haveDimensions ? (_cards.page ?? 0) : 0;
                  return Transform.scale(scale: 1 - 0.07 * (page - i).abs().clamp(0.0, 1.0), child: child);
                },
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 5),
                  child: Opacity(
                    opacity: cards[i].id == _openId ? 0 : 1,
                    child: GestureDetector(onTap: () => _openCard(cards[i], i), child: BankCardFace(cards[i])),
                  ),
                ),
              ),
            ),
          ),
        ),
        SizedBox(
          height: 34,
          child: cards.length < 2 || cards.length > 9
              ? null
              : AnimatedBuilder(
                  animation: _cards,
                  builder: (context, _) {
                    final int page = _cards.hasClients && _cards.position.haveDimensions ? (_cards.page ?? 0).round() : 0;
                    return Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        for (int i = 0; i < cards.length; i++)
                          AnimatedContainer(
                            duration: const Duration(milliseconds: 180),
                            margin: const EdgeInsets.symmetric(horizontal: 3),
                            width: i == page ? 20 : 7,
                            height: 7,
                            decoration: BoxDecoration(color: i == page ? c.text : c.borderStrong, borderRadius: BorderRadius.circular(4)),
                          ),
                      ],
                    );
                  },
                ),
        ),
      ],
    );
  }

  // --- RENKLİ KUTULAR ------------------------------------------------------

  Widget _board(AppLocalizations l, VColors c, DateTime now) {
    final upcoming = _byDue(now).where((d) => d.due > 0 && !d.isPaidThisMonth).firstOrNull;
    final month = _spending.values.where((i) {
      final d = i is Map ? Finance.dateOf(i) : null;
      return d != null && d.year == now.year && d.month == now.month;
    });
    final categories = spendByCategory(month);
    final small = [
      if (_spending.isNotEmpty) _weekTile(l, now),
      if (upcoming != null) _dueTile(l, upcoming, now),
    ];
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 6, 16, 0),
      child: Column(children: [
        if (small.isNotEmpty)
          Row(children: [
            for (final (i, tile) in small.indexed) ...[if (i > 0) const SizedBox(width: 12), Expanded(child: tile)],
          ]),
        if (categories.isNotEmpty) ...[
          const SizedBox(height: 12),
          VBoldTile(
            color: c.surface,
            height: null,
            padding: const EdgeInsets.fromLTRB(16, 18, 14, 18),
            onTap: () => RootShell.goTo(4),
            child: SpendRing(categories),
          ),
        ],
      ]),
    );
  }

  /// Son yedi günün harcaması; sağdaki çubuk bugün.
  Widget _weekTile(AppLocalizations l, DateTime now) {
    final c = context.vc;
    final Color ink = c.text;
    final days = [for (int i = 6; i >= 0; i--) DateTime(now.year, now.month, now.day - i)];
    final sums = List<double>.filled(7, 0);
    for (final item in _spending.values) {
      final d = item is Map ? Finance.dateOf(item) : null;
      final int i = d == null ? -1 : days.indexOf(DateTime(d.year, d.month, d.day));
      if (i >= 0) sums[i] += ((item['amount'] ?? 0) as num).toDouble();
    }
    final double top = sums.fold(0.0, (a, b) => math.max(a, b));
    return VBoldTile(
      color: c.surface,
      onTap: () => RootShell.goTo(2),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(l.last7Days, maxLines: 1, overflow: TextOverflow.ellipsis, style: VBoldTile.title(ink)),
          FittedBox(fit: BoxFit.scaleDown, child: Text(_m.moneyWhole(sums.fold(0.0, (s, v) => s + v)), style: VBoldTile.figure(ink))),
          const Spacer(),
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              for (final (i, sum) in sums.indexed)
                Column(children: [
                  Container(
                    width: 12,
                    height: 6 + (top > 0 ? 42 * math.max(0.0, sum) / top : 0),
                    decoration: BoxDecoration(color: c.accent.withValues(alpha: i == 6 ? 1 : 0.24), borderRadius: BorderRadius.circular(5)),
                  ),
                  const SizedBox(height: 3),
                  Text(DateFormat('EEEEE', context.dateLocale).format(days[i]), style: TextStyle(fontSize: 11, height: 1.2, fontWeight: FontWeight.w600, color: i == 6 ? ink : c.textMuted)),
                ]),
            ],
          ),
        ],
      ),
    );
  }

  /// Sıradaki ödemeye kalan gün, bankanın renginde.
  Widget _dueTile(AppLocalizations l, Debt d, DateTime now) {
    final c = context.vc;
    final Color ink = c.text;
    final due = d.nextDue(now);
    final int left = DateTime(due.year, due.month, due.day).difference(DateTime(now.year, now.month, now.day)).inDays;
    return VBoldTile(
      color: c.surface,
      onTap: () => openDebtDetail(context, d),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(children: [
            // Kartın küçük bir kopyası: bankanın rengi.
            ClipRRect(
              borderRadius: BorderRadius.circular(4),
              child: SizedBox(width: 22, height: 15, child: CustomPaint(painter: CardArt.of(d.bankName))),
            ),
            const SizedBox(width: 8),
            Expanded(child: Text(d.bankName, maxLines: 1, overflow: TextOverflow.ellipsis, style: VBoldTile.title(ink))),
          ]),
          Expanded(
            child: FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: left > 1
                  ? Row(
                      crossAxisAlignment: CrossAxisAlignment.baseline,
                      textBaseline: TextBaseline.alphabetic,
                      children: [
                        Text('$left', style: VBoldTile.figure(ink, size: 60)),
                        const SizedBox(width: 5),
                        Text(l.daysLeftUnit, style: VBoldTile.title(c.textMuted)),
                      ],
                    )
                  : Text(whenLabel(l, due, now), style: VBoldTile.figure(left < 0 ? c.danger : ink, size: 34)),
            ),
          ),
          FittedBox(fit: BoxFit.scaleDown, child: Text(_m.moneyWhole(d.due), style: VBoldTile.figure(c.textMuted, size: 20))),
        ],
      ),
    );
  }

  Widget _emptyWallet(AppLocalizations l, VColors c) {
    final bool canUpload = StatementReader.isAvailable;
    return VCard(
      padding: const EdgeInsets.fromLTRB(20, 24, 20, 14),
      child: Column(
        children: [
          SizedBox(
            height: 164,
            width: 216,
            child: Stack(children: [
              for (final (i, color) in const [Color(0xFFC01722), Color(0xFF1D4C9E), Color(0xFF006B45)].indexed)
                Positioned(
                  top: i * 24.0,
                  left: (2 - i) * 8.0,
                  right: (2 - i) * 8.0,
                  height: 112,
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(14),
                      boxShadow: const [BoxShadow(color: Color(0x3D000000), blurRadius: 10, offset: Offset(0, -1))],
                    ),
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(14),
                      child: CustomPaint(painter: CardArt(color, i * 2.0), size: Size.infinite),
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
