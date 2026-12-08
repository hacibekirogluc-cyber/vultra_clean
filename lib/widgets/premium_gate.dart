import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';

import '../l10n/labels.dart';
import '../premium.dart';
import '../screens/premium_screen.dart';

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
  return showModalBottomSheet(
    context: context,
    backgroundColor: Colors.white,
    shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(30))),
    builder: (sheetContext) => SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(24, 28, 24, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              padding: const EdgeInsets.all(14),
              decoration: const BoxDecoration(
                shape: BoxShape.circle,
                gradient: LinearGradient(colors: [Color(0xFFFFC857), Color(0xFFFF8A3D)]),
              ),
              child: const Icon(CupertinoIcons.star_fill, color: Colors.white, size: 28),
            ),
            const SizedBox(height: 16),
            Text(l.premiumFeatureTitle, style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800)),
            const SizedBox(height: 10),
            Text(message, textAlign: TextAlign.center, style: const TextStyle(color: Colors.black54, fontSize: 15, height: 1.4)),
            const SizedBox(height: 24),
            SizedBox(
              width: double.infinity,
              height: 54,
              child: ElevatedButton(
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFF4361EE),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                ),
                onPressed: () {
                  Navigator.pop(sheetContext);
                  PremiumScreen.open(context);
                },
                child: Text(l.goPremium, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 16)),
              ),
            ),
            TextButton(
              onPressed: () => Navigator.pop(sheetContext),
              child: Text(l.notNow, style: const TextStyle(color: Colors.grey)),
            ),
          ],
        ),
      ),
    ),
  );
}
