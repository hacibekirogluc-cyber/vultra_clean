import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../debt.dart';
import '../l10n/labels.dart' show DebtType;
import '../market.dart';
import 'bank_card.dart';

/// Tanıtım ve giriş ekranındaki örnek cüzdan. Tutarlar örnektir; kullanıcının
/// kayıtlarıyla ilgisi yoktur ve hiçbir yere yazılmaz.
class SampleWallet extends StatelessWidget {
  /// Kart, kredi ve kart.
  const SampleWallet({super.key, this.height = 300}) : _debtsOnly = false;

  /// Kredi ve ek hesap.
  const SampleWallet.debts({super.key, this.height = 250}) : _debtsOnly = true;

  final double height;
  final bool _debtsOnly;

  static const double _step = 58;

  List<Debt> _samples() {
    final bool tr = MarketSettings.instance.isTR;
    final now = DateTime.now();
    DateTime soon(int days) => DateTime(now.year, now.month, now.day + days);
    CardStatement statement(int days, double debt) => CardStatement(id: 'ornek', cut: now, due: soon(days), debt: debt);
    final loan = Debt(
      bankName: tr ? 'İş Bankası' : 'Wells Fargo',
      amount: tr ? 127380 : 14820,
      monthlyInstallment: tr ? 5790 : 412,
      payDay: 17,
      type: DebtType.loan,
      totalMonths: 36,
      paidMonths: 14,
      statement: statement(8, 0),
    );
    if (_debtsOnly) {
      return [
        loan,
        Debt(
          bankName: tr ? 'TEB' : 'U.S. Bank',
          amount: tr ? 5000 : 650,
          limit: tr ? 12000 : 2000,
          interestRate: tr ? 4.25 : 19.9,
          payDay: 28,
          type: DebtType.overdraft,
          statement: statement(5, 0),
        ),
      ];
    }
    return [
      Debt(bankName: tr ? 'Akbank' : 'Bank of America', amount: tr ? 8910 : 640, payDay: 9, type: DebtType.creditCard, isPaidThisMonth: true),
      loan,
      Debt(
        bankName: tr ? 'Garanti BBVA' : 'Chase',
        amount: tr ? 14250 : 1180,
        limit: tr ? 40000 : 5000,
        payDay: 12,
        type: DebtType.creditCard,
        last4: '0000',
        statement: statement(3, tr ? 14250 : 1180),
      ),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final cards = _samples();
    return ExcludeSemantics(
      child: MediaQuery.withNoTextScaling(
        child: SizedBox(
          height: math.min(height, MediaQuery.sizeOf(context).height * 0.36),
          child: FittedBox(
            child: SizedBox(
              width: 350,
              height: (cards.length - 1) * _step + BankCardFace.height,
              child: Stack(children: [
                for (final (i, d) in cards.indexed)
                  Positioned(
                    top: i * _step,
                    left: 0,
                    right: 0,
                    child: BankCardFace(d, detail: i == cards.length - 1 ? 1 : 0),
                  ),
              ]),
            ),
          ),
        ),
      ),
    );
  }
}
