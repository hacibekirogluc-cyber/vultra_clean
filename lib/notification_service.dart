import 'dart:convert';
import 'dart:ui' show Locale, PlatformDispatcher;

import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_timezone/flutter_timezone.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:timezone/data/latest.dart' as tz;
import 'package:timezone/timezone.dart' as tz;

import 'l10n/app_localizations.dart';
import 'premium.dart';

/// Premium "ödeme günü hatırlatmaları".
///
/// Her kart ve kredi için, ödeme gününde saat 10:00'da (telefonun saat
/// diliminde) her ay tekrar eden bir bildirim kurulur. Kayıtlar değişince,
/// Premium durumu değişince ve açılışta [syncPaymentReminders] yeniden kurar.
/// İzin, açılışta değil, ilk kez hatırlatma kurulacağı zaman istenir.
class NotificationService {
  static final FlutterLocalNotificationsPlugin _plugin = FlutterLocalNotificationsPlugin();
  static bool _ready = false;

  static Future<void> init() async {
    tz.initializeTimeZones();
    try {
      final info = await FlutterTimezone.getLocalTimezone();
      tz.setLocalLocation(tz.getLocation(info.identifier));
    } catch (e) {
      debugPrint('Saat dilimi alınamadı, UTC kullanılacak: $e');
    }

    const settings = InitializationSettings(
      android: AndroidInitializationSettings('@mipmap/ic_launcher'),
      iOS: DarwinInitializationSettings(
        requestAlertPermission: false,
        requestBadgePermission: false,
        requestSoundPermission: false,
      ),
    );
    await _plugin.initialize(settings: settings);
    _ready = true;

    PremiumService.instance.addListener(syncPaymentReminders);
  }

  /// iOS bildirim izni; ilk çağrıda sistem sorusu çıkar, sonra sonucu döner.
  static Future<bool> _ensurePermission() async {
    final ios = _plugin.resolvePlatformSpecificImplementation<IOSFlutterLocalNotificationsPlugin>();
    if (ios == null) return true;
    return await ios.requestPermissions(alert: true, badge: false, sound: true) ?? false;
  }

  static bool _syncing = false;

  static Future<void> syncPaymentReminders() async {
    if (!_ready || _syncing) return;
    _syncing = true;
    try {
      await _plugin.cancelAll();
      if (!PremiumService.instance.isPremium) return;

      final prefs = await SharedPreferences.getInstance();
      final String? raw = prefs.getString('saved_debts');
      if (raw == null) return;
      final List<dynamic> debts = jsonDecode(raw);
      final due = debts.whereType<Map<String, dynamic>>().where((d) {
        final int day = (d['payDay'] ?? 0) as int;
        final int total = (d['totalMonths'] ?? 1) as int;
        final int paid = (d['paidMonths'] ?? 0) as int;
        final bool isCard = d['type'] == 'Kredi Kartı';
        // Biten krediler için hatırlatma kurma.
        return d['closedLoan'] != true && ((d['amount'] as num?) ?? 0) > 0 &&
            day >= 1 && day <= 31 && (isCard || paid < total);
      }).toList();
      if (due.isEmpty) return;
      if (!await _ensurePermission()) return;

      final l = lookupAppLocalizations(_deviceLocale());
      for (var i = 0; i < due.length; i++) {
        final String name = (due[i]['bankName'] ?? '').toString();
        final debt = due[i];
        final statement = debt['statement'];
        final exact = statement is Map ? DateTime.tryParse(statement['due'].toString()) : null;
        final day = debt['payDay'] as int;
        final scheduled = nextReminder(tz.TZDateTime.now(tz.local), day, debt['isPaidThisMonth'] == true, exact);
        await _plugin.zonedSchedule(
          id: i,
          title: l.reminderTitle,
          body: l.reminderBody(name),
          // Her ay olmayan 29-31. günler o aylarda atlanmasın diye 28'e çekilir.
          scheduledDate: scheduled,
          notificationDetails: const NotificationDetails(
            android: AndroidNotificationDetails(
              'vultra_debt_channel',
              'Payment reminders',
              importance: Importance.high,
              priority: Priority.high,
            ),
            iOS: DarwinNotificationDetails(presentAlert: true, presentSound: true),
          ),
          androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
          matchDateTimeComponents: day > 28 || debt['isPaidThisMonth'] == true || exact != null ? null : DateTimeComponents.dayOfMonthAndTime,
        );
      }
    } catch (e) {
      debugPrint('Hatırlatma kurulamadı: $e');
    } finally {
      _syncing = false;
    }
  }

  static Locale _deviceLocale() {
    final code = PlatformDispatcher.instance.locale.languageCode;
    return Locale(AppLocalizations.supportedLocales.any((s) => s.languageCode == code) ? code : 'en');
  }

  static tz.TZDateTime nextReminder(tz.TZDateTime now, int day, bool paid, DateTime? exact) {
    tz.TZDateTime at(int month) {
      final last = DateTime(now.year, month + 1, 0).day;
      return tz.TZDateTime(now.location, now.year, month, day.clamp(1, last), 10);
    }
    var date = at(now.month);
    if (paid || !date.isAfter(now)) date = at(now.month + 1);
    if (exact != null) {
      final specified = tz.TZDateTime(now.location, exact.year, exact.month, exact.day, 10);
      if (specified.isAfter(date)) return specified;
    }
    return date;
  }

  /// Çıkış yapınca tüm hatırlatmaları kaldırır.
  static Future<void> cancelAll() async {
    if (!_ready) return;
    await _plugin.cancelAll();
  }
}
