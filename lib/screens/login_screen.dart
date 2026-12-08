import 'dart:io';

import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:font_awesome_flutter/font_awesome_flutter.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:google_sign_in/google_sign_in.dart';

import '../apple_auth.dart';
import '../main.dart';
import '../l10n/labels.dart';

class LoginScreen extends StatelessWidget {
  const LoginScreen({super.key});

  final Color primaryBlue = const Color(0xFF4361EE);
  final Color bgDark = const Color(0xFF0A0A0A);

  // GoogleSignIn.initialize() tek seferlik; ekran tekrar açılsa da yeniden çağrılmaz.
  static Future<void>? _googleInit;

  Future<void> _signInWithGoogle(BuildContext context) async {
    try {
      // google_sign_in 7: initialize uygulama ömründe bir kez çağrılmalı
      final GoogleSignIn signIn = GoogleSignIn.instance;
      _googleInit ??= signIn.initialize();
      await _googleInit;

      // Google hesabı seçtir (iptal edilirse GoogleSignInException fırlatır)
      final GoogleSignInAccount googleUser = await signIn.authenticate();

      // Firebase için yalnızca idToken yeterli
      final String? idToken = googleUser.authentication.idToken;
      final AuthCredential credential = GoogleAuthProvider.credential(idToken: idToken);

      // Firebase ile giriş
      await FirebaseAuth.instance.signInWithCredential(credential);

      if (!context.mounted) return;

      // Ana sayfaya geç
      Navigator.pushAndRemoveUntil(
        context,
        MaterialPageRoute(builder: (_) => const RootShell()),
        (_) => false,
      );
    } on GoogleSignInException catch (e) {
      if (e.code == GoogleSignInExceptionCode.canceled) return; // kullanıcı iptal etti
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(context.l10n.googleSignInError(e.description ?? e.code.name))),
      );
    } catch (e) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(context.l10n.googleSignInError(e.toString()))),
      );
    }
  }

  Future<void> _signInWithApple(BuildContext context) async {
    try {
      final result = await AppleAuth.signIn();
      if (result == null || !context.mounted) return; // kullanıcı iptal etti
      Navigator.pushAndRemoveUntil(
        context,
        MaterialPageRoute(builder: (_) => const RootShell()),
        (_) => false,
      );
    } catch (e) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(context.l10n.appleSignInError(e.toString()))),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    return Scaffold(
      backgroundColor: bgDark,
      body: Stack(
        children: [
          Positioned(
            top: -100,
            right: -100,
            child: CircleAvatar(radius: 200, backgroundColor: primaryBlue.withValues(alpha: 0.05)),
          ),
          SafeArea(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 30),
              child: Column(
                children: [
                  const Spacer(flex: 2),

                  // LOGO
                  Hero(
                    tag: 'logo',
                    child: Container(
                      width: 120,
                      height: 120,
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(30),
                        boxShadow: [
                          BoxShadow(color: primaryBlue.withValues(alpha: 0.2), blurRadius: 40, spreadRadius: 5)
                        ],
                        image: const DecorationImage(
                          image: AssetImage('assets/logos/app_icon.png'),
                          fit: BoxFit.cover,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 30),
                  Text(
                    "Vultra Finance",
                    style: GoogleFonts.plusJakartaSans(
                      color: Colors.white,
                      fontSize: 34,
                      fontWeight: FontWeight.w800,
                      letterSpacing: -1.5,
                    ),
                  ),
                  const SizedBox(height: 12),
                  Text(
                    l.loginTagline,
                    textAlign: TextAlign.center,
                    style: GoogleFonts.plusJakartaSans(
                      color: Colors.white54,
                      fontSize: 16,
                      height: 1.5,
                    ),
                  ),

                  const Spacer(flex: 2),

                  // APPLE GİRİŞ (yalnızca iOS; Android'de web akışı gerekir)
                  if (Platform.isIOS) ...[
                    _authButton(
                      context,
                      label: l.continueWithApple,
                      icon: FontAwesomeIcons.apple,
                      color: Colors.white,
                      textColor: Colors.black,
                      onTap: () => _signInWithApple(context),
                    ),
                    const SizedBox(height: 16),
                  ],

                  // GOOGLE GİRİŞ
                  _authButton(
                    context,
                    label: l.continueWithGoogle,
                    icon: FontAwesomeIcons.google,
                    color: const Color(0xFF1F1F1F),
                    textColor: Colors.white,
                    isBordered: true,
                    onTap: () => _signInWithGoogle(context),
                  ),
                  const SizedBox(height: 16),

                  // MAIL İLE GİRİŞ
                  _authButton(
                    context,
                    label: l.continueWithEmail,
                    icon: FontAwesomeIcons.envelope,
                    color: const Color(0xFF1F1F1F),
                    textColor: Colors.white,
                    isBordered: true,
                    onTap: () {
                      Navigator.push(
                        context,
                        MaterialPageRoute(builder: (_) => const EmailAuthScreen()),
                      );
                    },
                  ),

                  const Spacer(),

                  // ALT METİN
                  Text(
                    l.loginTermsNotice,
                    textAlign: TextAlign.center,
                    style: GoogleFonts.plusJakartaSans(color: Colors.white24, fontSize: 11),
                  ),
                  const SizedBox(height: 20),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _authButton(
    BuildContext context, {
    required String label,
    required FaIconData icon, // font_awesome_flutter 11: simgeler FaIconData tipinde
    required Color color,
    required Color textColor,
    required VoidCallback onTap,
    bool isBordered = false,
  }) {
    return SizedBox(
      width: double.infinity,
      height: 60,
      child: OutlinedButton.icon(
        onPressed: onTap,
        icon: FaIcon(icon, size: 20, color: textColor),
        label: Text(label, style: TextStyle(color: textColor, fontWeight: FontWeight.bold, fontSize: 16)),
        style: OutlinedButton.styleFrom(
          backgroundColor: color,
          side: isBordered ? const BorderSide(color: Colors.white10) : BorderSide.none,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
        ),
      ),
    );
  }
}

// -------------------- MAIL AUTH SCREEN --------------------
class EmailAuthScreen extends StatefulWidget {
  const EmailAuthScreen({super.key});

  @override
  State<EmailAuthScreen> createState() => _EmailAuthScreenState();
}

class _EmailAuthScreenState extends State<EmailAuthScreen> {
  final _email = TextEditingController();
  final _pass = TextEditingController();

  bool _isLogin = true; // true: giriş, false: kayıt
  bool _loading = false;

  final Color primaryBlue = const Color(0xFF4361EE);
  final Color bgDark = const Color(0xFF0A0A0A);

  @override
  void dispose() {
    _email.dispose();
    _pass.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final email = _email.text.trim();
    final pass = _pass.text.trim();

    if (email.isEmpty || pass.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(context.l10n.emailPasswordRequired)),
      );
      return;
    }

    setState(() => _loading = true);
    try {
      if (_isLogin) {
        await FirebaseAuth.instance.signInWithEmailAndPassword(email: email, password: pass);
      } else {
        await FirebaseAuth.instance.createUserWithEmailAndPassword(email: email, password: pass);
      }

      if (!mounted) return;
      Navigator.pushAndRemoveUntil(
        context,
        MaterialPageRoute(builder: (_) => const RootShell()),
        (_) => false,
      );
    } on FirebaseAuthException catch (e) {
      if (!mounted) return;
      final l = context.l10n;
      String msg = l.errorWithCode(e.code);
      if (e.code == "user-not-found") msg = l.authUserNotFound;
      if (e.code == "wrong-password") msg = l.authWrongPassword;
      // Yeni Firebase sürümleri yanlış e-posta/şifre için bu kodu döndürür
      if (e.code == "invalid-credential") msg = l.authInvalidCredential;
      if (e.code == "email-already-in-use") msg = l.authEmailInUse;
      if (e.code == "weak-password") msg = l.authWeakPassword;
      if (e.code == "invalid-email") msg = l.authInvalidEmail;

      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _resetPassword() async {
    final email = _email.text.trim();
    if (email.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(context.l10n.resetEnterEmail)),
      );
      return;
    }
    try {
      await FirebaseAuth.instance.sendPasswordResetEmail(email: email);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(context.l10n.resetEmailSent)),
      );
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(context.l10n.resetEmailFailed)),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    return Scaffold(
      backgroundColor: bgDark,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_ios_new_rounded, color: Colors.white),
          onPressed: () => Navigator.pop(context),
        ),
      ),
      body: Padding(
        padding: const EdgeInsets.all(30),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              _isLogin ? l.emailSignInTitle : l.emailSignUpTitle,
              style: GoogleFonts.plusJakartaSans(
                color: Colors.white,
                fontSize: 32,
                fontWeight: FontWeight.w800,
                height: 1.2,
              ),
            ),
            const SizedBox(height: 16),
            Text(
              l.emailSubtitle,
              style: GoogleFonts.plusJakartaSans(color: Colors.white54, fontSize: 16),
            ),
            const SizedBox(height: 30),

            _field(controller: _email, hint: l.emailHint, isPass: false),
            const SizedBox(height: 16),
            _field(controller: _pass, hint: l.passwordHint, isPass: true),

            const SizedBox(height: 10),
            if (_isLogin)
              TextButton(
                onPressed: _resetPassword,
                child: Text(l.forgotPassword, style: const TextStyle(color: Colors.white70)),
              ),

            const Spacer(),

            SizedBox(
              width: double.infinity,
              height: 60,
              child: ElevatedButton(
                style: ElevatedButton.styleFrom(
                  backgroundColor: primaryBlue,
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
                ),
                onPressed: _loading ? null : _submit,
                child: Text(
                  _loading ? l.pleaseWait : (_isLogin ? l.signInButton : l.signUpButton),
                  style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16, color: Colors.white),
                ),
              ),
            ),
            const SizedBox(height: 14),

            Center(
              child: TextButton(
                onPressed: () => setState(() => _isLogin = !_isLogin),
                child: Text(
                  _isLogin ? l.noAccountSignUp : l.haveAccountSignIn,
                  style: const TextStyle(color: Colors.white70),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _field({required TextEditingController controller, required String hint, required bool isPass}) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 6),
      decoration: BoxDecoration(
        color: const Color(0xFF1F1F1F),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: Colors.white10),
      ),
      child: TextField(
        controller: controller,
        obscureText: isPass,
        keyboardType: isPass ? TextInputType.visiblePassword : TextInputType.emailAddress,
        style: const TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.w600),
        decoration: InputDecoration(
          hintText: hint,
          hintStyle: const TextStyle(color: Colors.white24),
          border: InputBorder.none,
        ),
      ),
    );
  }
}
