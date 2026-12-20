import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';

import '../banks.dart';
import '../debt.dart';
import '../finance.dart';
import '../l10n/labels.dart';
import '../market.dart';

/// Eğrideki ödeme: o gün çıkan toplam ve (ilk) bankanın adı.
typedef FlowPayment = ({int day, double amount, String bank, bool paid});

/// Ayın gün gün bakiyesi: gelirle başlar, nakit harcama ve ödemelerle iner.
/// Son gün, "Ay sonunda kalan" ile aynı tutardır ([Finance.monthEnd]).
class MonthFlow {
  const MonthFlow({required this.values, required this.payments, required this.today});

  /// [0] ayın başı, [n] n'inci günün sonu.
  final List<double> values;
  final List<FlowPayment> payments;
  final int today;

  int get days => values.length - 1;

  factory MonthFlow.of({required double income, required Iterable<dynamic> spending, required List<Debt> debts, required DateTime now}) {
    final int days = DateUtils.getDaysInMonth(now.year, now.month);
    final out = List<double>.filled(days + 1, 0);
    for (final item in spending) {
      final d = Finance.dateOf(item);
      if (d == null || d.year != now.year || d.month != now.month || Finance.cardOf(item) != null) continue;
      out[d.day] += ((item['amount'] ?? 0) as num).toDouble();
    }
    final Map<int, FlowPayment> byDay = {};
    for (final d in debts) {
      final double amount = Finance.monthlyOutflow(d.toJson(), now);
      if (amount <= 0) continue;
      // Ödenen en geç bugün çıkmıştır; geciken en erken bugün çıkar.
      final int day = d.isPaidThisMonth ? math.min(d.payDay.clamp(1, days), now.day) : math.max(_dueDay(d, now, days), now.day);
      out[day] += amount;
      final old = byDay[day];
      byDay[day] = old == null
          ? (day: day, amount: amount, bank: d.bankName, paid: d.isPaidThisMonth)
          : (day: day, amount: old.amount + amount, bank: old.bank, paid: old.paid && d.isPaidThisMonth);
    }
    double left = income;
    return MonthFlow(
      values: [for (final o in out) left -= o],
      payments: byDay.values.toList()..sort((a, b) => a.day.compareTo(b.day)),
      today: now.day,
    );
  }

  static int _dueDay(Debt d, DateTime now, int days) {
    final due = d.nextDue(now);
    if (due.isBefore(DateTime(now.year, now.month))) return 1;
    return due.year == now.year && due.month == now.month ? due.day : days;
  }
}

/// Ayın eğrisi. Parmakla gezdirince o günün bakiyesi görünür.
class MonthCurve extends StatefulWidget {
  const MonthCurve({super.key, required this.flow, this.onTap, this.height = 224, this.tint = const Color(0xFF2456C2)});

  final MonthFlow flow;
  final VoidCallback? onTap;
  final double height;

  /// Arkadaki rengin tonu: noktaların çerçevesi bu renkte olur.
  final Color tint;

  @override
  State<MonthCurve> createState() => _MonthCurveState();
}

class _MonthCurveState extends State<MonthCurve> {
  int? _day;

  void _scrub(double dx, double width) {
    final int day = _Geometry.dayAt(dx, width, widget.flow.days);
    if (day == _day) return;
    HapticFeedback.selectionClick();
    setState(() => _day = day);
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final now = DateTime.now();
    final date = DateFormat('d MMM', context.dateLocale);
    final int shown = _day ?? widget.flow.today;
    final String money = MarketSettings.instance.moneyWhole(widget.flow.values[shown]);
    final String bubble = _day == null || _day == widget.flow.today ? l.curveToday(money) : '${date.format(DateTime(now.year, now.month, shown))}  $money';

    return Semantics(
      button: true,
      label: '${l.homePaymentCalendar}, $bubble',
      excludeSemantics: true,
      child: LayoutBuilder(
        builder: (context, box) => GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: widget.onTap,
          onHorizontalDragStart: (d) => _scrub(d.localPosition.dx, box.maxWidth),
          onHorizontalDragUpdate: (d) => _scrub(d.localPosition.dx, box.maxWidth),
          onHorizontalDragEnd: (_) => setState(() => _day = null),
          onHorizontalDragCancel: () => setState(() => _day = null),
          child: TweenAnimationBuilder<double>(
            tween: Tween(begin: 0, end: 1),
            duration: MediaQuery.disableAnimationsOf(context) ? Duration.zero : const Duration(milliseconds: 1000),
            curve: Curves.easeOutCubic,
            builder: (context, t, _) => CustomPaint(
              size: Size(box.maxWidth, widget.height),
              painter: _CurvePainter(
                flow: widget.flow,
                day: shown,
                bubble: bubble,
                first: date.format(DateTime(now.year, now.month)),
                last: date.format(DateTime(now.year, now.month, widget.flow.days)),
                amounts: [for (final p in widget.flow.payments) MarketSettings.instance.moneyWhole(p.amount)],
                font: DefaultTextStyle.of(context).style,
                progress: t,
                tint: widget.tint,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

abstract final class _Geometry {
  static const double left = 20, right = 26;

  static double x(num day, double width, int days) => left + day / days * (width - left - right);

  static int dayAt(double dx, double width, int days) => ((dx - left) / (width - left - right) * days).round().clamp(1, days);
}

class _CurvePainter extends CustomPainter {
  const _CurvePainter({required this.flow, required this.day, required this.bubble, required this.first, required this.last, required this.amounts, required this.font, required this.progress, required this.tint});

  final MonthFlow flow;

  /// Gösterilen gün (bugün ya da parmağın altındaki).
  final int day;
  final String bubble;
  final String first;
  final String last;
  final List<String> amounts;
  final TextStyle font;
  final double progress;
  final Color tint;

  static const double _puck = 11.5;

  TextPainter _layout(String text, {double size = 13, FontWeight weight = FontWeight.w600, Color color = Colors.white}) => TextPainter(
        textDirection: ui.TextDirection.ltr,
        text: TextSpan(
          text: text,
          style: font.copyWith(fontSize: size, height: 1.2, letterSpacing: -0.2, fontWeight: weight, color: color, fontFeatures: const [FontFeature.tabularFigures()]),
        ),
      )..layout();

  /// Yazıyı çizer, kapladığı alanı döndürür.
  Rect _text(Canvas canvas, String text, Offset at, {double size = 13, FontWeight weight = FontWeight.w600, Color color = Colors.white, double align = 0, double maxX = double.infinity}) {
    final tp = _layout(text, size: size, weight: weight, color: color);
    final double x = (at.dx - tp.width * align).clamp(8.0, math.max(8.0, maxX - tp.width - 8));
    tp.paint(canvas, Offset(x, at.dy));
    final Rect box = Offset(x, at.dy) & tp.size;
    tp.dispose();
    return box;
  }

  @override
  void paint(Canvas canvas, Size size) {
    final double w = size.width;
    final double base = size.height - 30;
    const double ceiling = 42;
    final double high = flow.values.reduce(math.max), low = flow.values.reduce(math.min);
    // Küçük oynamalar uçurum gibi görünmesin.
    final double span = math.max(high - low, high.abs() * 0.25 + 1);
    double y(double v) => ceiling + (high - v) / span * (base - 34 - ceiling);
    double x(num d) => _Geometry.x(d, w, flow.days);

    final curve = Path()..moveTo(0, y(flow.values[0]));
    curve.lineTo(x(0), y(flow.values[0]));
    for (int d = 1; d <= flow.days; d++) {
      final double x0 = x(d - 1), x1 = x(d), y0 = y(flow.values[d - 1]), y1 = y(flow.values[d]);
      (y1 - y0).abs() < 1 ? curve.lineTo(x1, y1) : curve.cubicTo((x0 + x1) / 2, y0, (x0 + x1) / 2, y1, x1, y1);
    }
    curve.lineTo(w, y(flow.values.last));
    final area = Path.from(curve)
      ..lineTo(w, size.height)
      ..lineTo(0, size.height)
      ..close();

    final double tx = x(flow.today);
    final double seen = w * progress;

    // Geçen günler dolu, kalan günler noktalı.
    canvas.save();
    canvas.clipRect(Rect.fromLTRB(0, 0, math.min(tx, seen), size.height));
    canvas.drawPath(area, Paint()..shader = ui.Gradient.linear(Offset(0, ceiling), Offset(0, size.height), const [Color(0x38FFFFFF), Color(0x00FFFFFF)]));
    canvas.drawPath(
      curve,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.6
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round
        ..color = Colors.white,
    );
    canvas.restore();
    if (seen > tx) {
      canvas.save();
      canvas.clipRect(Rect.fromLTRB(tx, 0, seen, size.height));
      canvas.drawPath(area, Paint()..color = const Color(0x0DFFFFFF));
      final dots = Paint()..color = const Color(0xBFFFFFFF);
      for (final metric in curve.computeMetrics()) {
        for (double at = 0; at < metric.length; at += 7) {
          final p = metric.getTangentForOffset(at)?.position;
          if (p != null && p.dx > tx) canvas.drawCircle(p, 1.4, dots);
        }
      }
      canvas.restore();
    }

    _text(canvas, first, Offset(x(0), size.height - 22), size: 12, weight: FontWeight.w500, color: const Color(0xB3FFFFFF));
    _text(canvas, last, Offset(w - 20, size.height - 22), size: 12, weight: FontWeight.w500, color: const Color(0xB3FFFFFF), align: 1);

    if (progress < 0.6) return;
    final double fade = ((progress - 0.6) / 0.4).clamp(0.0, 1.0);
    Color a(Color color) => color.withValues(alpha: color.a * fade);

    // Seçili gün.
    final Offset at = Offset(x(day), y(flow.values[day]));
    canvas.drawLine(Offset(at.dx, 26), Offset(at.dx, base), Paint()..color = a(const Color(0x47FFFFFF)));
    if (!flow.payments.any((p) => p.day == day)) {
      canvas.drawCircle(at, 11, Paint()..color = a(const Color(0x40FFFFFF)));
      canvas.drawCircle(at, 6, Paint()..color = a(Colors.white));
      canvas.drawCircle(
        at,
        6,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2
          ..color = a(tint),
      );
    }
    final List<Rect> taken = [_text(canvas, bubble, Offset(at.dx, 4), size: 15, color: a(Colors.white), align: 0.5, maxX: w).inflate(4)];

    // Ödemeler: bankanın renginde, baş harfli.
    final List<Offset> pucks = [for (final p in flow.payments) Offset(x(p.day), y(flow.values[p.day]))];
    taken.addAll([for (final c in pucks) Rect.fromCircle(center: c, radius: _puck + 3)]);
    for (final (i, p) in flow.payments.indexed) {
      final Offset c = pucks[i];
      canvas.drawCircle(c, _puck, Paint()..color = a(cardInk(p.bank)));
      canvas.drawCircle(
        c,
        _puck,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2
          ..color = a(Colors.white),
      );
      _text(canvas, p.bank.characters.first.toUpperCase(), c - const Offset(0, 6.5), size: 11, weight: FontWeight.w700, color: a(Colors.white), align: 0.5, maxX: w + 8);
    }

    // Tutarlar: noktanın sağında ya da solunda, altında ya da üstünde; hiçbir
    // yazıya ve noktaya değmeyen ilk yere yazılır, yer yoksa yazılmaz.
    for (final (i, c) in pucks.indexed) {
      final tp = _layout(amounts[i], size: 12, color: a(const Color(0xE6FFFFFF)));
      final double gap = _puck + 5;
      final List<Offset> spots = [
        Offset(c.dx + gap, c.dy + 4),
        Offset(c.dx - gap - tp.width, c.dy + 4),
        Offset(c.dx + gap, c.dy - tp.height - 4),
        Offset(c.dx - gap - tp.width, c.dy - tp.height - 4),
        Offset(c.dx - tp.width / 2, c.dy + gap),
      ];
      for (final spot in spots) {
        final Rect box = spot & tp.size;
        if (box.left < 6 || box.right > w - 6 || box.bottom > base + 6) continue;
        if (taken.any((r) => r.overlaps(box.inflate(3)))) continue;
        tp.paint(canvas, spot);
        taken.add(box);
        break;
      }
      tp.dispose();
    }
  }

  @override
  bool shouldRepaint(_CurvePainter old) => old.progress != progress || old.tint != tint || old.day != day || old.bubble != bubble || old.flow.values.toString() != flow.values.toString() || old.amounts.toString() != amounts.toString();
}
