import 'package:flutter/material.dart';

import '../debt.dart';
import '../finance.dart';
import '../l10n/labels.dart';
import '../market.dart';
import '../theme/app_theme.dart';
import 'bank_card.dart';

/// Display groups only. Individual products keep their persistent IDs.
class WalletBank {
  WalletBank(this.name);
  final String name;
  final products = <Debt>[];

  static String keyOf(String name) => name.trim().replaceAll(RegExp(r'\s+'), ' ').toLowerCase();
  String get key => keyOf(name);
  double get total => Finance.cents(products.fold<double>(0, (s, d) => s + (d.amount > 0 ? d.amount : 0)));
  double due(DateTime now) => Finance.cents(products.where((d) => d.isDueThisMonth(now))
      .fold<double>(0, (s, d) => s + d.due));

  static List<WalletBank> group(Iterable<Debt> debts) {
    final groups = <String, WalletBank>{};
    for (final d in debts) {
      if (d.closedLoan) continue;
      groups.putIfAbsent(keyOf(d.bankName), () => WalletBank(d.bankName.trim())).products.add(d);
    }
    return groups.values.toList();
  }
}

class BankWallet extends StatelessWidget {
  const BankWallet({super.key, required this.banks, required this.active, required this.onSelect,
      required this.onOpen, required this.onBrowse});
  final List<WalletBank> banks;
  final WalletBank active;
  final ValueChanged<WalletBank> onSelect;
  final VoidCallback onOpen;
  final VoidCallback onBrowse;
  static const lime = Color(0xFF9FE870);

  @override
  Widget build(BuildContext context) {
    final index = banks.indexOf(active);
    final l = context.l10n;
    final m = MarketSettings.instance;
    final tr = context.dateLocale == 'tr';
    final back = [
      for (int i = 1; i < banks.length && i <= 2; i++) banks[(index + i) % banks.length],
    ].reversed.toList();
    final due = active.due(DateTime.now());
    final duration = MediaQuery.disableAnimationsOf(context) ? Duration.zero : const Duration(milliseconds: 240);

    void step(int delta) {
      if (banks.length > 1) onSelect(banks[(index + delta) % banks.length]);
    }

    Widget face(WalletBank bank, bool front) {
      final name = bank.name.isEmpty ? l.defaultBankAccountName : bank.name;
      final tap = front ? onOpen : () => onSelect(bank);
      return Semantics(
        button: true, selected: front, onTap: tap, excludeSemantics: true,
        label: '$name, ${m.money(bank.total)}${front ? ', ${l.homeDueThisMonth} ${m.money(due)}' : ''}',
        child: GestureDetector(
          key: ValueKey('wallet-bank-${bank.key}'),
          onTap: tap, behavior: HitTestBehavior.opaque,
          child: DecoratedBox(
            decoration: BoxDecoration(borderRadius: BorderRadius.circular(18),
                boxShadow: const [BoxShadow(color: Color(0x29000000), blurRadius: 12, offset: Offset(0, 4))]),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(18),
              child: CustomPaint(
                painter: front ? const CardArt(Color(0xFF29313E), 2) : CardArt.of(name),
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 18),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    SizedBox(height: 46, child: Row(children: [
                      Expanded(child: Text(name, maxLines: 1, overflow: TextOverflow.ellipsis,
                          style: VText.title(context.vc, size: front ? 19 : 16).copyWith(color: Colors.white))),
                      const SizedBox(width: 10),
                      if (front)
                        const Icon(VIcons.checkCircle, color: lime, size: 21)
                      else
                        Flexible(child: Align(alignment: Alignment.centerRight, child: FittedBox(fit: BoxFit.scaleDown, child: Text(m.moneyWhole(bank.total),
                            style: VText.amount(context.vc, size: 14, color: Colors.white))))),
                    ])),
                    if (front) ...[
                      const SizedBox(height: 8),
                      Row(children: [
                        Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          Text(tr ? 'Banka borcu' : 'Bank total', style: VText.caption(context.vc, color: Colors.white70)),
                          FittedBox(fit: BoxFit.scaleDown, child: Text(m.money(active.total), key: const Key('wallet-bank-total'),
                              style: VText.amount(context.vc, size: 23, color: Colors.white))),
                        ])),
                        Container(width: 1, height: 38, color: Colors.white30, margin: const EdgeInsets.symmetric(horizontal: 14)),
                        Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          Text(tr ? 'Bu ay' : 'This month', style: VText.caption(context.vc, color: Colors.white70)),
                          FittedBox(fit: BoxFit.scaleDown, child: Text(m.money(due),
                              style: VText.amount(context.vc, size: 23, color: lime))),
                        ])),
                      ]),
                      const SizedBox(height: 17),
                    ] else const SizedBox(height: 24),
                  ]),
                ),
              ),
            ),
          ),
        ),
      );
    }

    return Column(children: [
      GestureDetector(
        onHorizontalDragEnd: (details) {
          final velocity = details.primaryVelocity ?? 0;
          if (velocity.abs() > 90) step(velocity < 0 ? 1 : -1);
        },
        child: MediaQuery.withClampedTextScaling(maxScaleFactor: 1.25,
          child: AnimatedSwitcher(
            duration: duration,
            child: Stack(key: ValueKey(active.key), children: [
              for (final (i, bank) in back.indexed)
                Positioned(top: i * 46.0, left: (back.length - i) * 7.0, right: (back.length - i) * 7.0, child: face(bank, false)),
              Padding(padding: EdgeInsets.only(top: back.length * 46.0), child: face(active, true)),
            ]),
          ),
        ),
      ),
      if (banks.length > 1)
        Row(mainAxisAlignment: MainAxisAlignment.center, children: [
          IconButton(tooltip: MaterialLocalizations.of(context).previousPageTooltip,
              onPressed: () => step(-1), icon: const Icon(VIconsLine.caretLeft, size: 17)),
          Flexible(child: TextButton(key: const Key('wallet-browse'), onPressed: onBrowse,
              child: Text("${tr ? 'Bankalar' : 'Banks'}  ${index + 1} / ${banks.length}",
                  style: VText.label(context.vc, color: context.vc.text)))),
          IconButton(tooltip: MaterialLocalizations.of(context).nextPageTooltip,
              onPressed: () => step(1), icon: const Icon(VIconsLine.caretRight, size: 17)),
        ]),
    ]);
  }
}
