import 'package:firebase_auth/firebase_auth.dart';
import 'package:google_sign_in/google_sign_in.dart';

/// Google ile giriş için Firebase kimliği. Hem girişte hem de hesap
/// silmeden önceki yeniden doğrulamada kullanılır.
abstract final class GoogleAuth {
  static const String providerId = 'google.com';

  // google_sign_in 7: initialize uygulama ömründe bir kez çağrılmalı.
  static Future<void>? _init;

  static bool isGoogleUser(User? user) =>
      user?.providerData.any((p) => p.providerId == providerId) ?? false;

  /// Google hesabı seçtirir. İptal edilirse GoogleSignInException fırlatır.
  static Future<AuthCredential> credential() async {
    final GoogleSignIn signIn = GoogleSignIn.instance;
    _init ??= signIn.initialize();
    await _init;
    final GoogleSignInAccount account = await signIn.authenticate();
    // Firebase için yalnızca idToken yeterli
    return GoogleAuthProvider.credential(idToken: account.authentication.idToken);
  }
}
