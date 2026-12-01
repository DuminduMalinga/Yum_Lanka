import 'package:google_sign_in/google_sign_in.dart';

import 'auth_repository.dart';

/// Gets proof of a Google identity. The server, not the app, checks it.
abstract interface class GoogleIdentity {
  /// An ID token for our server, or null if the user backed out.
  Future<String?> idToken();
  Future<void> signOut();
}

/// Uses Android's Google account picker, through the `google_sign_in` package. No Firebase.
class PluginGoogleIdentity implements GoogleIdentity {
  PluginGoogleIdentity(this.serverClientId);

  /// The OAuth client ID of type "Web application". Tokens are issued for it.
  final String serverClientId;
  Future<void>? _ready;

  Future<void> _initialize() => _ready ??= GoogleSignIn.instance.initialize(serverClientId: serverClientId);

  @override
  Future<String?> idToken() async {
    try {
      await _initialize();
      final account = await GoogleSignIn.instance.authenticate();
      final token = account.authentication.idToken;
      if (token == null) throw const AuthException('Google didn’t return a sign-in token.');
      return token;
    } on GoogleSignInException catch (e) {
      if (e.code == GoogleSignInExceptionCode.canceled) return null;
      throw AuthException('Google sign-in failed (${e.code.name}). Check the Google sign-in setup in the README.');
    }
  }

  @override
  Future<void> signOut() async {
    await _initialize();
    await GoogleSignIn.instance.signOut();
  }
}
