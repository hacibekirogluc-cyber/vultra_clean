import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart' show visibleForTesting;
import 'package:hive_flutter/hive_flutter.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'finance.dart';
import 'notification_service.dart';

/// Finans verisi yalnızca bu cihazda tutulur. Aynı telefonda başka bir
/// hesapla girilince önceki hesabın verisi görünmemeli: canlı veri hangi
/// hesaba aitse ona ait arşive kaldırılır, yeni hesabın arşivi (varsa)
/// geri yüklenir. Böylece iki hesap aynı cihazda birbirini görmeden yaşar.
abstract final class AccountData {
  static const String _ownerKey = 'data_owner_uid';

  /// Hesaba ait Hive kutuları.
  static const List<String> boxes = ['incomes', 'investments', 'spending', 'settings', 'transactions'];

  /// Cihaza ait ayarlar: hesap değişince taşınmaz.
  static const Set<String> _deviceKeys = {
    _ownerKey,
    'market',
    'theme_mode',
    'onboarding_v2_seen',
    'news_1_2_seen',
    'update_notice_day',
    'quick_setup_card_hidden',
    'app_lock_enabled',
    'ads_first_seen_ms',
    'quick_expense_queue',
    'premium_active_cache',
  };

  static Future<void>? _running;

  /// Oturum açık hesabın verisinin ekranda olmasını sağlar. Ana ekran
  /// açılmadan önce çağrılır; aynı anda birden çok çağrı tek işe bağlanır.
  static Future<void> ensureForCurrentUser() {
    final String? uid = FirebaseAuth.instance.currentUser?.uid;
    if (uid == null) return Future.value();
    return _running ??= _ensureFor(uid).whenComplete(() => _running = null);
  }

  /// Testler için: [uid] hesabına geçişi Firebase olmadan çalıştırır.
  @visibleForTesting
  static Future<void> switchTo(String uid) => _ensureFor(uid);

  static Future<void> _ensureFor(String uid) async {
    final prefs = await SharedPreferences.getInstance();
    final String? owner = prefs.getString(_ownerKey);
    if (owner == uid) return;
    if (owner == null) {
      // Bu sürümden önceki veri: o an giriş yapmış hesaba aittir.
      await prefs.setString(_ownerKey, uid);
      return;
    }
    await _archive(owner, prefs);
    await _clearLive(prefs);
    await _restore(uid, prefs);
    await prefs.setString(_ownerKey, uid);
    await Finance.resetMonthlyIfNeeded();
    Finance.debtsRevision.value++;
    await NotificationService.syncPaymentReminders();
  }

  /// Hesap silinince: canlı veri ve bu hesabın sahipliği silinir. Diğer
  /// hesapların arşivine dokunulmaz.
  static Future<void> wipeCurrent() async {
    final prefs = await SharedPreferences.getInstance();
    await _clearLive(prefs);
    await prefs.remove(_ownerKey);
    await NotificationService.cancelAll();
    Finance.debtsRevision.value++;
  }

  /// Profil bilgileri: veriler sıfırlanınca korunur.
  static const Set<String> _profileKeys = {'user_name', 'user_email', 'profile_image_path'};

  /// "Finansal verileri sıfırla": gelir, varlık, harcama ve borçlar silinir;
  /// hesap, profil ve cihaz ayarları kalır.
  static Future<void> resetFinancialData() async {
    final prefs = await SharedPreferences.getInstance();
    await _clearLive(prefs, keep: _profileKeys);
    await NotificationService.syncPaymentReminders();
    Finance.debtsRevision.value++;
  }

  static String _tag(String uid) => sha1.convert(utf8.encode(uid)).toString().substring(0, 16);
  static String _boxArchive(String uid, String name) => 'arc_${_tag(uid)}_$name';
  static String _prefsArchive(String uid) => 'arc_${_tag(uid)}_prefs';

  static Future<void> _archive(String uid, SharedPreferences prefs) async {
    for (final name in boxes) {
      final live = await _open(name);
      final arc = await Hive.openBox(_boxArchive(uid, name));
      await arc.clear();
      await arc.putAll(live.toMap());
      await arc.close();
    }
    final arc = await Hive.openBox(_prefsArchive(uid));
    await arc.clear();
    for (final key in prefs.getKeys()) {
      if (_deviceKeys.contains(key)) continue;
      final Object? value = prefs.get(key);
      if (value != null) await arc.put(key, value);
    }
    await arc.close();
  }

  static Future<void> _clearLive(SharedPreferences prefs, {Set<String> keep = const {}}) async {
    for (final name in boxes) {
      await (await _open(name)).clear();
    }
    for (final key in prefs.getKeys().toList()) {
      if (!_deviceKeys.contains(key) && !keep.contains(key)) await prefs.remove(key);
    }
  }

  static Future<void> _restore(String uid, SharedPreferences prefs) async {
    for (final name in boxes) {
      final String arcName = _boxArchive(uid, name);
      if (!await Hive.boxExists(arcName)) continue;
      final arc = await Hive.openBox(arcName);
      await (await _open(name)).putAll(arc.toMap());
      await arc.deleteFromDisk();
    }
    final String prefsName = _prefsArchive(uid);
    if (!await Hive.boxExists(prefsName)) return;
    final arc = await Hive.openBox(prefsName);
    for (final MapEntry<dynamic, dynamic> e in arc.toMap().entries) {
      final String key = e.key as String;
      final Object? v = e.value;
      if (v is bool) {
        await prefs.setBool(key, v);
      } else if (v is int) {
        await prefs.setInt(key, v);
      } else if (v is double) {
        await prefs.setDouble(key, v);
      } else if (v is String) {
        await prefs.setString(key, v);
      } else if (v is List) {
        await prefs.setStringList(key, v.cast<String>());
      }
    }
    await arc.deleteFromDisk();
  }

  static Future<Box> _open(String name) async =>
      Hive.isBoxOpen(name) ? Hive.box(name) : await Hive.openBox(name);
}
