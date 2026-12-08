import 'dart:convert';
import 'dart:math';

import 'package:crypto/crypto.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:sign_in_with_apple/sign_in_with_apple.dart';

/// Apple ile giriş (Firebase). Firebase, Apple kimlik jetonunu bir "nonce"
/// ile doğrular: rastgele değer üretilir, Apple'a SHA-256 özeti gönderilir,
/// Firebase'e de ham hali verilir.
class AppleAuth {
  AppleAuth._();

  static const String providerId = 'apple.com';

  static bool isAppleUser(User? user) =>
      user?.providerData.any((p) => p.providerId == providerId) ?? false;

  static String _randomNonce([int length = 32]) {
    const charset = '0123456789ABCDEFGHIJKLMNOPQRSTUVXYZabcdefghijklmnopqrstuvwxyz-._';
    final random = Random.secure();
    return List.generate(length, (_) => charset[random.nextInt(charset.length)]).join();
  }

  static Future<({OAuthCredential credential, AuthorizationCredentialAppleID apple})> _requestCredential({
    bool askForName = true,
  }) async {
    final String rawNonce = _randomNonce();
    final String hashedNonce = sha256.convert(utf8.encode(rawNonce)).toString();

    final apple = await SignInWithApple.getAppleIDCredential(
      scopes: askForName ? [AppleIDAuthorizationScopes.email, AppleIDAuthorizationScopes.fullName] : const [],
      nonce: hashedNonce,
    );

    final credential = OAuthProvider(providerId).credential(
      idToken: apple.identityToken,
      rawNonce: rawNonce,
      accessToken: apple.authorizationCode,
    );
    return (credential: credential, apple: apple);
  }

  /// Apple ile giriş yapar. Kullanıcı iptal ederse `null` döner.
  static Future<UserCredential?> signIn() async {
    try {
      final result = await _requestCredential();
      final userCredential = await FirebaseAuth.instance.signInWithCredential(result.credential);

      // Apple adı yalnızca ilk girişte verir; o an kaydedilmezse bir daha gelmez.
      final user = userCredential.user;
      final String name = [result.apple.givenName, result.apple.familyName]
          .whereType<String>()
          .where((s) => s.trim().isNotEmpty)
          .join(' ');
      if (user != null && (user.displayName == null || user.displayName!.isEmpty) && name.isNotEmpty) {
        await user.updateDisplayName(name);
      }
      return userCredential;
    } on SignInWithAppleAuthorizationException catch (e) {
      if (e.code == AuthorizationErrorCode.canceled) return null;
      rethrow;
    }
  }

  /// Hesap silmeden önce: Apple'dan yeni yetki kodu alır, oturumu tazeler ve
  /// Apple jetonlarını iptal eder (App Store kuralı 5.1.1(v)).
  /// Kullanıcı iptal ederse `false` döner.
  static Future<bool> reauthenticateAndRevoke(User user) async {
    try {
      final result = await _requestCredential(askForName: false);
      await user.reauthenticateWithCredential(result.credential);
      await FirebaseAuth.instance.revokeTokenWithAuthorizationCode(result.apple.authorizationCode);
      return true;
    } on SignInWithAppleAuthorizationException catch (e) {
      if (e.code == AuthorizationErrorCode.canceled) return false;
      rethrow;
    }
  }
}
