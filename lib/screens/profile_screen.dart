import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/cupertino.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:image_picker/image_picker.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../account_data.dart';
import '../apple_auth.dart';
import '../google_auth.dart';
import '../l10n/labels.dart';
import '../legal.dart';
import '../market.dart';
import '../notification_service.dart';
import '../premium.dart';
import '../ads.dart';
import 'premium_screen.dart';
import '../widgets/market_picker.dart';
import '../theme/app_theme.dart';
import '../theme/theme_settings.dart';
import '../app_lock.dart';
import 'onboarding_screen.dart';
import 'quick_setup_screen.dart';

class ProfileScreen extends StatefulWidget {
  const ProfileScreen({super.key});

  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen> {
  final user = FirebaseAuth.instance.currentUser;
  final TextEditingController _nameController = TextEditingController();
  final TextEditingController _emailController = TextEditingController();

  File? _image;
  String? _imagePath;

  @override
  void initState() {
    super.initState();
    _loadInitialData();
    MarketSettings.instance.addListener(_onMarketChanged);
  }

  @override
  void dispose() {
    MarketSettings.instance.removeListener(_onMarketChanged);
    _nameController.dispose();
    _emailController.dispose();
    super.dispose();
  }

  void _onMarketChanged() {
    if (mounted) setState(() {});
  }

  void _loadInitialData() async {
    final prefs = await SharedPreferences.getInstance();
    if (!mounted) return;
    setState(() {
      _nameController.text = user?.displayName ?? prefs.getString('user_name') ?? "";
      _emailController.text = user?.email ?? prefs.getString('user_email') ?? "";
      _imagePath = prefs.getString('profile_image_path');
      if (_imagePath != null) {
        _image = File(_imagePath!);
      }
    });
  }

  Future<void> _pickImage() async {
    final picker = ImagePicker();
    final XFile? pickedFile = await picker.pickImage(source: ImageSource.gallery, maxWidth: 500);

    if (pickedFile != null) {
      final prefs = await SharedPreferences.getInstance();
      setState(() {
        _image = File(pickedFile.path);
        _imagePath = pickedFile.path;
      });
      await prefs.setString('profile_image_path', pickedFile.path);
    }
  }

  Future<void> _updateProfile() async {
    final l = context.l10n;
    final messenger = ScaffoldMessenger.of(context);
    try {
      await user?.updateDisplayName(_nameController.text);
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString('user_name', _nameController.text);

      // firebase_auth 7: e-posta doğrudan değiştirilemez; yeni adrese doğrulama
      // bağlantısı gider, kullanıcı onaylayınca e-posta güncellenir.
      final bool emailChanged = _emailController.text != user?.email;
      if (emailChanged) {
        await user?.verifyBeforeUpdateEmail(_emailController.text);
      }

      messenger.showSnackBar(SnackBar(
        content: Text(emailChanged ? l.profileUpdatedVerifyEmail : l.profileUpdated),
      ));
    } catch (e) {
      messenger.showSnackBar(SnackBar(content: Text(l.errorWithCode(e.toString()))));
    }
  }

  Future<void> _launchURL(String urlString) async {
    final l = context.l10n;
    final messenger = ScaffoldMessenger.of(context);
    final Uri url = Uri.parse(urlString);
    if (!await launchUrl(url, mode: LaunchMode.externalApplication)) {
      messenger.showSnackBar(SnackBar(content: Text(l.linkOpenFailed)));
    }
  }

  /// Firebase, hesap silmeden önce yakın zamanda giriş ister. Girişin
  /// yapıldığı yönteme göre kullanıcıyı yeniden doğrular. Kullanıcı
  /// vazgeçerse `false` döner.
  Future<bool> _reauthenticate(User user) async {
    if (AppleAuth.isAppleUser(user)) {
      // App Store, silmeden önce Apple jetonlarının iptalini de ister.
      return AppleAuth.reauthenticateAndRevoke(user);
    }
    if (GoogleAuth.isGoogleUser(user)) {
      try {
        await user.reauthenticateWithCredential(await GoogleAuth.credential());
        return true;
      } on GoogleSignInException catch (e) {
        if (e.code == GoogleSignInExceptionCode.canceled) return false;
        rethrow;
      }
    }
    final String? email = user.email;
    if (email == null) return false;
    final String? password = await _askPassword();
    if (password == null || password.isEmpty) return false;
    await user.reauthenticateWithCredential(EmailAuthProvider.credential(email: email, password: password));
    return true;
  }

  Future<String?> _askPassword() {
    final l = context.l10n;
    final ctrl = TextEditingController();
    return showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(l.deleteAccountTitle),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(l.deleteAccountPasswordPrompt),
            const SizedBox(height: 12),
            TextField(
              controller: ctrl,
              obscureText: true,
              autofocus: true,
              decoration: InputDecoration(hintText: l.passwordHint),
              onSubmitted: (v) => Navigator.pop(ctx, v),
            ),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: Text(l.cancel)),
          TextButton(
            onPressed: () => Navigator.pop(ctx, ctrl.text),
            child: Text(l.deleteAccountConfirm, style: TextStyle(color: context.vc.danger)),
          ),
        ],
      ),
    ).whenComplete(ctrl.dispose);
  }

  void _showResetDataDialog() {
    final l = context.l10n;
    showDialog(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(l.resetDataTitle),
        content: Text(l.resetDataBody),
        actions: [
          TextButton(onPressed: () => Navigator.pop(dialogContext), child: Text(l.cancel)),
          TextButton(
            onPressed: () async {
              final messenger = ScaffoldMessenger.of(context);
              Navigator.pop(dialogContext);
              await AccountData.resetFinancialData();
              messenger.showSnackBar(SnackBar(content: Text(l.resetDataDone)));
            },
            child: Text(l.resetDataConfirm, style: TextStyle(color: context.vc.danger)),
          ),
        ],
      ),
    );
  }

  void _showDeleteAccountDialog() {
    final l = context.l10n;
    showDialog(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(l.deleteAccountTitle),
        content: Text(l.deleteAccountBody),
        actions: [
          TextButton(onPressed: () => Navigator.pop(dialogContext), child: Text(l.cancel)),
          TextButton(
            onPressed: () async {
              Navigator.pop(dialogContext);
              await _deleteAccount();
            },
            child: Text(l.deleteAccountConfirm, style: TextStyle(color: context.vc.danger)),
          ),
        ],
      ),
    );
  }

  Future<void> _deleteAccount() async {
    final l = context.l10n;
    final navigator = Navigator.of(context);
    final messenger = ScaffoldMessenger.of(context);
    final User? user = FirebaseAuth.instance.currentUser;
    if (user == null) return;
    try {
      // Apple girişlerinde jeton iptali her silmede zorunlu; diğerlerinde
      // önce doğrudan denenir, Firebase isterse yeniden doğrulanır.
      if (AppleAuth.isAppleUser(user) && !await _reauthenticate(user)) return;
      try {
        await user.delete();
      } on FirebaseAuthException catch (e) {
        if (e.code != 'requires-recent-login') rethrow;
        if (!await _reauthenticate(user)) return;
        await user.delete();
      }
      await AccountData.wipeCurrent();
      final prefs = await SharedPreferences.getInstance();
      for (final key in const ['user_name', 'user_email', 'profile_image_path']) {
        await prefs.remove(key);
      }
      navigator.pushNamedAndRemoveUntil('/login', (route) => false);
    } on FirebaseAuthException catch (e) {
      final String msg = switch (e.code) {
        'requires-recent-login' => l.deleteAccountReauth,
        'wrong-password' || 'invalid-credential' => l.deleteAccountWrongPassword,
        _ => l.errorWithCode(e.code),
      };
      messenger.showSnackBar(SnackBar(content: Text(msg)));
    } catch (e) {
      messenger.showSnackBar(SnackBar(content: Text(l.errorWithCode(e.toString()))));
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final c = context.vc;
    final MarketSettings market = MarketSettings.instance;

    return VPage(
          editorial: true,
      glowTail: 150,
      title: l.profileTitle,
      showBack: true,
      bottomPadding: 48,
      header: _buildHeader(),
      slivers: [
        VSliverBox(
          child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _buildSectionTitle(l.profileAccountInfo),
          _buildInputCard(),
          const SizedBox(height: 12),
          ElevatedButton(onPressed: _updateProfile, child: Text(l.save)),

          const SizedBox(height: 28),
          _buildSectionTitle(l.profilePreferences),
          _group([
            ListenableBuilder(
              listenable: PremiumService.instance,
              builder: (context, _) {
                final bool premium = PremiumService.instance.isPremium;
                return _buildModernItem(
                  "Vultra Premium",
                  VIcons.crown,
                  const Color(0xFF3478F6),
                  () => PremiumScreen.open(context),
                  trailingText: premium ? l.premiumActiveShort : l.premiumUpgrade,
                );
              },
            ),
            _buildModernItem(
              l.profileCurrency,
              VIcons.currencyCircleDollar,
              const Color(0xFF2E9E5B),
              () => showMarketPicker(context),
              trailingText: market.isTR ? '🇹🇷 TL' : '🇺🇸 USD',
            ),
            _themeRow(l, c),
            ValueListenableBuilder<bool?>(
              valueListenable: NotificationService.allowed,
              builder: (context, allowed, _) {
                final tr = context.dateLocale == 'tr';
                final blocked = allowed == false && NotificationService.enabled;
                return SwitchListTile(
                  secondary: const VTile(icon: VIconsLine.bell, color: Color(0xFF317952), size: 32),
                  title: Text(tr ? 'Akıllı bildirimler' : 'Smart alerts', style: VText.body(c, weight: FontWeight.w500)),
                  subtitle: Text(blocked
                      ? (tr ? 'Telefon ayarlarından bildirimlere izin ver.' : 'Allow notifications in device settings.')
                      : (tr ? 'Nakit açığı ve geciken gelirler' : 'Cash shortfalls and unconfirmed income'),
                    style: VText.caption(c)),
                  value: NotificationService.enabled,
                  onChanged: (value) async {
                    await NotificationService.setEnabled(value);
                    if (mounted) setState(() {});
                  },
                );
              },
            ),
            // iOS'ta uygulamaya özel dil, Ayarlar > Vultra > Dil'den seçilir.
            _buildModernItem(
              l.profileLanguage,
              VIcons.globe,
              const Color(0xFF8E8E93),
              () => _launchURL('app-settings:'),
              trailingText: l.languageCurrent,
            ),
          ]),

          const SizedBox(height: 28),
          _buildSectionTitle(l.profileSecurity),
          _group([
            ValueListenableBuilder<bool>(
              valueListenable: AppLockSettings.instance,
              builder: (context, enabled, _) => ListTile(
                leading: const VTile(icon: VIcons.scan, color: Color(0xFF2E9E5B), size: 32),
                title: Text(l.faceIdLock, style: VText.body(c, weight: FontWeight.w500)),
                subtitle: Text(l.faceIdLockBody, style: VText.caption(c)),
                trailing: Switch(
                  value: enabled,
                  onChanged: (v) async {
                    final messenger = ScaffoldMessenger.of(context);
                    final ok = await AppLockSettings.instance.setEnabled(v, l.lockReason);
                    if (!ok) messenger.showSnackBar(SnackBar(content: Text(l.faceIdFailed)));
                  },
                ),
              ),
            ),
            _buildModernItem(l.quickExpenseTitle, VIcons.handTap, const Color(0xFFF08A24), () => openQuickSetup(context),
                trailingText: l.free),
            _buildModernItem(l.newsTitle, VIcons.gift, const Color(0xFF3478F6), () => Onboarding.showNews(context)),
            _buildModernItem(l.profileTour, VIcons.sparkle, const Color(0xFF5856D6), () => Onboarding.show(context)),
          ]),

          const SizedBox(height: 28),
          _buildSectionTitle(l.profileLegal),
          _group([
            _buildModernItem(l.privacyPolicy, VIcons.fileText, const Color(0xFF8E8E93), () => _launchURL(LegalLinks.privacy)),
            _buildModernItem(l.termsOfUse, VIcons.shieldCheck, const Color(0xFF8E8E93), () => _launchURL(LegalLinks.terms)),
            // Google izin formunun gerektirdiği yerlerde reklam tercihini değiştirme yolu.
            if (AdsService.instance.privacyOptionsRequired)
              _buildModernItem(l.privacyChoices, VIcons.hand, const Color(0xFF8E8E93), AdsService.instance.showPrivacyOptions),
          ]),

          const SizedBox(height: 28),
          _group([
            _buildModernItem(l.signOut, VIcons.signOut, const Color(0xFF8E8E93), () async {
              final navigator = Navigator.of(context);
              await FirebaseAuth.instance.signOut();
              navigator.pushNamedAndRemoveUntil('/login', (route) => false);
            }),
            _buildModernItem(l.resetDataTitle, VIcons.arrowCounterClockwise, c.danger, _showResetDataDialog,
                titleColor: c.danger),
            _buildModernItem(l.deleteMyAccount, VIcons.userMinus, c.danger, _showDeleteAccountDialog,
                titleColor: c.danger),
          ]),
        ],
          ),
        ),
      ],
    );
  }

  /// Görünüm: telefona göre, açık ya da koyu.
  Widget _themeRow(AppLocalizations l, VColors c) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(children: [
            const VIconBox(VIcons.sun, color: Color(0xFF5A6270), size: 32),
            const SizedBox(width: 16),
            Text(l.themeTitle, style: VText.body(c, weight: FontWeight.w500)),
          ]),
          const SizedBox(height: 12),
          ValueListenableBuilder<ThemeMode>(
            valueListenable: ThemeSettings.instance,
            builder: (context, mode, _) => VSegmented<ThemeMode>(
              values: const [ThemeMode.system, ThemeMode.light, ThemeMode.dark],
              labels: [l.themeSystem, l.themeLight, l.themeDark],
              selected: mode,
              onChanged: ThemeSettings.instance.set,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildHeader() {
    final c = context.vc;
    final String name = _nameController.text.isNotEmpty ? _nameController.text : context.l10n.defaultUserName;
    return Column(
      children: [
        Stack(
          children: [
            CircleAvatar(
              radius: 46,
              backgroundColor: c.surfaceAlt,
              backgroundImage: _image != null ? FileImage(_image!) : null,
              child: _image == null ? Icon(VIcons.user, size: 40, color: c.textSubtle) : null,
            ),
            Positioned(
              bottom: 0, right: 0,
              child: GestureDetector(
                onTap: _pickImage,
                child: Container(
                  padding: const EdgeInsets.all(7),
                  decoration: BoxDecoration(color: c.surface, shape: BoxShape.circle, border: Border.all(color: c.border), boxShadow: c.shadow),
                  child: Icon(VIcons.camera, size: 16, color: c.text),
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        Text(name, style: VText.title(c)),
        if (_emailController.text.isNotEmpty) ...[
          const SizedBox(height: 2),
          Text(_emailController.text, style: TextStyle(fontSize: 14, color: c.textMuted)),
        ],
      ],
    );
  }

  Widget _buildSectionTitle(String title) {
    return Padding(
      padding: const EdgeInsets.only(left: 4, bottom: 8),
      child: Text(title, style: VText.overline(context.vc)),
    );
  }

  /// Satırları ince çizgilerle ayrılmış tek kartta toplar.
  Widget _group(List<Widget> rows) {
    final c = context.vc;
    return VCard(
      padding: EdgeInsets.zero,
      child: Column(
        children: [
          for (int i = 0; i < rows.length; i++) ...[
            if (i > 0) Divider(height: 1, indent: 56, color: c.border),
            rows[i],
          ],
        ],
      ),
    );
  }

  Widget _buildInputCard() {
    final l = context.l10n;
    final c = context.vc;
    const noBorder = InputDecoration(
      border: InputBorder.none, enabledBorder: InputBorder.none, focusedBorder: InputBorder.none, filled: false,
    );
    return VCard(
      padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 4),
      child: Column(
        children: [
          TextField(
            controller: _nameController,
            decoration: noBorder.copyWith(labelText: l.nameLabel, prefixIcon: const Icon(VIconsLine.user, size: 20)),
          ),
          Divider(height: 1, indent: 48, color: c.border),
          TextField(
            controller: _emailController,
            keyboardType: TextInputType.emailAddress,
            decoration: noBorder.copyWith(labelText: l.emailHint, prefixIcon: const Icon(VIconsLine.envelope, size: 20)),
          ),
        ],
      ),
    );
  }

  Widget _buildModernItem(String title, IconData icon, Color color, VoidCallback onTap, {String? trailingText, Color? titleColor}) {
    final c = context.vc;
    return ListTile(
      onTap: onTap,
      leading: VIconBox(icon, color: color, size: 32),
      title: Text(title, style: VText.body(c, color: titleColor, weight: FontWeight.w500)),
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (trailingText != null) Text(trailingText, style: VText.label(c, color: c.textSubtle)),
          const SizedBox(width: 4),
          Icon(VIcons.caretRight, size: 14, color: c.textSubtle),
        ],
      ),
    );
  }
}
