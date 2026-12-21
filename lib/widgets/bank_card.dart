import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../banks.dart';
import '../debt.dart';
import '../l10n/labels.dart';
import '../market.dart';
import '../theme/app_theme.dart';

export '../banks.dart' show cardInk;

/// Son ödeme gününe kalan süre: "Gecikti", "Bugün", "3 gün sonra".
String whenLabel(AppLocalizations l, DateTime due, DateTime now) {
  final int days = DateTime(due.year, due.month, due.day).difference(DateTime(now.year, now.month, now.day)).inDays;
  if (days < 0) return l.overdue;
  if (days == 0) return l.today;
  if (days == 1) return l.tomorrow;
  return l.inDays(days);
}

/// "12 Aralık, 3 gün sonra" ya da "Bu ay ödendi".
String dueLine(BuildContext context, Debt d) {
  final l = context.l10n;
  final now = DateTime.now();
  if (d.isPaidThisMonth) return l.paidThisMonth;
  final due = d.nextDue(now);
  return l.dateAndWhen(DateFormat('d MMMM', context.dateLocale).format(due), whenLabel(l, due, now));
}

/// Gerçek kart görünümü: bankanın renginde metal yüzey, ince dalga deseni, çip.
/// Kredide ve ek hesapta çip yerine ilerleme çubuğu durur.
class BankCardFace extends StatelessWidget {
  const BankCardFace(this.debt, {super.key, this.detail = 1, this.compact = false});

  static const double height = 212;
  static const double summaryHeight = 108;
  final bool compact;

  /// Cüzdanda kapalıyken görünen üst şerit.
  static const double strip = 62;

  final Debt debt;

  /// Alt bilgilerin görünürlüğü (0: cüzdanda kapalı, 1: açık kart).
  final double detail;

  static const _radius = BorderRadius.all(Radius.circular(16));
  static const _soft = Color(0xD9FFFFFF);
  static const _line1 = TextStyle(fontSize: 18, height: 1.3, fontWeight: FontWeight.w600, letterSpacing: -0.4, color: Colors.white, fontFeatures: [FontFeature.tabularFigures()]);
  static const _line2 = TextStyle(fontSize: 13.5, height: 1.35, letterSpacing: -0.1, color: _soft, fontFeatures: [FontFeature.tabularFigures()]);

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final m = MarketSettings.instance;
    final double amount = debt.isLoan ? debt.due : debt.amount;
    if (compact) return _summary(context, amount);
    final String available = m.moneyWhole((debt.limit - debt.amount).clamp(0, double.infinity));
    final List<(String, String)> facts;
    if (debt.isLoan) {
      facts = [
        (l.remainingDebt, m.moneyWhole(debt.amount)),
        (l.monthlyInstallment, m.moneyWhole(debt.monthlyInstallment)),
        (l.detailInstallments, '${debt.paidMonths}/${debt.totalMonths}'),
      ];
    } else {
      facts = [
        (debt.isOverdraft ? l.overdraftUsed : (debt.statement != null ? l.stDebt : l.currentDebt), m.moneyWhole(debt.amount)),
        if (debt.limit > 0) ...[(l.limitShort, m.moneyWhole(debt.limit)), (l.availableShort, available)],
      ];
    }
    final String kind = debt.last4 != null
        ? '•••• ${debt.last4}'
        : debt.isLoan && debt.loanKind.isNotEmpty
            ? loanKindLabel(l, debt.loanKind)
            : (debt.isCard ? '' : debtTypeLabel(l, debt.type));
    final double shown = detail.clamp(0.0, 1.0);

    return Semantics(
      button: true,
      label: '${debt.bankName}, $kind, ${m.moneyWhole(amount)}, ${dueLine(context, debt)}',
      excludeSemantics: true,
      child: Container(
        height: height,
        decoration: const BoxDecoration(
          borderRadius: _radius,
          boxShadow: [
            BoxShadow(color: Color(0x33000000), blurRadius: 10, offset: Offset(0, -1)),
            BoxShadow(color: Color(0x47000000), blurRadius: 26, spreadRadius: -6, offset: Offset(0, 16)),
          ],
        ),
        child: ClipRRect(
          borderRadius: _radius,
          child: CustomPaint(
            painter: CardArt.of(debt.bankName),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 13, 20, 16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(children: [
                    Expanded(child: Text(debt.bankName, maxLines: 1, overflow: TextOverflow.ellipsis, style: _line1)),
                    const SizedBox(width: 12),
                    Opacity(opacity: 1 - shown, child: Text(m.moneyWhole(amount), style: _line1)),
                  ]),
                  Row(children: [
                    Expanded(child: Text(dueLine(context, debt), maxLines: 1, overflow: TextOverflow.ellipsis, style: _line2)),
                    const SizedBox(width: 12),
                    Text(kind, style: _line2),
                  ]),
                  const Spacer(),
                  if (debt.isCard)
                    const Row(children: [
                      CustomPaint(size: Size(44, 34), painter: _ChipPainter()),
                      SizedBox(width: 12),
                      CustomPaint(size: Size(18, 24), painter: _ContactlessPainter()),
                    ])
                  else
                    _bar(),
                  const Spacer(),
                  Opacity(
                    opacity: shown,
                    child: Row(children: [
                      for (final (i, (label, value)) in facts.indexed) ...[
                        if (i > 0) const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: i == 0 ? CrossAxisAlignment.start : (i == facts.length - 1 ? CrossAxisAlignment.end : CrossAxisAlignment.center),
                            children: [
                              Text(label, maxLines: 1, overflow: TextOverflow.ellipsis, style: _line2),
                              FittedBox(fit: BoxFit.scaleDown, child: Text(value, style: _line1)),
                            ],
                          ),
                        ),
                      ],
                    ]),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  /// Kredide ödenen taksit, ek hesapta kullanılan limit.
  /// Mat, okunur hesap özeti; kart ayrıntısı açıldığında tam yüz korunur.
  Widget _summary(BuildContext context, double amount) {
    final c = context.vc;
    final l = context.l10n;
    final m = MarketSettings.instance;
    final suffix = debt.last4 == null ? '' : ' •••• ${debt.last4}';
    final String due = dueLine(context, debt);
    return Semantics(
      button: true,
      label: '${debt.bankName}$suffix, ${m.moneyWhole(amount)}, $due',
      excludeSemantics: true,
      child: SizedBox(
        height: summaryHeight,
        child: VCard(
          color: c.surfaceAlt,
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          child: Row(
            children: [
              VTile(icon: debt.isLoan ? VIconsLine.bank : (debt.isOverdraft ? VIcons.percent : VIconsLine.creditCard),
                  color: cardInk(debt.bankName), size: 36),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Text('${debt.bankName}$suffix', maxLines: 1, overflow: TextOverflow.ellipsis, style: VText.heading(c)),
                    const SizedBox(height: 3),
                    FittedBox(fit: BoxFit.scaleDown, alignment: Alignment.centerLeft,
                        child: Text(m.moneyWhole(amount), style: VText.display(c, size: 26))),
                    const SizedBox(height: 3),
                    Text(due, maxLines: 1, overflow: TextOverflow.ellipsis, style: VText.caption(c)),
                  ],
                ),
              ),
              Icon(VIconsLine.caretRight, color: c.textMuted, size: 18),
            ],
          ),
        ),
      ),
    );
  }

  Widget _bar() {
    final double value = debt.isLoan ? (debt.totalMonths > 0 ? debt.paidMonths / debt.totalMonths : 0) : (debt.limit > 0 ? debt.amount / debt.limit : 0);
    return ClipRRect(
      borderRadius: BorderRadius.circular(4),
      child: LinearProgressIndicator(value: value.clamp(0.0, 1.0), minHeight: 8, color: Colors.white, backgroundColor: const Color(0x3DFFFFFF)),
    );
  }
}

/// Kartın yüzeyi: ışık alan metal, silik dalga deseni ve üstten yumuşak parıltı.
class CardArt extends CustomPainter {
  const CardArt(this.color, this.seed);

  factory CardArt.of(String bankName) => CardArt(cardInk(bankName), bankName.codeUnits.fold(0, (s, x) => s + x) % 12 / 2);

  final Color color;

  /// Desenin kayması; her bankanınki farklı durur.
  final double seed;

  static Color light(Color color) => Color.lerp(color, Colors.white, 0.09)!;
  static Color deep(Color color) => Color.lerp(color, Colors.black, 0.46)!;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    final double w = size.width, h = size.height;
    canvas.drawRect(
      rect,
      Paint()..shader = RadialGradient(center: const Alignment(-0.76, -1), radius: 1.75, colors: [light(color), deep(color)]).createShader(rect),
    );
    paintWaves(canvas, size, seed: seed);
    canvas.drawRect(
      rect,
      Paint()
        ..shader = LinearGradient(
          begin: const Alignment(-0.35, -1),
          end: const Alignment(0.35, 1),
          colors: const [Color(0x29FFFFFF), Color(0x00FFFFFF)],
          stops: const [0, 0.42],
        ).createShader(Rect.fromLTWH(0, 0, w, h)),
    );
    // Kenar ışığı.
    canvas.drawRRect(
      RRect.fromRectAndRadius(rect.deflate(0.5), Radius.circular(math.min(16, h * 0.16))),
      Paint()
        ..style = PaintingStyle.stroke
        ..shader = const LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Color(0x66FFFFFF), Color(0x14FFFFFF)]).createShader(rect),
    );
  }

  @override
  bool shouldRepaint(CardArt old) => old.color != color || old.seed != seed;
}

class _ChipPainter extends CustomPainter {
  const _ChipPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    final double w = size.width, h = size.height;
    canvas.drawRRect(
      RRect.fromRectAndRadius(rect, const Radius.circular(7)),
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFFF6E3AE), Color(0xFFC9A354), Color(0xFFEBCF8B)],
        ).createShader(rect),
    );
    final line = Paint()
      ..style = PaintingStyle.stroke
      ..color = const Color(0xBF7A5B1E);
    final core = Rect.fromCenter(center: rect.center, width: w * 0.36, height: h * 0.5);
    canvas.drawRRect(RRect.fromRectAndRadius(core, const Radius.circular(5)), line);
    for (final double y in [h * 0.34, h * 0.66]) {
      canvas.drawLine(Offset(0, y), Offset(core.left, y), line);
      canvas.drawLine(Offset(core.right, y), Offset(w, y), line);
    }
    canvas.drawLine(Offset(w / 2, 0), Offset(w / 2, core.top), line);
    canvas.drawLine(Offset(w / 2, core.bottom), Offset(w / 2, h), line);
  }

  @override
  bool shouldRepaint(_ChipPainter old) => false;
}

/// Temassız ödeme işareti: iç içe üç yay.
class _ContactlessPainter extends CustomPainter {
  const _ContactlessPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeWidth = 1.8
      ..color = const Color(0xE6FFFFFF);
    for (final double r in [7, 12, 17]) {
      canvas.drawArc(Rect.fromCircle(center: Offset(-2, size.height / 2), radius: r), -0.62, 1.24, false, paint);
    }
  }

  @override
  bool shouldRepaint(_ContactlessPainter old) => false;
}

/// Açık kartın sahnesi: kartın renginde ışık, ortasında kart; renk kartın
/// altında sayfa zeminine akar. [card] verilmezse yeri boş kalır (uçuş sırasında).
class CardStage extends StatelessWidget {
  const CardStage(this.debt, {super.key, this.card});

  final Debt debt;
  final Widget? card;

  /// Kartın, güvenli alanın altından başladığı yer.
  static const double cardTop = 64;

  static double heightFor(double safeTop) => safeTop + cardTop + BankCardFace.height + 40;

  @override
  Widget build(BuildContext context) {
    final double safeTop = MediaQuery.paddingOf(context).top;
    final Color ink = cardInk(debt.bankName);
    final double solid = safeTop + cardTop + BankCardFace.height * 0.42;
    return SizedBox(
      height: heightFor(safeTop),
      child: Stack(clipBehavior: Clip.none, children: [
        Positioned(top: -VGlow.lead, left: 0, right: 0, child: VGlow(color: ink, solid: solid, tail: heightFor(safeTop) - solid)),
        if (card != null) Positioned(top: safeTop + cardTop, left: 16, right: 16, child: card!),
      ]),
    );
  }
}
