import 'dart:typed_data';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_flutter/hive_flutter.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:vultra_clean/finance.dart';
import 'package:vultra_clean/notification_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const channel = MethodChannel('dexterous.com/flutter/local_notifications');
  test('iOS izin, yeniden planlama, iptal ve oturum kapatma', () async {
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
    IOSFlutterLocalNotificationsPlugin.registerWith();
    final messenger = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    final pending = <int>{};
    bool permitted = true;
    messenger.setMockMethodCallHandler(channel, (call) async {
      switch (call.method) {
        case 'initialize':
          return true;
        case 'requestPermissions':
          return permitted;
        case 'checkPermissions':
          return {'isEnabled': permitted, 'isSoundEnabled': permitted,
            'isAlertEnabled': permitted, 'isBadgeEnabled': false,
            'isProvisionalEnabled': false, 'isCriticalEnabled': false};
        case 'pendingNotificationRequests':
          return [for (final id in pending) {'id': id, 'title': 'test', 'body': 'test'}];
        case 'zonedSchedule':
          pending.add(call.arguments['id'] as int);
          return null;
        case 'cancel':
          pending.remove(call.arguments);
          return null;
        case 'cancelAll':
          pending.clear();
          return null;
        default:
          throw StateError(call.method);
      }
    });
    addTearDown(() async {
      await NotificationService.cancelAll();
      messenger.setMockMethodCallHandler(channel, null);
      debugDefaultTargetPlatformOverride = null;
      await Hive.close();
    });
    SharedPreferences.setMockInitialValues({});
    for (final key in ['settings', 'incomes', 'spending']) {
      await Hive.openBox(key, bytes: Uint8List(0));
    }
    final box = Hive.box('incomes');
    final now = DateTime.now().toUtc();
    final salary = {'date': DateTime(now.year, now.month).toIso8601String(),
      'title': 'Income', 'amount': 3000, 'incomeDay': 31};
    await box.add(salary);
    await NotificationService.init();
    NotificationService.start();
    await NotificationService.syncPaymentReminders();
    expect(pending, hasLength(1));
    await NotificationService.syncPaymentReminders();
    expect(pending, hasLength(1));
    await box.putAt(0, {...salary, 'receivedMonths': Finance.receiptMonths(salary, now.year, now.month, true)});
    await NotificationService.syncPaymentReminders();
    expect(pending, isEmpty);
    await box.putAt(0, salary);
    await NotificationService.setEnabled(false);
    expect(pending, isEmpty);
    permitted = false;
    await NotificationService.setEnabled(true);
    expect(pending, isEmpty);
    permitted = true;
    await NotificationService.setEnabled(true);
    expect(pending, hasLength(1));
    await NotificationService.cancelAll();
    await NotificationService.syncPaymentReminders();
    expect(pending, isEmpty);
  });
}
