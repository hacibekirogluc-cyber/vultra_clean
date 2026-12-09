import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/cupertino.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:hive_flutter/hive_flutter.dart';
import 'package:image_picker/image_picker.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../apple_auth.dart';
import '../l10n/labels.dart';
import '../legal.dart';
import '../market.dart';
import '../premium.dart';
import '../ads.dart';
import 'premium_screen.dart';
import '../notification_service.dart';
import '../widgets/market_picker.dart';
import '../theme/app_theme.dart';
import '../app_lock.dart';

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

  /// Hesap silinince cihazdaki tüm finans verisi de silinir; ekranda
  /// "verilerim silinecek" denildiği için yalnızca Firebase hesabı yetmez.
  Future<void> _wipeLocalData() async {
    for (final name in const ['incomes', 'investments', 'spending', 'settings', 'transactions']) {
      if (Hive.isBoxOpen(name)) await Hive.box(name).clear();
    }
    final prefs = await SharedPreferences.getInstance();
    await prefs.clear();
    await NotificationService.cancelAll();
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
              final navigator = Navigator.of(context);
              final messenger = ScaffoldMessenger.of(context);
              final current = FirebaseAuth.instance.currentUser;
              try {
                // Apple ile girenlerde App Store, silmeden önce Apple jetonlarının
                // iptal edilmesini ister; bu adım oturumu da tazeler.
                if (AppleAuth.isAppleUser(current)) {
                  final bool ok = await AppleAuth.reauthenticateAndRevoke(current!);
                  if (!ok) {
                    if (dialogContext.mounted) Navigator.pop(dialogContext);
                    return; // kullanıcı Apple onayını iptal etti
                  }
                }
                await current?.delete();
                await _wipeLocalData();
                navigator.pushNamedAndRemoveUntil('/login', (route) => false);
              } on FirebaseAuthException catch (e) {
                if (dialogContext.mounted) Navigator.pop(dialogContext);
                messenger.showSnackBar(SnackBar(
                  content: Text(e.code == 'requires-recent-login' ? l.deleteAccountReauth : l.errorWithCode(e.code)),
                ));
              } catch (e) {
                if (dialogContext.mounted) Navigator.pop(dialogContext);
                messenger.showSnackBar(SnackBar(content: Text(l.errorWithCode(e.toString()))));
              }
            },
            child: Text(l.deleteAccountConfirm, style: TextStyle(color: context.vc.danger)),
          ),
        ],
      ),
    );
  }

  /// Eylem Düğmesi / Siri / Arkaya Dokun ile hızlı harcama kurulumu.
  void _showQuickExpenseHelp() {
    final l = context.l10n;
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      builder: (sheetContext) {
        final c = sheetContext.vc;
        Widget step(int n, String text) => Padding(
              padding: const EdgeInsets.only(bottom: 14),
              child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Container(
                  width: 26,
                  height: 26,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(color: c.accentSoft, shape: BoxShape.circle),
                  child: Text('$n', style: VText.label(c, color: c.accent)),
                ),
                const SizedBox(width: 12),
                Expanded(child: Text(text, style: VText.body(c))),
              ]),
            );
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 20),
            child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
              const VSheetHandle(),
              const VTile(icon: VIcons.handTap, colors: [Color(0xFFFCD34D), Color(0xFFD97706)], size: 48),
              const SizedBox(height: 14),
              Text(l.quickExpenseTitle, style: VText.title(c)),
              const SizedBox(height: 6),
              Text(l.quickExpenseBody, style: VText.body(c, color: c.textMuted)),
              const SizedBox(height: 20),
              Text(l.quickExpenseActionButton.toUpperCase(), style: VText.overline(c)),
              const SizedBox(height: 10),
              step(1, l.quickExpenseStep1),
              step(2, l.quickExpenseStep2),
              step(3, l.quickExpenseStep3),
              const SizedBox(height: 4),
              Text(l.quickExpenseOther, style: VText.caption(c)),
            ]),
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final c = context.vc;
    final MarketSettings market = MarketSettings.instance;

    return VPage(
      title: l.profileTitle,
      showBack: true,
      heroHeight: 360,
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
                  c.accent,
                  () => PremiumScreen.open(context),
                  trailingText: premium ? l.premiumActiveShort : l.premiumUpgrade,
                );
              },
            ),
            _buildModernItem(
              l.profileCurrency,
              VIcons.currencyCircleDollar,
              c.success,
              () => showMarketPicker(context),
              trailingText: market.isTR ? '🇹🇷 TL' : '🇺🇸 USD',
            ),
            // iOS'ta uygulamaya özel dil, Ayarlar > Vultra > Dil'den seçilir.
            _buildModernItem(
              l.profileLanguage,
              VIcons.globe,
              c.textMuted,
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
                leading: const VTile(icon: VIcons.scan, colors: [Color(0xFF6EE7B7), Color(0xFF047857)], size: 32),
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
            _buildModernItem(l.quickExpenseTitle, VIcons.handTap, const Color(0xFFF59E0B), _showQuickExpenseHelp,
                trailingText: l.free),
          ]),

          const SizedBox(height: 28),
          _buildSectionTitle(l.profileLegal),
          _group([
            _buildModernItem(l.privacyPolicy, VIcons.fileText, c.textMuted, () => _launchURL(LegalLinks.privacy)),
            _buildModernItem(l.termsOfUse, VIcons.shieldCheck, c.textMuted, () => _launchURL(LegalLinks.terms)),
            // Google izin formunun gerektirdiği yerlerde reklam tercihini değiştirme yolu.
            if (AdsService.instance.privacyOptionsRequired)
              _buildModernItem(l.privacyChoices, VIcons.hand, c.textMuted, AdsService.instance.showPrivacyOptions),
          ]),

          const SizedBox(height: 28),
          _group([
            _buildModernItem(l.signOut, VIcons.signOut, c.textMuted, () async {
              final navigator = Navigator.of(context);
              await FirebaseAuth.instance.signOut();
              navigator.pushNamedAndRemoveUntil('/login', (route) => false);
            }),
            _buildModernItem(l.deleteMyAccount, VIcons.userMinus, c.danger, _showDeleteAccountDialog,
                titleColor: c.danger),
          ]),
        ],
          ),
        ),
      ],
    );
  }

  Widget _buildHeader() {
    final c = context.vc;
    final String name = _nameController.text.isNotEmpty ? _nameController.text : context.l10n.defaultUserName;
    return Column(
      children: [
        Stack(
          children: [
            Container(
              padding: const EdgeInsets.all(3),
              decoration: const BoxDecoration(
                shape: BoxShape.circle,
                gradient: LinearGradient(colors: [Color(0xFF8FA5FF), Color(0xFF3550D8)]),
              ),
              child: CircleAvatar(
                radius: 44,
                backgroundColor: c.surfaceAlt,
                backgroundImage: _image != null ? FileImage(_image!) : null,
                child: _image == null ? Icon(VIcons.user, size: 40, color: c.textSubtle) : null,
              ),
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
        Text(name, style: VText.title(c).copyWith(color: Colors.white)),
        if (_emailController.text.isNotEmpty) ...[
          const SizedBox(height: 2),
          Text(_emailController.text, style: const TextStyle(fontSize: 13, color: Color(0xB3FFFFFF))),
        ],
      ],
    );
  }

  Widget _buildSectionTitle(String title) {
    return Padding(
      padding: const EdgeInsets.only(left: 4, bottom: 8),
      child: Text(title.toUpperCase(), style: VText.overline(context.vc)),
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
