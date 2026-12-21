import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../debt.dart';
import '../finance.dart';
import '../l10n/labels.dart';
import '../market.dart';
import '../theme/app_theme.dart';

/// Ayın hesabı: gelir; harcanan, ödenen ve ödenecek olana bölünür.
/// Geriye kalan, ana sayfadaki "Ay sonunda kalan" tutarıdır ([Finance.monthEnd]).
class MonthSplit {
  const MonthSplit({required this.income, required this.spent, required this.paid, required this.due});

  final double income;

  /// Bu ay nakit (kartsız) harcanan.
  final double spent;

  /// Bu ay ödenmiş borçlar.
  final double paid;

  /// Bu ay daha ödenecek borçlar.
  final double due;

  double get left => income - spent - paid - due;

  factory MonthSplit.of({required double income, required double cashSpending, required List<Debt> debts, required DateTime now}) {
    double paid = 0;
    double due = 0;
    for (final d in debts) {
      final double amount = Finance.monthlyOutflow(d.toJson(), now);
      final settled = d.paidAmount ?? (d.isPaidThisMonth ? amount : 0.0);
      paid += settled;
      due += math.max(0.0, amount - settled);
    }
    return MonthSplit(income: income, spent: cashSpending, paid: paid, due: due);
  }
}

/// Ana sayfanın üstünde ayın kısa hesabı: kutusuz, kart ışığının üstünde.
/// Çubuk geliri gösterir; açık kalan kısım ay sonunda kalandır.
class MonthSummary extends StatelessWidget {
  const MonthSummary({super.key, required this.split, required this.month, this.onTap});

  final MonthSplit split;
  final DateTime month;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final h = context.vc;
    final m = MarketSettings.instance;
    final String name = capFirst(DateFormat('MMMM', context.dateLocale).format(month), context.dateLocale);
    final values = [split.spent, split.paid, split.due].map((v) => math.max(0.0, v)).toList();
    final labels = [l.spentLabel, l.homePaid, l.summaryDue];
    final colors = [h.textMuted, h.success, h.warning];
    final double whole = math.max(split.income, values.fold(0.0, (s, v) => s + v));
    final bool still = MediaQuery.disableAnimationsOf(context);

    return Semantics(
      button: onTap != null,
      label: [
        '${l.summaryIncome(name)} ${m.moneyWhole(split.income)}',
        for (int i = 0; i < 3; i++) '${labels[i]} ${m.moneyWhole(values[i])}',
      ].join(', '),
      excludeSemantics: true,
      child: GestureDetector(
        onTap: onTap,
        behavior: HitTestBehavior.opaque,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(children: [
                Expanded(child: Text(l.summaryIncome(name), maxLines: 1, overflow: TextOverflow.ellipsis, style: VText.label(h))),
                Text(m.moneyWhole(split.income), style: VText.amount(h, size: 13.5, color: h.textMuted, weight: FontWeight.w600)),
              ]),
              const SizedBox(height: 9),
              TweenAnimationBuilder<double>(
                tween: Tween(begin: still ? 1 : 0, end: 1),
                duration: still ? Duration.zero : const Duration(milliseconds: 700),
                curve: Curves.easeOutCubic,
                builder: (context, t, _) => CustomPaint(
                  size: const Size.fromHeight(6),
                  painter: _BarPainter(parts: [for (final v in values) whole > 0 ? v / whole : 0], progress: t, colors: colors, track: h.track),
                ),
              ),
              const SizedBox(height: 14),
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  for (int i = 0; i < 3; i++) ...[
                    if (i > 0) const SizedBox(width: 12),
                    Expanded(child: _item(h, colors[i], labels[i], m.moneyWhole(values[i]))),
                  ],
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _item(VColors h, Color color, String label, String value) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(children: [
          Container(
            width: 8,
            height: 8,
            decoration: BoxDecoration(color: color, shape: BoxShape.circle),
          ),
          const SizedBox(width: 6),
          Flexible(child: Text(label, maxLines: 1, overflow: TextOverflow.ellipsis, style: VText.label(h))),
        ]),
        const SizedBox(height: 3),
        FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.centerLeft,
          child: Text(value, maxLines: 1, style: VText.amount(h, size: 19, weight: FontWeight.w600)),
        ),
      ],
    );
  }
}

/// Parçalar arasında 2 pt boşluk; boşluktan arkadaki ışık görünür.
class _BarPainter extends CustomPainter {
  _BarPainter({required this.parts, required this.progress, required this.colors, required this.track});
  final List<Color> colors;
  final Color track;

  final List<double> parts;
  final double progress;

  static const double _gap = 2;
  static const double _min = 3;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.clipRRect(RRect.fromRectAndRadius(Offset.zero & size, Radius.circular(size.height / 2)));
    double x = 0;
    for (int i = 0; i < parts.length; i++) {
      if (parts[i] <= 0) continue;
      final double w = math.min(size.width - x, math.max(_min, parts[i] * size.width) * progress);
      if (w <= 0) break;
      canvas.drawRect(Rect.fromLTWH(x, 0, w, size.height), Paint()..color = colors[i]);
      x += w + _gap;
    }
    if (x < size.width) {
      canvas.drawRect(Rect.fromLTRB(x, 0, size.width, size.height), Paint()..color = track);
    }
  }

  @override
  bool shouldRepaint(_BarPainter old) => old.progress != progress || old.track != track || old.colors.toString() != colors.toString() || !_same(old.parts, parts);

  static bool _same(List<double> a, List<double> b) {
    if (a.length != b.length) return false;
    for (int i = 0; i < a.length; i++) {
      if (a[i] != b[i]) return false;
    }
    return true;
  }
}
