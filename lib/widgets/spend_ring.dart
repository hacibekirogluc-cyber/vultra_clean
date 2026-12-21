import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../categories.dart';
import '../l10n/labels.dart';
import '../market.dart';
import '../theme/app_theme.dart';

/// Harcamaların kategori toplamı, büyükten küçüğe.
List<MapEntry<String, double>> spendByCategory(Iterable<dynamic> items) {
  final Map<String, double> sums = {};
  for (final item in items) {
    final String id = (item['category'] ?? 'Diğer').toString();
    sums[id] = (sums[id] ?? 0) + ((item['amount'] ?? 0) as num).toDouble();
  }
  return sums.entries.toList()..sort((a, b) => b.value.compareTo(a.value));
}

/// Harcama halkası ve yanında en büyük kategoriler.
class SpendRing extends StatelessWidget {
  const SpendRing(this.categories, {super.key});

  final List<MapEntry<String, double>> categories;

  static const double _size = 184;

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final c = context.vc;
    final m = MarketSettings.instance;
    final net = categories.fold<double>(0, (sum, e) => sum + e.value);
    final double total = categories.fold(0.0, (s, e) => s + math.max(0.0, e.value));
    return MediaQuery.withClampedTextScaling(
      maxScaleFactor: 1.1,
      child: Row(
        children: [
          SizedBox.square(
            dimension: _size,
            child: TweenAnimationBuilder<double>(
              tween: Tween(begin: 0, end: 1),
              duration: MediaQuery.disableAnimationsOf(context) ? Duration.zero : const Duration(milliseconds: 900),
              curve: Curves.easeOutCubic,
              builder: (context, t, child) => CustomPaint(
                painter: RingPainter([for (final e in categories) (total > 0 ? math.max(0.0, e.value) / total : 0.0, SpendCategories.of(e.key).color, SpendCategories.of(e.key).icon)], t),
                child: child,
              ),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 34),
                child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                  Text(l.spentLabel, maxLines: 1, style: VText.label(c)),
                  FittedBox(fit: BoxFit.scaleDown, child: Text(m.moneyWhole(net), style: VBoldTile.figure(c.text, size: 24))),
                ]),
              ),
            ),
          ),
          const SizedBox(width: 18),
          Expanded(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                for (final (i, e) in categories.take(5).indexed) ...[
                  if (i > 0) const SizedBox(height: 7),
                  Row(children: [
                    Container(width: 9, height: 9, decoration: BoxDecoration(color: SpendCategories.of(e.key).color, borderRadius: BorderRadius.circular(3))),
                    const SizedBox(width: 6),
                    Expanded(child: Text(categoryLabel(l, e.key), maxLines: 1, overflow: TextOverflow.ellipsis, style: VText.caption(c))),
                  ]),
                  Padding(
                    padding: const EdgeInsets.only(left: 15),
                    child: FittedBox(fit: BoxFit.scaleDown, child: Text(m.moneyWhole(e.value), style: VText.amount(c, size: 16, weight: FontWeight.w600))),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Yuvarlak uçlu kalın dilimler; yeterince uzun dilimin ortasında simgesi.
class RingPainter extends CustomPainter {
  const RingPainter(this.parts, this.progress, {this.width = 25});

  /// (oran 0..1, renk, simge).
  final List<(double, Color, IconData?)> parts;
  final double progress;
  final double width;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = (Offset.zero & size).deflate(width / 2);
    final double radius = rect.width / 2;
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = width;
    if (parts.length == 1) {
      canvas.drawArc(rect, -math.pi / 2, 2 * math.pi * progress, false, paint..color = parts.first.$2);
      _icon(canvas, rect, math.pi / 2 * (progress * 4 - 1) / 3, parts.first.$3);
      return;
    }
    // Yuvarlak uç yayın iki yanına yarım kalınlık ekler; üstüne küçük boşluk.
    final double cap = width / radius;
    final double gap = cap + 4 / radius;
    // Çok küçük dilim de en az bir nokta kadar görünür; pay büyüklerden düşer.
    final double least = gap / (2 * math.pi);
    final double extra = parts.fold(0.0, (s, p) => s + math.max(0.0, least - p.$1));
    final double big = parts.fold(0.0, (s, p) => s + math.max(0.0, p.$1 - least));
    double start = -math.pi / 2;
    for (final (ratio, color, icon) in parts) {
      final double share = ratio <= least || big <= 0 ? least : ratio - extra * (ratio - least) / big;
      final double sweep = share * 2 * math.pi * progress;
      final double visible = math.max(0.001, sweep - gap);
      canvas.drawArc(rect, start + gap / 2, visible, false, paint
        ..color = color
        ..strokeCap = StrokeCap.round);
      if (visible * radius > 12) _icon(canvas, rect, start + gap / 2 + visible / 2, icon);
      start += sweep;
    }
  }

  void _icon(Canvas canvas, Rect rect, double angle, IconData? icon) {
    if (icon == null || progress < 0.9) return;
    final text = TextPainter(
      textDirection: TextDirection.ltr,
      text: TextSpan(
        text: String.fromCharCode(icon.codePoint),
        style: TextStyle(fontSize: 15, height: 1, fontFamily: icon.fontFamily, package: icon.fontPackage, color: Colors.white),
      ),
    )..layout();
    final at = rect.center + Offset.fromDirection(angle, rect.width / 2);
    text.paint(canvas, at - Offset(text.width / 2, text.height / 2));
    text.dispose();
  }

  @override
  bool shouldRepaint(RingPainter old) => old.progress != progress || old.parts.toString() != parts.toString();
}
