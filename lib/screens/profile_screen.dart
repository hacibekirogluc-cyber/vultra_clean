import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/cupertino.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:hive_flutter/hive_flutter.dart';
import 'package:image_picker/image_picker.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../apple_auth.dart';
import '../l10n/labels.dart';
import '../legal.dart';
import '../market.dart';
import '../premium.dart';
import 'premium_screen.dart';
import '../notification_service.dart';
import '../widgets/market_picker.dart';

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
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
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
            child: Text(l.deleteAccountConfirm, style: const TextStyle(color: Colors.red)),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    const Color primaryBlue = Color(0xFF4361EE);
    final MarketSettings market = MarketSettings.instance;

    return Scaffold(
      backgroundColor: const Color(0xFFF8F9FE),
      body: CustomScrollView(
        slivers: [
          _buildSliverAppBar(primaryBlue),
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _buildSectionTitle(l.profileAccountInfo),
                  _buildInputCard(),

                  const SizedBox(height: 25),
                  _buildSaveButton(primaryBlue),

                  const SizedBox(height: 40),
                  _buildSectionTitle(l.profilePreferences),
                  ListenableBuilder(
                    listenable: PremiumService.instance,
                    builder: (context, _) {
                      final bool premium = PremiumService.instance.isPremium;
                      return _buildModernItem(
                        "Vultra Premium",
                        CupertinoIcons.star_fill,
                        Colors.orange,
                        () => PremiumScreen.open(context),
                        trailingText: premium ? l.premiumActiveShort : l.premiumUpgrade,
                      );
                    },
                  ),
                  _buildModernItem(
                    l.profileCurrency,
                    CupertinoIcons.money_dollar_circle,
                    Colors.green,
                    () => showMarketPicker(context),
                    trailingText: market.isTR ? '🇹🇷 TL' : '🇺🇸 USD',
                  ),

                  const SizedBox(height: 30),
                  _buildSectionTitle(l.profileLegal),
                  _buildModernItem(l.privacyPolicy, CupertinoIcons.doc_text, Colors.blue, () {
                    _launchURL(LegalLinks.privacy);
                  }),
                  _buildModernItem(l.termsOfUse, CupertinoIcons.shield, Colors.blueGrey, () {
                    _launchURL(LegalLinks.terms);
                  }),

                  const SizedBox(height: 30),
                  const Divider(),

                  ListTile(
                    onTap: _showDeleteAccountDialog,
                    leading: const Icon(CupertinoIcons.person_badge_minus, color: Colors.redAccent),
                    title: Text(l.deleteMyAccount, style: const TextStyle(color: Colors.redAccent, fontWeight: FontWeight.bold)),
                    trailing: const Icon(Icons.chevron_right, color: Colors.redAccent),
                  ),

                  Center(
                    child: TextButton.icon(
                      onPressed: () async {
                        final navigator = Navigator.of(context);
                        await FirebaseAuth.instance.signOut();
                        navigator.pushNamedAndRemoveUntil('/login', (route) => false);
                      },
                      icon: const Icon(Icons.logout, color: Colors.grey),
                      label: Text(l.signOut, style: const TextStyle(color: Colors.grey, fontWeight: FontWeight.bold)),
                    ),
                  ),
                  const SizedBox(height: 50),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSliverAppBar(Color color) {
    return SliverAppBar(
      expandedHeight: 200,
      pinned: true,
      backgroundColor: color,
      flexibleSpace: FlexibleSpaceBar(
        background: Container(
          decoration: BoxDecoration(
            gradient: LinearGradient(colors: [color, color.withValues(alpha: 0.8)], begin: Alignment.topLeft),
          ),
          child: Center(
            child: Stack(
              children: [
                CircleAvatar(
                  radius: 50,
                  backgroundColor: Colors.white24,
                  backgroundImage: _image != null ? FileImage(_image!) : null,
                  child: _image == null ? const Icon(CupertinoIcons.person_fill, size: 50, color: Colors.white) : null,
                ),
                Positioned(
                  bottom: 0, right: 0,
                  child: GestureDetector(
                    onTap: _pickImage,
                    child: Container(
                      padding: const EdgeInsets.all(6),
                      decoration: const BoxDecoration(color: Colors.white, shape: BoxShape.circle),
                      child: Icon(Icons.camera_alt, size: 20, color: color),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildSectionTitle(String title) {
    return Padding(
      padding: const EdgeInsets.only(left: 4, bottom: 12),
      child: Text(title, style: GoogleFonts.plusJakartaSans(fontSize: 12, fontWeight: FontWeight.bold, color: Colors.grey, letterSpacing: 1.2)),
    );
  }

  Widget _buildInputCard() {
    final l = context.l10n;
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(20)),
      child: Column(
        children: [
          TextField(
            controller: _nameController,
            decoration: InputDecoration(labelText: l.nameLabel, prefixIcon: const Icon(CupertinoIcons.person), border: InputBorder.none),
          ),
          const Divider(),
          TextField(
            controller: _emailController,
            decoration: InputDecoration(labelText: l.emailHint, prefixIcon: const Icon(CupertinoIcons.mail), border: InputBorder.none),
          ),
        ],
      ),
    );
  }

  Widget _buildSaveButton(Color color) {
    return SizedBox(
      width: double.infinity,
      height: 55,
      child: ElevatedButton(
        onPressed: _updateProfile,
        style: ElevatedButton.styleFrom(backgroundColor: color, shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16))),
        child: Text(context.l10n.save.toUpperCase(), style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
      ),
    );
  }

  Widget _buildModernItem(String title, IconData icon, Color color, VoidCallback onTap, {String? trailingText}) {
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(15)),
      child: ListTile(
        leading: Icon(icon, color: color),
        title: Text(title, style: const TextStyle(fontWeight: FontWeight.w600)),
        trailing: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (trailingText != null)
              Text(trailingText, style: const TextStyle(color: Colors.grey, fontWeight: FontWeight.w600)),
            const Icon(Icons.chevron_right, size: 20),
          ],
        ),
        onTap: onTap,
      ),
    );
  }
}
