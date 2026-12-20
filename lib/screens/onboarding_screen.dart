import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../categories.dart';
import '../l10n/labels.dart';
import '../statement/statement_reader.dart';
import '../theme/app_theme.dart';
import '../widgets/sample_wallet.dart';
import '../widgets/statement_sheet.dart' show StatementPaper;
import 'analysis_screen.dart' show DonutPainter;
import 'quick_setup_screen.dart';

/// Yeni kullanıcıya tanıtım turu, güncelleyene "Yenilikler" ekranı (birer kez).
abstract final class Onboarding {
  static const String _tourKey = 'onboarding_v2_seen';
  static const String _newsKey = 'news_1_2_seen';

  /// Sırası gelen ekranı gösterir; ikisi de görüldüyse false döner.
  static Future<bool> showIfNeeded(BuildContext context) async {
    final prefs = await SharedPreferences.getInstance();
    final bool tour = !(prefs.getBool(_tourKey) ?? false);
    final bool news = !(prefs.getBool(_newsKey) ?? false);
    if (!context.mounted || (!tour && !news)) return false;
    await (tour ? show(context) : showNews(context));
    return true;
  }

  /// Turu gören yenilikleri de görmüş sayılır.
  static Future<void> markSeen() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_tourKey, true);
    await prefs.setBool(_newsKey, true);
  }

  static Future<void> show(BuildContext context) => _push(context, const OnboardingScreen());
  static Future<void> showNews(BuildContext context) => _push(context, const NewsScreen());

  static Future<void> _push(BuildContext context, Widget screen) {
    return Navigator.of(context).push(
      PageRouteBuilder(
        opaque: true,
        fullscreenDialog: true,
        transitionDuration: const Duration(milliseconds: 350),
        pageBuilder: (_, _, _) => screen,
        transitionsBuilder: (_, a, _, child) => FadeTransition(opacity: a, child: child),
      ),
    );
  }
}

class _Page {
  const _Page({required this.visual, required this.title, required this.body, this.points = const [], this.demo = false});

  final Widget visual;
  final String title;
  final String body;
  final List<(IconData, String)> points;
  final bool demo;
}

class OnboardingScreen extends StatefulWidget {
  const OnboardingScreen({super.key});

  @override
  State<OnboardingScreen> createState() => _OnboardingScreenState();
}

class _OnboardingScreenState extends State<OnboardingScreen> {
  final PageController _pc = PageController();
  int _i = 0;

  @override
  void dispose() {
    _pc.dispose();
    super.dispose();
  }

  List<_Page> _pages(AppLocalizations l, VColors c) => [
        _Page(
          visual: const SampleWallet(height: 270),
          title: l.ob1Title,
          body: l.ob1Body,
          points: [(VIcons.arrowCircleDown, l.ob1P1), (VIcons.receipt, l.ob1P2), (VIcons.calendarBlank, l.ob1P3)],
        ),
        if (StatementReader.isAvailable)
          _Page(
            visual: const StatementPaper(),
            title: l.obStTitle,
            body: l.obStBody,
            points: [(VIcons.listBullets, l.obStP1), (VIcons.creditCard, l.obStP2), (VIcons.lock, l.obStP3)],
          ),
        _Page(
          visual: const SampleWallet.debts(),
          title: l.ob2Title,
          body: l.ob2Body,
          points: [(VIcons.creditCard, l.ob2P1), (VIcons.percent, l.ob2P2), (VIcons.bellRinging, l.ob2P3)],
        ),
        _Page(
          visual: Container(
            height: 260,
            width: double.infinity,
            decoration: c.card(),
            alignment: Alignment.center,
            child: const QuickDemo(method: QuickMethod.actionButton),
          ),
          title: l.ob4Title,
          body: l.ob4Body,
          demo: true,
        ),
        _Page(
          visual: SizedBox.square(
            dimension: 190,
            child: CustomPaint(
              painter: DonutPainter([
                for (final (id, part) in const [('Market', 0.36), ('Yemek', 0.24), ('Yakıt', 0.16), ('Giyim', 0.12), ('Abonelik', 0.07), ('Diğer', 0.05)])
                  (part, SpendCategories.of(id).color),
              ], 1),
              child: Center(child: Icon(VIcons.chartPieSlice, size: 52, color: c.textMuted)),
            ),
          ),
          title: l.ob3Title,
          body: l.ob3Body,
          points: [(VIcons.briefcase, l.ob3P1), (VIcons.coins, l.ob3P2), (VIcons.chartBar, l.ob3P3)],
        ),
        _Page(
          visual: Icon(VIcons.lock, size: 96, color: c.text),
          title: l.ob5Title,
          body: l.ob5Body,
          points: [(VIcons.scan, l.ob5P1), (VIcons.shieldCheck, l.ob5P2), (VIcons.crown, l.ob5P3)],
        ),
      ];

  Future<void> _finish() async {
    await Onboarding.markSeen();
    // pop: PopScope'u atlar (maybePop burada geri tuşuyla döngüye girerdi).
    if (mounted) Navigator.of(context).pop();
  }

  Future<void> _setupNow() async {
    await Onboarding.markSeen();
    if (!mounted) return;
    final nav = Navigator.of(context);
    nav.pop();
    // Rehber, turun yerine açılır.
    nav.push(MaterialPageRoute(builder: (_) => const QuickSetupScreen()));
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final c = context.vc;
    final pages = _pages(l, c);
    final bool last = _i == pages.length - 1;
    final bool demoPage = pages[_i].demo;

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _finish();
      },
      child: Scaffold(
        backgroundColor: c.bg,
        body: SafeArea(
              child: Column(
                children: [
                  Align(
                    alignment: Alignment.centerRight,
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(0, 4, 8, 0),
                      child: TextButton(
                        onPressed: _finish,
                        child: Text(l.obSkip, style: TextStyle(color: c.textMuted, fontWeight: FontWeight.w600)),
                      ),
                    ),
                  ),
                  Expanded(
                    child: PageView.builder(
                      controller: _pc,
                      itemCount: pages.length,
                      onPageChanged: (i) {
                        HapticFeedback.selectionClick();
                        setState(() => _i = i);
                      },
                      itemBuilder: (context, i) => _page(c, pages[i]),
                    ),
                  ),
                  const SizedBox(height: 12),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      for (int i = 0; i < pages.length; i++)
                        AnimatedContainer(
                          duration: const Duration(milliseconds: 220),
                          margin: const EdgeInsets.symmetric(horizontal: 3),
                          width: 7,
                          height: 7,
                          decoration: BoxDecoration(
                            color: i == _i ? c.text : c.track,
                            borderRadius: BorderRadius.circular(4),
                          ),
                        ),
                    ],
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(20, 20, 20, 12),
                    child: Column(
                      children: [
                        SizedBox(
                          width: double.infinity,
                          child: ElevatedButton(
                            onPressed: demoPage
                                ? _setupNow
                                : last
                                    ? _finish
                                    : () => _pc.nextPage(duration: const Duration(milliseconds: 320), curve: Curves.easeOutCubic),
                            child: Text(demoPage ? l.ob4Setup : (last ? l.obStart : l.obNext)),
                          ),
                        ),
                        if (demoPage)
                          TextButton(
                            onPressed: () => _pc.nextPage(duration: const Duration(milliseconds: 320), curve: Curves.easeOutCubic),
                            child: Text(l.obLater, style: TextStyle(color: c.textMuted, fontWeight: FontWeight.w600)),
                          )
                        else
                          const SizedBox(height: 8),
                      ],
                    ),
                  ),
                ],
              ),
            ),
      ),
    );
  }

  Widget _page(VColors c, _Page p) {
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(24, 8, 24, 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: double.infinity,
            child: Center(heightFactor: 1, child: Padding(padding: const EdgeInsets.symmetric(vertical: 12), child: p.visual)),
          ),
          const SizedBox(height: 20),
          Text(p.title, style: VText.title(c, size: 30)),
          const SizedBox(height: 12),
          Text(p.body, style: VText.body(c, color: c.textMuted).copyWith(fontSize: 17)),
          if (p.points.isNotEmpty) ...[
            const SizedBox(height: 24),
            for (final (icon, text) in p.points)
              Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: Row(
                  children: [
                    SizedBox(width: 30, child: Align(alignment: Alignment.centerLeft, child: Icon(icon, size: 24, color: c.accent))),
                    const SizedBox(width: 12),
                    Expanded(child: Text(text, style: VText.body(c, weight: FontWeight.w500))),
                  ],
                ),
              ),
          ],
        ],
      ),
    );
  }
}

/// Güncelleyen kullanıcıya bir kez: bu sürümde ne değişti.
class NewsScreen extends StatelessWidget {
  const NewsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final c = context.vc;
    final rows = [
      (VIcons.creditCard, l.newsWalletTitle, l.newsWalletBody),
      if (StatementReader.isAvailable) (VIcons.filePdf, l.newsStatementTitle, l.newsStatementBody),
      (VIcons.calendarBlank, l.newsMonthTitle, l.newsMonthBody),
      (VIcons.sun, l.newsLightTitle, l.newsLightBody),
      (VIcons.handTap, l.newsShortcutTitle, l.newsShortcutBody),
    ];
    return PopScope(
      onPopInvokedWithResult: (_, _) => Onboarding.markSeen(),
      child: Scaffold(
        backgroundColor: c.bg,
        body: SafeArea(
          child: Column(children: [
            Expanded(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(28, 48, 28, 20),
                children: [
                  Text(l.newsTitle, textAlign: TextAlign.center, style: VText.title(c, size: 34)),
                  const SizedBox(height: 36),
                  for (final (icon, title, body) in rows)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 24),
                      child: Row(children: [
                        SizedBox(width: 44, child: Icon(icon, size: 32, color: c.accent)),
                        const SizedBox(width: 14),
                        Expanded(
                          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                            Text(title, style: VText.heading(c)),
                            const SizedBox(height: 2),
                            Text(body, style: VText.body(c, color: c.textMuted)),
                          ]),
                        ),
                      ]),
                    ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 8, 24, 12),
              child: SizedBox(width: double.infinity, child: ElevatedButton(onPressed: () => Navigator.pop(context), child: Text(l.obNext))),
            ),
          ]),
        ),
      ),
    );
  }
}
