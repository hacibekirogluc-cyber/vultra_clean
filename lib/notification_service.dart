import 'dart:async';
import 'dart:ui' show PlatformDispatcher;

import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_timezone/flutter_timezone.dart';
import 'package:hive_flutter/hive_flutter.dart';
import 'package:timezone/data/latest.dart' as tz;
import 'package:timezone/timezone.dart' as tz;

import 'alert_plan.dart';
import 'debt.dart';
import 'finance.dart';
import 'market.dart';
import 'premium.dart';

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
      android: AndroidInitializationSettings('@mipmap/launcher_icon'),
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

  static const _key = 'smartAlerts';
  static final allowed = ValueNotifier<bool?>(null);
  static bool get enabled => Hive.box('settings').get(_key, defaultValue: true) == true;
  static bool _active = false;
  static int _revision = 0;
  static Future<void> _tail = Future.value();
  static final _subscriptions = <StreamSubscription<BoxEvent>>[];
  static Timer? _timer;
  static bool _asked = false;

  static void start() {
    if (!_ready || _active) return;
    _active = true;
    for (final name in ['incomes', 'spending', 'settings']) {
      _subscriptions.add(Hive.box(name).watch().listen((_) => _changed()));
    }
    MarketSettings.instance.addListener(_changed);
    syncPaymentReminders();
  }

  static void _changed() {
    _timer?.cancel();
    _timer = Timer(const Duration(milliseconds: 250), syncPaymentReminders);
  }

  static Future<void> setEnabled(bool value) async {
    if (value) _asked = false;
    await Hive.box('settings').put(_key, value);
    await syncPaymentReminders(request: value);
  }

  static Future<bool> _permission() async {
    final ios = _plugin.resolvePlatformSpecificImplementation<IOSFlutterLocalNotificationsPlugin>();
    final android = _plugin.resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>();
    final ask = !_asked;
    _asked = true;
    if (ios != null) {
      if (ask) return await ios.requestPermissions(alert: true, badge: false, sound: true) ?? false;
      return (await ios.checkPermissions())?.isEnabled ?? false;
    }
    if (android != null) {
      if (ask) return await android.requestNotificationsPermission() ?? false;
      return await android.areNotificationsEnabled() ?? false;
    }
    return false;
  }

  // Serialize native operations. Changes during a permission prompt or schedule
  // pass invalidate that pass and the newest state always runs last.
  static Future<void> syncPaymentReminders({bool request = false}) {
    if (!_ready || !_active) return Future.value();
    final version = ++_revision;
    _tail = _tail.then((_) async {
      if (!_active || version != _revision) return;
      try {
        final now = tz.TZDateTime.now(tz.local);
        final today = DateTime(now.year, now.month, now.day);
        final debts = await DebtStore.load(includeClosed: true);
        final incomes = Hive.box('incomes');
        final received = Finance.incomeStatus(incomes, today.year, today.month).received;
        final spent = Finance.monthSpendingSplit(Hive.box('spending'), today.year, today.month).cash;
        final paid = debts.fold<double>(0, (sum, d) => sum + (d.paidAmount ??
            (d.isPaidThisMonth ? Finance.monthlyOutflow(d.toJson(), today) : 0.0)));
        final plan = planAlerts(now: now, debts: debts.where((d) => !d.closedLoan).toList(),
          incomes: incomes, cash: Finance.cents(Finance.opening(today) + received - spent - paid),
          smart: enabled, premium: PremiumService.instance.isPremium);
        if (version != _revision) return;
        if (plan.isNotEmpty || request) allowed.value = await _permission();
        if (version != _revision) return;
        final ids = {if (allowed.value == true) for (final item in plan) item.id};
        for (final old in await _plugin.pendingNotificationRequests()) {
          if (version != _revision) return;
          // Migrate the old zero-based reminders and keep unrelated requests.
          if (!ids.contains(old.id) && (old.id < 10000 ||
              (old.id >= 100000000 && old.id < 400000000))) {
            await _plugin.cancel(id: old.id);
          }
        }
        if (allowed.value != true) return;
        final tr = PlatformDispatcher.instance.locale.languageCode == 'tr';
        for (final item in plan) {
          if (version != _revision) return;
          if (!item.at.isAfter(tz.TZDateTime.now(tz.local))) continue;
          final (title, body) = item.copy(tr);
          try {
            await _plugin.zonedSchedule(
              id: item.id, title: title, body: body, scheduledDate: item.at,
              notificationDetails: const NotificationDetails(
                android: AndroidNotificationDetails('vultra_debt_channel', 'Vultra',
                  importance: Importance.high, priority: Priority.high),
                iOS: DarwinNotificationDetails(presentAlert: true, presentSound: true),
              ),
              androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
              matchDateTimeComponents: item.monthly ? DateTimeComponents.dayOfMonthAndTime : null,
            );
          } catch (e) {
            debugPrint('Notification scheduling failed: ${e.runtimeType}');
          }
        }
      } catch (e) {
        debugPrint('Reminder refresh failed: ${e.runtimeType}');
      }
    });
    return _tail;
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
    _active = false;
    _revision++;
    _timer?.cancel();
    MarketSettings.instance.removeListener(_changed);
    for (final sub in _subscriptions) {
      unawaited(sub.cancel());
    }
    _subscriptions.clear();
    allowed.value = null;
    _tail = _tail.then((_) async {
      try {
        await _plugin.cancelAll();
      } catch (e) {
        debugPrint('Reminder cancellation failed: ${e.runtimeType}');
      }
    });
    await _tail;
  }
}
