import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';

import 'l10n/labels.dart';
import 'market.dart';
import 'theme/app_theme.dart';

/// App Store'da yeni sürüm varsa açılışta haber verir (günde en fazla bir kez).
abstract final class UpdateNotice {
  /// pubspec.yaml ile aynı olmalı; test/update_notice_test.dart denetler.
  static const String appVersion = '1.2.0';

  static const String _appId = '6759369785';
  static const String _dayKey = 'update_notice_day';

  /// "1.10.0", "1.9.2"den yenidir.
  static bool isNewer(String store, String current) {
    List<int> parts(String v) => v.split('.').map((p) => int.tryParse(p) ?? 0).toList();
    final a = parts(store), b = parts(current);
    for (int i = 0; i < 3; i++) {
      final int x = i < a.length ? a[i] : 0, y = i < b.length ? b[i] : 0;
      if (x != y) return x > y;
    }
    return false;
  }

  static Future<String?> _storeVersion() async {
    try {
      final country = MarketSettings.instance.isTR ? 'tr' : 'us';
      final res = await http.get(Uri.parse('https://itunes.apple.com/lookup?id=$_appId&country=$country')).timeout(const Duration(seconds: 6));
      if (res.statusCode != 200) return null;
      final results = (jsonDecode(res.body) as Map)['results'] as List;
      return results.isEmpty ? null : (results.first as Map)['version'] as String?;
    } catch (_) {
      return null; // internet yoksa sessizce geç
    }
  }

  static Future<void> check(BuildContext context) async {
    if (!Platform.isIOS) return;
    final prefs = await SharedPreferences.getInstance();
    final String today = DateTime.now().toIso8601String().substring(0, 10);
    if (prefs.getString(_dayKey) == today) return;
    final String? version = await _storeVersion();
    if (version == null || !isNewer(version, appVersion) || !context.mounted) return;
    // Kullanıcı o sırada başka bir sayfa açtıysa araya girme.
    if (ModalRoute.of(context)?.isCurrent == false) return;
    await prefs.setString(_dayKey, today);
    if (!context.mounted) return;
    await showModalBottomSheet<void>(context: context, builder: (_) => const _UpdateSheet());
  }
}

class _UpdateSheet extends StatelessWidget {
  const _UpdateSheet();

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final c = context.vc;
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(24, 12, 24, 8),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const VSheetHandle(),
            Icon(VIcons.arrowCircleDown, size: 48, color: c.accent),
            const SizedBox(height: 14),
            Text(l.updateTitle, textAlign: TextAlign.center, style: VText.title(c)),
            const SizedBox(height: 8),
            Text(l.updateBody, textAlign: TextAlign.center, style: VText.body(c, color: c.textMuted)),
            const SizedBox(height: 22),
            ElevatedButton(
              onPressed: () {
                Navigator.pop(context);
                launchUrl(Uri.parse('https://apps.apple.com/app/id${UpdateNotice._appId}'), mode: LaunchMode.externalApplication);
              },
              child: Text(l.updateAction),
            ),
            TextButton(onPressed: () => Navigator.pop(context), child: Text(l.obLater)),
          ],
        ),
      ),
    );
  }
}
