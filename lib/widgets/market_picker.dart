import 'package:flutter/material.dart';

import '../l10n/labels.dart';
import '../market.dart';
import '../theme/app_theme.dart';

/// Ana para birimi (pazar) seçimi. İlk açılışta ve profil ekranından açılır.
Future<void> showMarketPicker(BuildContext context, {bool firstRun = false}) {
  final l = context.l10n;
  final MarketSettings settings = MarketSettings.instance;
  final bool hasLocalData = settings.isChosen && !firstRun;

  return showModalBottomSheet(
    context: context,
    isDismissible: !firstRun,
    enableDrag: !firstRun,
    builder: (context) => SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(24, 12, 24, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const VSheetHandle(),
            Text(l.marketPickerTitle, style: VText.title(context.vc, size: 18)),
            const SizedBox(height: 6),
            Text(l.marketPickerSubtitle, style: VText.body(context.vc, color: context.vc.textMuted)),
            const SizedBox(height: 20),
            _option(context, Market.tr, '🇹🇷', l.marketTurkey, 'TL (₺)'),
            const SizedBox(height: 10),
            _option(context, Market.us, '🇺🇸', l.marketUnitedStates, r'US Dollar ($)'),
            if (hasLocalData) ...[
              const SizedBox(height: 16),
              Text(l.marketChangeWarning, style: VText.caption(context.vc, color: context.vc.warning)),
            ],
          ],
        ),
      ),
    ),
  );
}

Widget _option(BuildContext context, Market market, String flag, String title, String subtitle) {
  final bool selected = MarketSettings.instance.market == market;
  final c = context.vc;
  return InkWell(
    borderRadius: BorderRadius.circular(VRadius.card),
    onTap: () async {
      await MarketSettings.instance.setMarket(market);
      if (context.mounted) Navigator.pop(context);
    },
    child: Ink(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: selected ? c.accentSoft : c.surfaceAlt,
        borderRadius: BorderRadius.circular(VRadius.card),
        border: Border.all(color: selected ? c.accent : c.border, width: selected ? 1.5 : 1),
      ),
      child: Row(
        children: [
          Text(flag, style: const TextStyle(fontSize: 26)),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: VText.body(c, weight: FontWeight.w600)),
                Text(subtitle, style: VText.caption(c)),
              ],
            ),
          ),
          if (selected) Icon(Icons.check_circle_rounded, color: c.accent),
        ],
      ),
    ),
  );
}
