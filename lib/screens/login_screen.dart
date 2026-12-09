import 'dart:io';

import 'package:flutter/material.dart';
import 'package:font_awesome_flutter/font_awesome_flutter.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:google_sign_in/google_sign_in.dart';

import '../apple_auth.dart';
import '../main.dart';
import '../l10n/labels.dart';
import '../theme/app_theme.dart';

class LoginScreen extends StatelessWidget {
  const LoginScreen({super.key});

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
    final c = context.vc;
    final bool onHero = c.heroGradient != null;
    return Scaffold(
      body: Stack(
        children: [
          const VHeroBackground(height: 460),
          SafeArea(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 24),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Spacer(flex: 2),

                  // LOGO
                  Hero(
                    tag: 'logo',
                    child: Container(
                      width: 72,
                      height: 72,
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(color: onHero ? Colors.white.withValues(alpha: 0.4) : c.border),
                        image: const DecorationImage(
                          image: AssetImage('assets/logos/app_icon.png'),
                          fit: BoxFit.cover,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 28),
                  Text(
                    "Vultra Finance",
                    style: VText.display(c, size: 44).copyWith(color: onHero ? Colors.white : c.text),
                  ),
                  const SizedBox(height: 12),
                  Text(
                    l.loginTagline,
                    style: TextStyle(
                      color: onHero ? Colors.white.withValues(alpha: 0.85) : c.textMuted,
                      fontSize: 16,
                      height: 1.5,
                    ),
                  ),

                  const Spacer(flex: 3),

                  // APPLE GİRİŞ (yalnızca iOS; Android'de web akışı gerekir)
                  if (Platform.isIOS) ...[
                    _authButton(
                      context,
                      label: l.continueWithApple,
                      icon: FontAwesomeIcons.apple,
                      // Apple yönergesi: açık zeminde siyah, koyu zeminde beyaz düğme
                      color: c.isDark ? Colors.white : Colors.black,
                      textColor: c.isDark ? Colors.black : Colors.white,
                      onTap: () => _signInWithApple(context),
                    ),
                    const SizedBox(height: 12),
                  ],

                  // GOOGLE GİRİŞ
                  _authButton(
                    context,
                    label: l.continueWithGoogle,
                    icon: FontAwesomeIcons.google,
                    color: c.surface,
                    textColor: c.text,
                    isBordered: true,
                    onTap: () => _signInWithGoogle(context),
                  ),
                  const SizedBox(height: 12),

                  // MAIL İLE GİRİŞ
                  _authButton(
                    context,
                    label: l.continueWithEmail,
                    icon: FontAwesomeIcons.envelope,
                    color: c.surface,
                    textColor: c.text,
                    isBordered: true,
                    onTap: () {
                      Navigator.push(
                        context,
                        MaterialPageRoute(builder: (_) => const EmailAuthScreen()),
                      );
                    },
                  ),

                  const SizedBox(height: 24),

                  // ALT METİN
                  Text(
                    l.loginTermsNotice,
                    textAlign: TextAlign.center,
                    style: VText.caption(c),
                  ),
                  const SizedBox(height: 16),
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
    final c = context.vc;
    return SizedBox(
      width: double.infinity,
      height: 52,
      child: OutlinedButton.icon(
        onPressed: onTap,
        icon: FaIcon(icon, size: 18, color: textColor),
        label: Text(label, style: TextStyle(color: textColor, fontWeight: FontWeight.w600, fontSize: 15)),
        style: OutlinedButton.styleFrom(
          backgroundColor: color,
          side: isBordered ? BorderSide(color: c.border) : BorderSide.none,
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
    final c = context.vc;
    return Scaffold(
      appBar: AppBar(
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_ios_new_rounded, size: 20),
          onPressed: () => Navigator.pop(context),
        ),
      ),
      body: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(24, 8, 24, 16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                _isLogin ? l.emailSignInTitle : l.emailSignUpTitle,
                style: VText.display(c, size: 32),
              ),
              const SizedBox(height: 12),
              Text(l.emailSubtitle, style: VText.body(c, color: c.textMuted)),
              const SizedBox(height: 28),

              TextField(
                controller: _email,
                keyboardType: TextInputType.emailAddress,
                autofillHints: const [AutofillHints.email],
                decoration: InputDecoration(hintText: l.emailHint, prefixIcon: const Icon(Icons.mail_outline_rounded, size: 20)),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _pass,
                obscureText: true,
                keyboardType: TextInputType.visiblePassword,
                autofillHints: const [AutofillHints.password],
                decoration: InputDecoration(hintText: l.passwordHint, prefixIcon: const Icon(Icons.lock_outline_rounded, size: 20)),
              ),

              if (_isLogin)
                Align(
                  alignment: Alignment.centerRight,
                  child: TextButton(onPressed: _resetPassword, child: Text(l.forgotPassword)),
                ),

              const Spacer(),

              SizedBox(
                width: double.infinity,
                child: ElevatedButton(
                  onPressed: _loading ? null : _submit,
                  child: Text(_loading ? l.pleaseWait : (_isLogin ? l.signInButton : l.signUpButton)),
                ),
              ),
              const SizedBox(height: 8),

              Center(
                child: TextButton(
                  onPressed: () => setState(() => _isLogin = !_isLogin),
                  child: Text(
                    _isLogin ? l.noAccountSignUp : l.haveAccountSignIn,
                    style: TextStyle(color: c.textMuted),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
