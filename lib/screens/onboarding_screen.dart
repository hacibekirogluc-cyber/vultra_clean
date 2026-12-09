import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../l10n/labels.dart';
import '../theme/app_theme.dart';
import 'quick_setup_screen.dart';

/// İlk açılışta (ve bu sürüme güncelleyenlerde bir kez) uygulamayı tanıtan tur.
abstract final class Onboarding {
  static const String _key = 'onboarding_v2_seen';

  static Future<bool> shouldShow() async {
    final prefs = await SharedPreferences.getInstance();
    return !(prefs.getBool(_key) ?? false);
  }

  static Future<void> markSeen() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_key, true);
  }

  static Future<void> show(BuildContext context) {
    return Navigator.of(context).push(
      PageRouteBuilder(
        opaque: true,
        fullscreenDialog: true,
        transitionDuration: const Duration(milliseconds: 350),
        pageBuilder: (_, __, ___) => const OnboardingScreen(),
        transitionsBuilder: (_, a, __, child) => FadeTransition(opacity: a, child: child),
      ),
    );
  }
}

class _Page {
  const _Page({required this.icon, required this.colors, required this.title, required this.body, this.points = const [], this.demo = false});

  final IconData icon;
  final List<Color> colors;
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

  List<_Page> _pages(AppLocalizations l) => [
        _Page(
          icon: VIcons.sparkle,
          colors: const [Color(0xFF7A95FF), Color(0xFF3550D8)],
          title: l.ob1Title,
          body: l.ob1Body,
          points: [(VIcons.arrowCircleDown, l.ob1P1), (VIcons.receipt, l.ob1P2), (VIcons.calendarBlank, l.ob1P3)],
        ),
        _Page(
          icon: VIcons.creditCard,
          colors: const [Color(0xFF93C5FD), Color(0xFF2563EB)],
          title: l.ob2Title,
          body: l.ob2Body,
          points: [(VIcons.creditCard, l.ob2P1), (VIcons.percent, l.ob2P2), (VIcons.bellRinging, l.ob2P3)],
        ),
        _Page(
          icon: VIcons.chartPieSlice,
          colors: const [Color(0xFF6EE7B7), Color(0xFF047857)],
          title: l.ob3Title,
          body: l.ob3Body,
          points: [(VIcons.briefcase, l.ob3P1), (VIcons.coins, l.ob3P2), (VIcons.chartBar, l.ob3P3)],
        ),
        _Page(
          icon: VIcons.handTap,
          colors: const [Color(0xFFFCD34D), Color(0xFFD97706)],
          title: l.ob4Title,
          body: l.ob4Body,
          demo: true,
        ),
        _Page(
          icon: VIcons.lock,
          colors: const [Color(0xFFC4B5FD), Color(0xFF7C3AED)],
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
    final pages = _pages(l);
    final bool last = _i == pages.length - 1;
    final bool demoPage = pages[_i].demo;

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _finish();
      },
      child: Scaffold(
        backgroundColor: c.bg,
        body: Stack(
          children: [
            const Positioned(top: 0, left: 0, right: 0, height: 520, child: VHeroBackground()),
            SafeArea(
              child: Column(
                children: [
                  Align(
                    alignment: Alignment.centerRight,
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(0, 4, 8, 0),
                      child: TextButton(
                        onPressed: _finish,
                        child: Text(l.obSkip, style: const TextStyle(color: Color(0xCCFFFFFF), fontWeight: FontWeight.w600)),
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
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      for (int i = 0; i < pages.length; i++)
                        AnimatedContainer(
                          duration: const Duration(milliseconds: 220),
                          margin: const EdgeInsets.symmetric(horizontal: 3),
                          width: i == _i ? 20 : 7,
                          height: 7,
                          decoration: BoxDecoration(
                            color: i == _i ? c.accent : Colors.white.withValues(alpha: 0.2),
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
                          const SizedBox(height: 48),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ],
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
          if (p.demo)
            Container(
              height: 260,
              width: double.infinity,
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: 0.04),
                borderRadius: BorderRadius.circular(VRadius.card),
                border: Border.all(color: Colors.white.withValues(alpha: 0.08), width: 0.5),
              ),
              alignment: Alignment.center,
              child: const QuickDemo(method: QuickMethod.actionButton),
            )
          else
            Padding(
              padding: const EdgeInsets.only(top: 24, bottom: 8),
              child: Container(
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(28),
                  boxShadow: [BoxShadow(color: p.colors.last.withValues(alpha: 0.45), blurRadius: 40, spreadRadius: 2)],
                ),
                child: VTile(icon: p.icon, colors: p.colors, size: 84),
              ),
            ),
          const SizedBox(height: 28),
          Text(p.title, style: const TextStyle(fontSize: 30, height: 1.12, fontWeight: FontWeight.w800, letterSpacing: -0.8, color: Colors.white)),
          const SizedBox(height: 12),
          Text(p.body, style: const TextStyle(fontSize: 16, height: 1.45, color: Color(0xC7FFFFFF))),
          if (p.points.isNotEmpty) ...[
            const SizedBox(height: 24),
            for (final (icon, text) in p.points)
              Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: Row(
                  children: [
                    Container(
                      width: 34,
                      height: 34,
                      decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.07), borderRadius: BorderRadius.circular(10)),
                      child: Icon(icon, size: 18, color: c.accent),
                    ),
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
