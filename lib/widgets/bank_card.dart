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

/// Cüzdandaki kart: bankanın düz renginde, ton üstüne ton sakin bir desenle.
class BankCardFace extends StatelessWidget {
  const BankCardFace(this.debt, {super.key, this.detail = 1});

  static const double height = 212;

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
          boxShadow: [BoxShadow(color: Color(0x38000000), blurRadius: 10, offset: Offset(0, -1))],
        ),
        child: ClipRRect(
          borderRadius: _radius,
          child: CustomPaint(
            painter: _CardArt(cardInk(debt.bankName), debt.bankName.codeUnits.fold(0, (s, x) => s + x) % 3),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(18, 11, 18, 16),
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
}

class _CardArt extends CustomPainter {
  const _CardArt(this.color, this.variant);

  final Color color;

  /// 0: eğik yüzeyler, 1: iç içe halkalar, 2: dalgalar.
  final int variant;

  @override
  void paint(Canvas canvas, Size size) {
    final double w = size.width, h = size.height;
    canvas.drawRect(Offset.zero & size, Paint()..color = color);
    final light = Paint()..color = const Color(0x0EFFFFFF);
    switch (variant) {
      case 0:
        for (final (top, bottom) in const [(0.53, 0.17), (0.78, 0.41)]) {
          canvas.drawPath(
            Path()
              ..moveTo(w * top, 0)
              ..lineTo(w, 0)
              ..lineTo(w, h)
              ..lineTo(w * bottom, h)
              ..close(),
            light,
          );
        }
      case 1:
        for (int i = 0; i < 15; i++) {
          canvas.drawCircle(
            Offset(w * 0.92, h * 0.97),
            34 + i * 20,
            Paint()
              ..style = PaintingStyle.stroke
              ..color = Colors.white.withValues(alpha: 0.15 - i * 0.006),
          );
        }
      default:
        for (final (from, right) in const [(0.0, 0.18), (0.17, 0.5), (0.47, 0.77)]) {
          canvas.drawPath(
            Path()
              ..moveTo(w * from, h)
              ..cubicTo(w * (from + 0.25), h * (right + 0.5), w * (from + 0.5), h * (right + 0.67), w, h * right)
              ..lineTo(w, h)
              ..close(),
            light,
          );
        }
    }
  }

  @override
  bool shouldRepaint(_CardArt old) => old.color != color || old.variant != variant;
}
