import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';

import '../l10n/labels.dart';
import '../premium.dart';
import '../screens/premium_screen.dart';
import '../theme/app_theme.dart';

/// Ücretsiz sürüm sınırları. Deneme ya da abonelik bitince kullanıcı buraya
/// döner; mevcut verisi silinmez, yalnızca yeni ekleme / eski dönem kapanır.
class FreeLimits {
  /// Ücretsiz sürümde en fazla kart + kredi + ek hesap sayısı.
  static const int maxAccounts = 2;

  static bool get isPremium => PremiumService.instance.isPremium;

  static bool canAddAccount(int currentCount) => isPremium || currentCount < maxAccounts;

  /// Ücretsiz sürümde analiz yalnızca içinde bulunulan ay için.
  static bool canViewMonth(DateTime date) {
    if (isPremium) return true;
    final now = DateTime.now();
    return date.year == now.year && date.month == now.month;
  }
}

/// Premium gerektiren bir işlemde gösterilen kısa açıklama penceresi.
Future<void> showPremiumGate(BuildContext context, String message) {
  final l = context.l10n;
  final c = context.vc;
  return showModalBottomSheet(
    context: context,
    builder: (sheetContext) => SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(24, 12, 24, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const VSheetHandle(),
            Container(
              width: 52,
              height: 52,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(VRadius.card),
                color: c.heroGradient == null ? c.accentSoft : null,
                gradient: c.heroGradient != null ? LinearGradient(colors: c.heroGradient!, begin: Alignment.topLeft, end: Alignment.bottomRight) : null,
                border: c.isDark ? Border.all(color: c.accent.withValues(alpha: 0.4)) : null,
              ),
              child: Icon(CupertinoIcons.star_fill, color: c.isDark ? c.accent : Colors.white, size: 24),
            ),
            const SizedBox(height: 16),
            Text(l.premiumFeatureTitle, style: VText.title(c)),
            const SizedBox(height: 8),
            Text(message, textAlign: TextAlign.center, style: VText.body(c, color: c.textMuted)),
            const SizedBox(height: 24),
            SizedBox(
              width: double.infinity,
              child: ElevatedButton(
                onPressed: () {
                  Navigator.pop(sheetContext);
                  PremiumScreen.open(context);
                },
                child: Text(l.goPremium),
              ),
            ),
            TextButton(
              onPressed: () => Navigator.pop(sheetContext),
              child: Text(l.notNow, style: TextStyle(color: c.textMuted)),
            ),
          ],
        ),
      ),
    ),
  );
}
