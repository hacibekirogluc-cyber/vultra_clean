import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:hive_flutter/hive_flutter.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Eylem Düğmesi / Siri / Kestirmeler ile eklenen harcamalar.
///
/// iOS tarafındaki "Harcama ekle" kestirmesi (ios/Runner/QuickExpenseIntent.swift)
/// uygulamayı açmadan çalışır ve harcamayı UserDefaults'taki bir kuyruğa yazar
/// (`flutter.` önekiyle; shared_preferences aynı yeri okur). Uygulama açılınca
/// ya da öne gelince kuyruk buradan harcama kutusuna aktarılır.
abstract final class QuickExpenseInbox {
  static const String _key = 'quick_expense_queue';

  /// Kuyruktakileri harcamalara ekler; eklenen kayıt sayısını döner.
  static Future<int> importPending() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.reload(); // kestirme uygulama dışında yazdı
      final String? raw = prefs.getString(_key);
      if (raw == null || raw.isEmpty) return 0;
      await prefs.remove(_key);

      final List items = jsonDecode(raw) as List;
      if (!Hive.isBoxOpen('spending')) return 0;
      final box = Hive.box('spending');
      int added = 0;
      for (final e in items) {
        if (e is! Map) continue;
        final double amount = (e['amount'] as num?)?.toDouble() ?? 0;
        if (amount <= 0) continue;
        await box.add({
          'category': (e['category'] ?? 'Diğer').toString(),
          'note': (e['note'] ?? '').toString(),
          'amount': amount,
          'date': (e['date'] ?? DateTime.now().toIso8601String()).toString(),
          'source': 'shortcut',
        });
        added++;
      }
      return added;
    } catch (e) {
      debugPrint('Hızlı harcama kuyruğu okunamadı: $e');
      return 0;
    }
  }
}
