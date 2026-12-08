import 'package:flutter/material.dart';

import '../l10n/labels.dart';
import '../market.dart';

/// Ana para birimi (pazar) seçimi. İlk açılışta ve profil ekranından açılır.
Future<void> showMarketPicker(BuildContext context, {bool firstRun = false}) {
  final l = context.l10n;
  final MarketSettings settings = MarketSettings.instance;
  final bool hasLocalData = settings.isChosen && !firstRun;

  return showModalBottomSheet(
    context: context,
    isDismissible: !firstRun,
    enableDrag: !firstRun,
    backgroundColor: Colors.white,
    shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(30))),
    builder: (context) => SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(24, 24, 24, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(l.marketPickerTitle, style: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold)),
            const SizedBox(height: 8),
            Text(l.marketPickerSubtitle, style: const TextStyle(color: Colors.grey)),
            const SizedBox(height: 20),
            _option(context, Market.tr, '🇹🇷', l.marketTurkey, 'TL (₺)'),
            const SizedBox(height: 12),
            _option(context, Market.us, '🇺🇸', l.marketUnitedStates, r'US Dollar ($)'),
            if (hasLocalData) ...[
              const SizedBox(height: 16),
              Text(l.marketChangeWarning, style: const TextStyle(fontSize: 12, color: Colors.orange)),
            ],
          ],
        ),
      ),
    ),
  );
}

Widget _option(BuildContext context, Market market, String flag, String title, String subtitle) {
  final bool selected = MarketSettings.instance.market == market;
  return InkWell(
    borderRadius: BorderRadius.circular(18),
    onTap: () async {
      await MarketSettings.instance.setMarket(market);
      if (context.mounted) Navigator.pop(context);
    },
    child: Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: selected ? const Color(0xFFEEF1FF) : const Color(0xFFF8F9FE),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: selected ? const Color(0xFF4361EE) : Colors.transparent, width: 2),
      ),
      child: Row(
        children: [
          Text(flag, style: const TextStyle(fontSize: 28)),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
                Text(subtitle, style: const TextStyle(color: Colors.grey)),
              ],
            ),
          ),
          if (selected) const Icon(Icons.check_circle, color: Color(0xFF4361EE)),
        ],
      ),
    ),
  );
}
