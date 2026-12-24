import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import '../market.dart';
import 'statement.dart';
import 'table_reader.dart';

enum ReadStatus { ok, cancelled, locked, unreadable, noText, unknownBank }

/// PDF seçtiren ve telefonda okuyan iOS tarafıyla konuşur.
abstract final class StatementReader {
  static const MethodChannel _channel = MethodChannel('vultra/statement');

  /// Türk bankası ekstreleri okunduğu için yalnızca iOS ve Türkiye pazarında.
  static bool get isAvailable => defaultTargetPlatform == TargetPlatform.iOS && MarketSettings.instance.isTR;

  static Future<(ReadStatus, Statement?)> pick() => _call('pick');

  /// Şifreli PDF'i açar. Şifre saklanmaz; yanlışsa yine [ReadStatus.locked].
  static Future<(ReadStatus, Statement?)> unlock(String password) => _call('unlock', {'password': password});

  /// Şifre bekleyen belgeyi bellekten atar.
  static Future<void> discard() async {
    try {
      await _channel.invokeMethod<void>('discard');
    } catch (_) {}
  }

  static Future<(ReadStatus, Statement?)> _call(String method, [Map<String, Object?>? arguments]) async {
    try {
      final reply = await _channel.invokeMapMethod<String, Object?>(method, arguments);
      final status = ReadStatus.values.firstWhere((s) => s.name == reply?['status'], orElse: () => ReadStatus.unreadable);
      if (status != ReadStatus.ok) return (status, null);
      final payload = jsonDecode(reply!['json'] as String) as Map<String, dynamic>;
      if (payload.containsKey('tableRows')) {
        final parsed = readTable((payload['tableRows'] as List).cast<String>());
        if (parsed == null) return (ReadStatus.unknownBank, null);
        return (status, parsed);
      }
      return (status, Statement.fromJson(payload));
    } catch (_) {
      // PDF içeriği veya kullanıcı finans bilgisi loglara yazılmaz.
      return (ReadStatus.unreadable, null);
    }
  }
}
