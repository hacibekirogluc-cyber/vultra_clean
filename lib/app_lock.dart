import 'package:flutter/material.dart';
import 'package:local_auth/local_auth.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'l10n/labels.dart';
import 'theme/app_theme.dart';

/// Face ID / Touch ID / cihaz şifresi ile uygulama kilidi.
class AppLockSettings extends ValueNotifier<bool> {
  AppLockSettings._() : super(false);
  static final AppLockSettings instance = AppLockSettings._();

  static const String _key = 'app_lock_enabled';
  final LocalAuthentication _auth = LocalAuthentication();

  Future<void> load() async {
    final prefs = await SharedPreferences.getInstance();
    value = prefs.getBool(_key) ?? false;
  }

  Future<bool> get isSupported async {
    try {
      return await _auth.isDeviceSupported();
    } catch (_) {
      return false;
    }
  }

  /// Kilidi açmayı dener. Biyometri yoksa cihaz şifresine düşer.
  Future<bool> authenticate(String reason) async {
    try {
      return await _auth.authenticate(localizedReason: reason, persistAcrossBackgrounding: true);
    } catch (e) {
      debugPrint('Kilit doğrulaması başarısız: $e');
      return false;
    }
  }

  /// Açarken bir kez doğrulatır ki kullanıcı kendini dışarıda bırakmasın.
  Future<bool> setEnabled(bool enabled, String reason) async {
    if (enabled && !await authenticate(reason)) return false;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_key, enabled);
    value = enabled;
    return true;
  }
}

/// Uygulamanın üstüne kilit ekranı koyar: açılışta ve 30 sn'den uzun
/// arka planda kalındıysa geri gelişte.
class AppLockGate extends StatefulWidget {
  const AppLockGate({super.key, required this.child});

  final Widget child;

  @override
  State<AppLockGate> createState() => _AppLockGateState();
}

class _AppLockGateState extends State<AppLockGate> with WidgetsBindingObserver {
  static const Duration _grace = Duration(seconds: 30);

  bool _locked = AppLockSettings.instance.value;
  bool _authInProgress = false;
  DateTime? _backgroundedAt;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    if (_locked) WidgetsBinding.instance.addPostFrameCallback((_) => _unlock());
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (!AppLockSettings.instance.value) return;
    // Face ID penceresi uygulamayı "inactive" yapar; yalnızca gerçek arka planı say.
    if (state == AppLifecycleState.paused && !_authInProgress) {
      _backgroundedAt = DateTime.now();
    } else if (state == AppLifecycleState.resumed && _backgroundedAt != null) {
      final away = DateTime.now().difference(_backgroundedAt!);
      _backgroundedAt = null;
      if (away > _grace) {
        setState(() => _locked = true);
        _unlock();
      }
    }
  }

  Future<void> _unlock() async {
    if (_authInProgress || !mounted) return;
    _authInProgress = true;
    final ok = await AppLockSettings.instance.authenticate(context.l10n.lockReason);
    _authInProgress = false;
    if (ok && mounted) setState(() => _locked = false);
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final c = context.vc;
    return Stack(
      children: [
        widget.child,
        if (_locked)
          Positioned.fill(
            child: Material(
              color: c.bg,
              child: Stack(
                children: [
                  const Positioned.fill(child: VHeroBackground()),
                  SafeArea(
                    child: Padding(
                      padding: const EdgeInsets.all(28),
                      child: Column(
                        children: [
                          const Spacer(flex: 3),
                          const VTile(icon: VIcons.lock, colors: [Color(0xFF7A95FF), Color(0xFF3550D8)], size: 72),
                          const SizedBox(height: 20),
                          Text(l.lockTitle, style: VText.title(c, size: 24).copyWith(color: Colors.white)),
                          const SizedBox(height: 8),
                          Text(l.lockBody, textAlign: TextAlign.center, style: VText.body(c, color: c.textMuted)),
                          const Spacer(flex: 4),
                          SizedBox(
                            width: double.infinity,
                            child: ElevatedButton.icon(
                              onPressed: _unlock,
                              icon: const Icon(VIcons.scan, size: 20),
                              label: Text(l.lockUnlock),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
      ],
    );
  }
}
