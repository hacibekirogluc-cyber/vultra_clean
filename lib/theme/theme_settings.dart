import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Görünüm seçimi: telefona göre (varsayılan), açık ya da koyu.
/// Cihaza aittir; hesap değişince taşınmaz (lib/account_data.dart).
class ThemeSettings extends ValueNotifier<ThemeMode> {
  ThemeSettings._() : super(ThemeMode.system);

  static final ThemeSettings instance = ThemeSettings._();
  static const String key = 'theme_mode';

  Future<void> load() async {
    final prefs = await SharedPreferences.getInstance();
    value = switch (prefs.getString(key)) {
      'light' => ThemeMode.light,
      'dark' => ThemeMode.dark,
      _ => ThemeMode.system,
    };
  }

  Future<void> set(ThemeMode mode) async {
    value = mode;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(key, mode.name);
  }
}
