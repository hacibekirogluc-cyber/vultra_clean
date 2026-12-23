import 'system_symbol.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../l10n/labels.dart';
import '../market.dart';
import 'app_theme.dart';

const lime = Color(0xFF9FE870);
const charcoal = Color(0xFF17212D);

String ledgerMoney(num amount) {
  final market = MarketSettings.instance;
  final value = market.money(amount, decimals: (amount * 100).round() % 100 == 0 ? 0 : 2);
  return market.isTR ? "${value.replaceAll('₺', '').trim()} ₺" : value;
}

class VultraSky extends StatelessWidget {
  const VultraSky({super.key});
  @override
  Widget build(BuildContext context) {
    final dark = context.vc.isDark;
    Widget glow(Alignment at, Color color) => DecoratedBox(
      decoration: BoxDecoration(gradient: RadialGradient(center: at, radius: .94,
          colors: [color, color.withValues(alpha: 0)])));
    return IgnorePointer(child: Stack(fit: StackFit.expand, children: [
      glow(const Alignment(-1, -.55), dark ? const Color(0xFF422071) : const Color(0xFFEDD4FF)),
      glow(const Alignment(.94, -.88), dark ? const Color(0xFF10595B) : const Color(0xFFADF8DF)),
      glow(const Alignment(0, -1), dark ? const Color(0x77193347) : const Color(0x88E4EEFF)),
    ]));
  }
}

class Wordmark extends StatelessWidget {
  const Wordmark({super.key});
  @override
  Widget build(BuildContext context) => Row(mainAxisSize: MainAxisSize.min, children: [
    const CustomPaint(size: Size(31, 22), painter: _Mark()),
    const SizedBox(width: 4),
    Text('Vultra', style: VText.title(context.vc, size: 25).copyWith(letterSpacing: -.65, fontWeight: FontWeight.w800)),
  ]);
}

class _Mark extends CustomPainter {
  const _Mark();
  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawPath(Path()..moveTo(9, 20)..lineTo(19, 1)..lineTo(29, 1)..lineTo(19, 20)..close(),
        Paint()..shader = const LinearGradient(begin: Alignment.bottomLeft, end: Alignment.topRight,
          colors: [Color(0xFF235F0B), Color(0xFF74D02B)]).createShader(Offset.zero & size));
    canvas.drawPath(Path()..moveTo(0, 1)..lineTo(10, 1)..lineTo(19, 20)..lineTo(9, 20)..close(), Paint()..shader = const LinearGradient(colors: [Color(0xFFA6F46B), Color(0xFF86E442)]).createShader(Offset.zero & size));
  }
  @override
  bool shouldRepaint(_Mark old) => false;
}

class MoneyFocus extends StatelessWidget {
  const MoneyFocus(this.value, {super.key});
  final double value;
  @override
  Widget build(BuildContext context) {
    final m = MarketSettings.instance;
    final cents = (value * 100).round();
    final whole = m.plain(cents.abs() ~/ 100);
    final fraction = (cents.abs() % 100).toString().padLeft(2, '0');
    final c = context.vc;
    return Semantics(label: m.money(value), excludeSemantics: true, child: FittedBox(fit: BoxFit.scaleDown,
      child: Text.rich(TextSpan(
        text: "${cents < 0 ? '−' : ''}${m.isTR ? '' : m.symbol}$whole",
        style: VText.display(c, size: 51).copyWith(fontWeight: FontWeight.w700, color: cents < 0 ? c.danger : c.text, letterSpacing: -1.6),
        children: [TextSpan(text: m.isTR ? ',$fraction ₺' : '.$fraction',
          style: VText.amount(c, size: 28, color: cents < 0 ? c.danger : c.textMuted, weight: FontWeight.w500))],
      ))));
  }
}

class VultraNav extends StatelessWidget {
  const VultraNav({super.key, required this.index, required this.select});
  final int index;
  final ValueChanged<int> select;
  @override
  Widget build(BuildContext context) {
    final c = context.vc;
    final tr = context.dateLocale == 'tr';
    final labels = tr ? ['Ana sayfa', 'Özet', 'Hareketler', 'Bankalar', 'Analiz'] : ['Home', 'Overview', 'Activity', 'Banks', 'Analysis'];
    const normal = ['house', 'chart.pie', 'list.bullet', 'building.columns', 'chart.bar'];
    const active = ['house.fill', 'chart.pie.fill', 'list.bullet.rectangle.fill', 'building.columns.fill', 'chart.bar.fill'];
    const icons = [VIconsLine.house, VIconsLine.chartPieSlice, VIconsLine.listBullets, VIconsLine.bank, VIconsLine.chartBar];
    const filled = [VIcons.house, VIcons.chartPieSlice, VIcons.listBullets, VIcons.bank, VIcons.chartBar];
    final duration = MediaQuery.disableAnimationsOf(context) ? Duration.zero : const Duration(milliseconds: 230);
    // Cover the safe area and the margins too, including while lists scroll.
    return Stack(clipBehavior: Clip.none, children: [
      Positioned(top: -14, left: 0, right: 0, height: 14, child: IgnorePointer(
        child: DecoratedBox(decoration: BoxDecoration(gradient: LinearGradient(
          begin: Alignment.topCenter, end: Alignment.bottomCenter,
          colors: [c.bg.withValues(alpha: 0), c.bg],
        ))))),
      ColoredBox(key: const Key('nav-surface'), color: c.bg,
        child: SafeArea(top: false, minimum: const EdgeInsets.fromLTRB(14, 0, 14, 10),
      child: Center(heightFactor: 1, child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 460),
        child: Container(height: 70, padding: const EdgeInsets.all(5),
          decoration: BoxDecoration(
            color: c.isDark ? const Color(0xFF1D1F24) : Colors.white,
            border: Border.all(color: c.glassEdge, width: .7),
            borderRadius: BorderRadius.circular(38),
            boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: c.isDark ? .25 : .07),
              blurRadius: 18, offset: const Offset(0, 5))],
          ),
          child: Stack(fit: StackFit.expand, children: [
            AnimatedAlign(duration: duration, curve: Curves.easeOutCubic, alignment: Alignment(index / 2 - 1, 0),
              child: FractionallySizedBox(widthFactor: .2, heightFactor: 1, child: DecoratedBox(
                decoration: BoxDecoration(borderRadius: BorderRadius.circular(30),
                  color: c.isDark ? const Color(0xFF384C28) : const Color(0xFFE8F6D8))))),
            Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              for (final (i, label) in labels.indexed)
                Expanded(child: Semantics(selected: index == i, button: true, label: label,
                  excludeSemantics: true, onTap: () => select(i),
                  child: GestureDetector(behavior: HitTestBehavior.opaque, onTap: () {
                    if (i != index) HapticFeedback.selectionClick();
                    select(i);
                  }, child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                    SystemSymbol(i == index ? active[i] : normal[i], i == index ? filled[i] : icons[i], size: 22, color: i == index ? (c.isDark ? lime : c.text) : c.textMuted),
                    const SizedBox(height: 4),
                    FittedBox(fit: BoxFit.scaleDown, child: Text(label, maxLines: 1, style: VText.caption(c,
                      color: index == i ? c.text : c.textMuted).copyWith(fontSize: 11.5, fontWeight: i == index ? FontWeight.w700 : FontWeight.w500))),
                  ])))),
            ]),
          ])))))),
    ]);
  }
}

class BudgetBand extends StatelessWidget {
  const BudgetBand({super.key, required this.label, this.dual = false, required this.ratio, required this.left, required this.right});
  final String label, left, right;
  final bool dual;
  final double ratio;
  @override
  Widget build(BuildContext context) {
    final c = context.vc;
    final heading = VText.title(c, size: 18).copyWith(color: Colors.white);
    final text = VText.caption(c, color: const Color(0xFFD7DCE4));
    return Container(padding: const EdgeInsets.symmetric(horizontal: 19, vertical: 16),
      decoration: BoxDecoration(borderRadius: BorderRadius.circular(21), border: Border.all(color: Colors.white12),
        gradient: const LinearGradient(colors: [Color(0xFF232B3A), Color(0xFF12171F)], end: Alignment.bottomRight)),
      child: Column(children: [
        Row(children: [Expanded(child: Text(label, style: heading)), Text('${(ratio * 100).round()}%', style: heading)]),
        const SizedBox(height: 11),
        ClipRRect(borderRadius: BorderRadius.circular(22), child: ColoredBox(color: dual ? const Color(0xFFCCBCFF) : Colors.white12, child:
          TweenAnimationBuilder<double>(tween: Tween(begin: 0, end: ratio.clamp(0.0, 1.0).toDouble()),
            duration: MediaQuery.disableAnimationsOf(context) ? Duration.zero : const Duration(milliseconds: 440),
            curve: Curves.easeOutCubic, builder: (context, value, child) => SizedBox(height: 21, width: double.infinity,
              child: Align(alignment: Alignment.centerLeft, child: FractionallySizedBox(widthFactor: value,
                child: ClipRRect(borderRadius: BorderRadius.circular(12), child: CustomPaint(painter: const BudgetStripe(), child: const SizedBox.expand())))))))),
        const SizedBox(height: 8),
        Row(children: [Expanded(child: FittedBox(fit: BoxFit.scaleDown, alignment: Alignment.centerLeft, child: Text(left, style: text))),
          const SizedBox(width: 6), Expanded(child: FittedBox(fit: BoxFit.scaleDown, alignment: Alignment.centerRight, child: Text(right, style: text)))]),
      ]));
  }
}
class BudgetStripe extends CustomPainter {
  const BudgetStripe();
  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawRect(Offset.zero & size, Paint()..shader = const LinearGradient(colors: [Color(0xFFA6F46B), Color(0xFF86E442)]).createShader(Offset.zero & size));
    final stripe = Paint()..color = Colors.white38..strokeWidth = 4;
    for (double x = -16; x < size.width; x += 10) {
      canvas.drawLine(Offset(x, size.height), Offset(x+13, 0), stripe);
    }
  }
  @override
  bool shouldRepaint(BudgetStripe old) => false;
}

class LedgerIcon extends StatelessWidget {
  const LedgerIcon(this.icon, {super.key, this.purple = false, this.mint = false});
  final IconData icon;
  final bool purple, mint;
  @override
  Widget build(BuildContext context) {
    final dark = context.vc.isDark;
    final outline = <IconData, IconData>{
      VIcons.shoppingCart: VIconsLine.shoppingCart,
      VIcons.forkKnife: VIconsLine.forkKnife,
      VIcons.tShirt: VIconsLine.tShirt,
      VIcons.coffee: VIconsLine.coffee,
      VIcons.house: VIconsLine.house,
    }[icon] ?? icon;
    final fill = purple ? const Color(0xFFE6DEFF) : const Color(0xFFE0F7CF);
    final foreground = purple ? const Color(0xFF5334A6) : const Color(0xFF215A16);
    return Container(width: 44, height: 44, alignment: Alignment.center,
      decoration: BoxDecoration(shape: BoxShape.circle,
        color: mint ? (dark ? const Color(0xFF153E37) : const Color(0xFFD0F6E9)) : dark ? (purple ? const Color(0xFF302A47) : const Color(0xFF243B1F)) : fill),
      child: SystemSymbol(<IconData, String>{
        VIconsLine.creditCard: 'creditcard', VIconsLine.bank: 'building.columns',
        VIconsLine.wallet: 'wallet.pass',
      }[outline], outline, size: 23, color: mint ? (dark ? const Color(0xFF8FF5BD) : const Color(0xFF077C43)) : dark ? (purple ? fill : lime) : foreground));
  }
}

/// Mounted once above the Navigator. Authentication and data loading run
/// underneath and never depend on the animation completing.
class VultraLaunch extends StatefulWidget {
  const VultraLaunch({super.key, required this.child});
  final Widget child;

  @override
  State<VultraLaunch> createState() => _VultraLaunchState();
}

class _VultraLaunchState extends State<VultraLaunch> with SingleTickerProviderStateMixin {
  late final AnimationController _clock = AnimationController(
    vsync: this, duration: const Duration(milliseconds: 1050),
  );
  bool _started = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.disableAnimationsOf(context)) {
      _started = true;
      _clock.value = 1;
    } else if (!_started) {
      _started = true;
      _clock.forward();
    }
  }

  @override
  void dispose() {
    _clock.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.vc;
    final top = MediaQuery.paddingOf(context).top;
    return Stack(fit: StackFit.expand, children: [
      widget.child,
      IgnorePointer(child: ExcludeSemantics(child: AnimatedBuilder(
        animation: _clock,
        builder: (_, child) {
          final t = _clock.value;
          if (t >= 1) return const SizedBox.shrink();
          final move = const Interval(.46, .94, curve: Curves.easeInOutCubic).transform(t);
          final appear = const Interval(0, .35, curve: Curves.easeOutCubic).transform(t);
          return Stack(fit: StackFit.expand, children: [
            Opacity(opacity: 1 - const Interval(.54, .95).transform(t),
              child: ColoredBox(color: c.bg, child: const VultraSky())),
            Padding(padding: EdgeInsets.only(left: 18 * move, top: (top + 14) * move),
              child: Align(alignment: Alignment(-move, -move),
                child: Transform.scale(scale: 1 + .4 * appear * (1 - move),
                  child: Opacity(opacity: 1 - const Interval(.81, 1).transform(t),
                    child: Material(type: MaterialType.transparency,
                      child: MediaQuery.withClampedTextScaling(maxScaleFactor: 1,
                        child: Row(mainAxisSize: MainAxisSize.min, children: [
                          Transform.translate(offset: Offset(45 * (1 - appear), 0),
                            child: const CustomPaint(size: Size(31, 22), painter: _Mark())),
                          const SizedBox(width: 4),
                          Opacity(opacity: appear, child: Text('Vultra',
                            style: VText.title(c, size: 25).copyWith(letterSpacing: -.65, fontWeight: FontWeight.w800))),
                        ]))))))),
          ]);
        },
      ))),
    ]);
  }
}
