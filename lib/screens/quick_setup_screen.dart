import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';

import '../l10n/labels.dart';
import '../theme/app_theme.dart';

/// Ana sayfadaki "Tek tuşla harcama kur" kartının görünürlüğü.
abstract final class QuickSetupCard {
  static const String _key = 'quick_setup_card_hidden';
  static final ValueNotifier<bool> visible = ValueNotifier(false);

  static Future<void> load() async {
    final prefs = await SharedPreferences.getInstance();
    visible.value = !(prefs.getBool(_key) ?? false);
  }

  static Future<void> hide() async {
    visible.value = false;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_key, true);
  }
}

enum QuickMethod { actionButton, backTap, siri }

Future<void> openQuickSetup(BuildContext context, {QuickMethod initial = QuickMethod.actionButton}) {
  return Navigator.of(context).push(MaterialPageRoute(builder: (_) => QuickSetupScreen(initial: initial)));
}

/// Eylem Düğmesi / Arkaya Dokun / Siri ile hızlı harcama kurulum rehberi.
/// iOS bu ayarları uygulamaların değiştirmesine izin vermediği için adımları
/// görselle anlatır ve gerekebilecek uygulamayı (Kestirmeler) tek dokunuşla açar.
class QuickSetupScreen extends StatefulWidget {
  const QuickSetupScreen({super.key, this.initial = QuickMethod.actionButton});

  final QuickMethod initial;

  @override
  State<QuickSetupScreen> createState() => _QuickSetupScreenState();
}

class _QuickSetupScreenState extends State<QuickSetupScreen> {
  late QuickMethod _method = widget.initial;

  Future<void> _openShortcuts() async {
    final ok = await launchUrl(Uri.parse('shortcuts://'), mode: LaunchMode.externalApplication);
    if (!ok && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(context.l10n.qsShortcutsMissing)));
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final c = context.vc;

    final List<String> steps = switch (_method) {
      QuickMethod.actionButton => [l.qsA1, l.qsA2, l.qsA3, l.qsA4],
      QuickMethod.backTap => [l.qsB1, l.qsB2, l.qsB3, l.qsB4],
      QuickMethod.siri => [l.qsS1, l.qsS2],
    };
    final String note = switch (_method) {
      QuickMethod.actionButton => l.qsActionNote,
      QuickMethod.backTap => l.qsBackTapNote,
      QuickMethod.siri => l.qsSiriNote,
    };

    return VPage(
      title: l.quickExpenseTitle,
      showBack: true,
      heroHeight: 360,
      bottomPadding: 40,
      header: Text(l.qsIntro, style: const TextStyle(fontSize: 15, height: 1.4, color: Color(0xCCFFFFFF))),
      slivers: [
        VSliverBox(
          child: VSegmented<QuickMethod>(
            values: QuickMethod.values,
            labels: [l.qsTabAction, l.qsTabBackTap, l.qsTabSiri],
            selected: _method,
            onChanged: (m) {
              HapticFeedback.selectionClick();
              setState(() => _method = m);
            },
          ),
        ),
        VSliverBox(
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 0),
          child: VCard(
            padding: const EdgeInsets.symmetric(vertical: 22),
            child: Column(
              children: [
                SizedBox(
                  height: 250,
                  child: AnimatedSwitcher(
                    duration: const Duration(milliseconds: 250),
                    child: QuickDemo(key: ValueKey(_method), method: _method),
                  ),
                ),
                const SizedBox(height: 12),
                VBadge(note),
              ],
            ),
          ),
        ),
        SliverToBoxAdapter(child: VSectionHeader(l.qsStepsTitle)),
        VSliverBox(
          child: VCard(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 4),
            child: Column(
              children: [
                for (int i = 0; i < steps.length; i++) _step(c, i + 1, steps[i], last: i == steps.length - 1),
              ],
            ),
          ),
        ),
        if (_method != QuickMethod.siri)
          VSliverBox(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
            child: Text(l.qsHint, style: VText.caption(c)),
          ),
        VSliverBox(
          padding: const EdgeInsets.fromLTRB(16, 20, 16, 0),
          child: Column(
            children: [
              if (_method == QuickMethod.backTap)
                Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: SizedBox(
                    width: double.infinity,
                    child: OutlinedButton.icon(
                      onPressed: _openShortcuts,
                      icon: const Icon(VIcons.squaresFour, size: 18),
                      label: Text(l.qsOpenShortcuts),
                    ),
                  ),
                ),
              SizedBox(
                width: double.infinity,
                child: ElevatedButton(
                  onPressed: () {
                    QuickSetupCard.hide();
                    Navigator.maybePop(context);
                  },
                  child: Text(l.qsDone),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _step(VColors c, int n, String text, {required bool last}) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 28,
            height: 28,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: last ? c.success : c.accent,
              shape: BoxShape.circle,
            ),
            child: last
                ? const Icon(VIcons.check, size: 15, color: Colors.white)
                : Text('$n', style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: Colors.white)),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Text(text, style: VText.body(c)),
            ),
          ),
        ],
      ),
    );
  }
}

/// Seçilen yöntemi canlandıran küçük telefon çizimi.
class QuickDemo extends StatefulWidget {
  const QuickDemo({super.key, required this.method});

  final QuickMethod method;

  @override
  State<QuickDemo> createState() => _QuickDemoState();
}

class _QuickDemoState extends State<QuickDemo> with SingleTickerProviderStateMixin {
  late final AnimationController _a = AnimationController(vsync: this, duration: const Duration(milliseconds: 2400))..repeat();

  @override
  void dispose() {
    _a.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    return AnimatedBuilder(
      animation: _a,
      builder: (context, _) {
        final double t = _a.value;
        // 0–0.35: basma/dokunma, 0.35 sonrası soru kartı belirir.
        final double prompt = ((t - 0.3) / 0.15).clamp(0.0, 1.0);
        switch (widget.method) {
          case QuickMethod.actionButton:
            return _phoneFront(
              glow: t < 0.35 ? (1 - (t / 0.35 - 0.5).abs() * 2).clamp(0.0, 1.0) : 0.0,
              prompt: prompt,
              label: l.qsDemoHold,
              labelColor: const Color(0xFFFFB37A),
              promptText: l.qsDemoPrompt,
            );
          case QuickMethod.backTap:
            return Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                _phoneBack(t),
                const SizedBox(width: 18),
                _miniPrompt(prompt, l.qsDemoPrompt),
              ],
            );
          case QuickMethod.siri:
            return Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                _siriOrb(t),
                const SizedBox(height: 16),
                Text(l.qsDemoSiri,
                    textAlign: TextAlign.center,
                    style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600, color: Colors.white)),
                const SizedBox(height: 12),
                _miniPrompt(prompt, l.qsDemoPrompt),
              ],
            );
        }
      },
    );
  }

  Widget _phoneFront({required double glow, required double prompt, required String label, required Color labelColor, required String promptText}) {
    const orange = Color(0xFFFF8A3D);
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        // "Basılı tut" etiketi ve ok
        SizedBox(
          width: 84,
          child: Column(
            mainAxisAlignment: MainAxisAlignment.start,
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              const SizedBox(height: 44),
              Text(label, textAlign: TextAlign.right, style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: labelColor)),
              const SizedBox(height: 4),
              Icon(VIcons.arrowRight, size: 18, color: orange.withValues(alpha: 0.5 + glow * 0.5)),
            ],
          ),
        ),
        const SizedBox(width: 6),
        // Yan düğme
        Padding(
          padding: const EdgeInsets.only(top: 0),
          child: Column(
            children: [
              const SizedBox(height: 64),
              Container(
                width: 5,
                height: 26,
                decoration: BoxDecoration(
                  color: Color.lerp(const Color(0xFF5A606E), orange, 0.3 + glow * 0.7),
                  borderRadius: const BorderRadius.horizontal(left: Radius.circular(3)),
                  boxShadow: [BoxShadow(color: orange.withValues(alpha: 0.7 * glow), blurRadius: 18, spreadRadius: 2)],
                ),
              ),
              const SizedBox(height: 160),
            ],
          ),
        ),
        _phoneShell(
          child: Opacity(
            opacity: prompt,
            child: Transform.translate(
              offset: Offset(0, (1 - prompt) * -10),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(6, 30, 6, 0),
                child: _promptCard(promptText),
              ),
            ),
          ),
        ),
        const SizedBox(width: 90),
      ],
    );
  }

  Widget _phoneShell({required Widget child}) {
    return Container(
      width: 120,
      height: 240,
      padding: const EdgeInsets.all(5),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(26),
        gradient: const LinearGradient(colors: [Color(0xFF3A3F4B), Color(0xFF15171D), Color(0xFF2A2E37)], begin: Alignment.topLeft, end: Alignment.bottomRight),
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(21),
        child: DecoratedBox(
          decoration: const BoxDecoration(
            gradient: LinearGradient(colors: [Color(0xFF2B3A86), Color(0xFF0B0F22)], begin: Alignment.topLeft, end: Alignment.bottomRight),
          ),
          child: Stack(
            children: [
              Align(
                alignment: Alignment.topCenter,
                child: Container(
                  margin: const EdgeInsets.only(top: 6),
                  width: 34,
                  height: 10,
                  decoration: BoxDecoration(color: Colors.black, borderRadius: BorderRadius.circular(6)),
                ),
              ),
              Positioned.fill(child: child),
            ],
          ),
        ),
      ),
    );
  }

  Widget _promptCard(String text) {
    return Container(
      padding: const EdgeInsets.all(8),
      decoration: BoxDecoration(
        color: const Color(0xE6282A34),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Colors.white.withValues(alpha: 0.12), width: 0.5),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text('VULTRA', style: TextStyle(fontSize: 6.5, fontWeight: FontWeight.w700, letterSpacing: 0.4, color: Colors.white.withValues(alpha: 0.6))),
          const SizedBox(height: 3),
          Text(text, style: const TextStyle(fontSize: 9, fontWeight: FontWeight.w600, color: Colors.white)),
          const SizedBox(height: 5),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
            decoration: BoxDecoration(color: Colors.black.withValues(alpha: 0.35), borderRadius: BorderRadius.circular(6)),
            child: Text(context.l10n.qsDemoAmount, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: Colors.white)),
          ),
        ],
      ),
    );
  }

  Widget _miniPrompt(double prompt, String text) {
    return Opacity(
      opacity: prompt,
      child: SizedBox(width: 120, child: _promptCard(text)),
    );
  }

  Widget _phoneBack(double t) {
    const cyan = Color(0xFF6EE7F9);
    // İki vuruş: 0.05 ve 0.2'de halka yayılır.
    double ring(double start) {
      final double p = (t - start) / 0.25;
      return (p < 0 || p > 1) ? -1 : p;
    }

    final List<double> rings = [ring(0.05), ring(0.2)];
    return SizedBox(
      width: 120,
      height: 240,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          Container(
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(26),
              gradient: const LinearGradient(colors: [Color(0xFF2B3040), Color(0xFF12151C), Color(0xFF232733)], begin: Alignment.topLeft, end: Alignment.bottomRight),
            ),
          ),
          Positioned(
            left: 10,
            top: 10,
            child: Container(
              width: 46,
              height: 46,
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: 0.06),
                borderRadius: BorderRadius.circular(14),
              ),
            ),
          ),
          for (final double p in rings)
            if (p >= 0)
              Positioned(
                left: 60 - (18 + p * 34),
                top: 130 - (18 + p * 34),
                child: Container(
                  width: (18 + p * 34) * 2,
                  height: (18 + p * 34) * 2,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    border: Border.all(color: cyan.withValues(alpha: (1 - p) * 0.8), width: 2),
                  ),
                ),
              ),
          Positioned(
            left: 46,
            top: 116,
            child: Container(
              width: 28,
              height: 28,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: Colors.white.withValues(alpha: 0.9),
                boxShadow: const [BoxShadow(color: Colors.black54, blurRadius: 10, offset: Offset(0, 4))],
              ),
            ),
          ),
          Positioned(
            left: 0,
            right: 0,
            bottom: 14,
            child: Text(context.l10n.qsDemoTap,
                textAlign: TextAlign.center, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: cyan)),
          ),
        ],
      ),
    );
  }

  Widget _siriOrb(double t) {
    final double s = 1 + 0.08 * (1 - ((t * 2) % 1 - 0.5).abs() * 2);
    return Transform.scale(
      scale: s,
      child: Container(
        width: 70,
        height: 70,
        decoration: const BoxDecoration(
          shape: BoxShape.circle,
          gradient: SweepGradient(colors: [Color(0xFF6EE7F9), Color(0xFF7A95FF), Color(0xFFE879F9), Color(0xFFFF8A3D), Color(0xFF6EE7F9)]),
          boxShadow: [BoxShadow(color: Color(0x667A95FF), blurRadius: 30, spreadRadius: 4)],
        ),
      ),
    );
  }
}
