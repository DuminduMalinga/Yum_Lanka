import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/auth_repository.dart';
import '../data/google_identity.dart';
import '../data/mock_data.dart';
import '../data/models.dart';
import 'app_state.dart';
import 'saved_state.dart';

/// Null without an API: the app then runs in demo mode with no accounts.
final authRepositoryProvider = Provider<AuthRepository?>((ref) {
  if (apiUrl.isEmpty) return null;
  final repository = ApiAuthRepository(apiUrl);
  ref.onDispose(repository.close);
  return repository;
});

/// The Web client ID of the Google Cloud project. It isn't a secret: every build of the app carries it.
/// A build can use another project's ID with `--dart-define=GOOGLE_CLIENT_ID=...`.
const googleClientId = String.fromEnvironment(
  'GOOGLE_CLIENT_ID',
  defaultValue: '667523779730-evdn4kpkm1ts1rp0ftdpi714m5o6fmtp.apps.googleusercontent.com',
);

/// Null when this build can't offer Google sign-in. Only Android is set up so far.
final googleIdentityProvider = Provider<GoogleIdentity?>(
  (ref) => googleClientId.isEmpty || kIsWeb || defaultTargetPlatform != TargetPlatform.android
      ? null
      : PluginGoogleIdentity(googleClientId),
);

final tokenStoreProvider = Provider<TokenStore>((ref) => const SecureTokenStore());

/// The saved token, read before the app starts. Overridden in `main()`.
final initialTokenProvider = Provider<String?>((ref) => null);

/// The signed-in user, or null.
class AuthNotifier extends Notifier<User?> {
  static const _userKey = 'user';
  String? _token;

  /// The session token for other server requests, or null when signed out.
  String? get token => _token;

  @override
  User? build() {
    _token = ref.read(initialTokenProvider);
    final saved = ref.read(prefsProvider).getString(_userKey);
    if (ref.watch(authRepositoryProvider) == null || _token == null || saved == null) return null;
    try {
      final user = User.fromJson(jsonDecode(saved) as Map<String, dynamic>);
      // Show the saved user at once, then confirm the session is still valid.
      scheduleMicrotask(verify);
      return user;
    } catch (_) {
      return null;
    }
  }

  /// Signs out if the server says the session has ended. Being offline changes nothing.
  Future<void> verify() async {
    final token = _token;
    final repository = ref.read(authRepositoryProvider);
    if (token == null || repository == null) return;
    try {
      final user = await repository.currentUser(token);
      if (ref.mounted && _token == token) _remember(user);
    } on AuthException catch (e) {
      if (e.unauthorized && ref.mounted && _token == token) await _forget();
    }
  }

  Future<void> signUp({required String name, required String email, required String phone, required String password}) async {
    final repository = ref.read(authRepositoryProvider)!;
    await _start(await repository.signUp(name: name, email: email, phone: phone, password: password));
  }

  Future<void> logIn({required String email, required String password}) async {
    await _start(await ref.read(authRepositoryProvider)!.logIn(email: email, password: password));
  }

  /// Returns false if the user backed out of Google's account picker.
  Future<bool> signInWithGoogle() async {
    final idToken = await ref.read(googleIdentityProvider)!.idToken();
    if (idToken == null) return false;
    await _start(await ref.read(authRepositoryProvider)!.google(idToken));
    return true;
  }

  Future<void> updatePhone(String phone) => updateProfile(phone: phone);

  /// Changes the name and/or phone number on the server, then here.
  Future<void> updateProfile({String? name, String? phone}) async {
    final token = _token;
    if (token == null) throw const AuthException('Please log in again', unauthorized: true);
    final user = await ref.read(authRepositoryProvider)!.updateProfile(token, name: name, phone: phone);
    if (ref.mounted && _token == token) _remember(user);
  }

  Future<void> forgotPassword(String email) => ref.read(authRepositoryProvider)!.forgotPassword(email);

  Future<void> resetPassword({required String email, required String code, required String password}) =>
      ref.read(authRepositoryProvider)!.resetPassword(email: email, code: code, password: password);

  Future<void> sendVerification() async {
    final token = _token;
    if (token == null) throw const AuthException('Please log in again', unauthorized: true);
    await ref.read(authRepositoryProvider)!.sendVerification(token);
  }

  Future<void> verifyEmail(String code) async {
    final token = _token;
    if (token == null) throw const AuthException('Please log in again', unauthorized: true);
    final user = await ref.read(authRepositoryProvider)!.verifyEmail(token, code);
    if (ref.mounted && _token == token) _remember(user);
  }

  /// Permanently deletes the account on the server, then forgets it on this device.
  Future<void> deleteAccount({String? password}) async {
    final token = _token;
    if (token == null) throw const AuthException('Please log in again', unauthorized: true);
    await ref.read(authRepositoryProvider)!.deleteAccount(token, password: password);
    // Saved lists belonged to the account; the next person on this device starts clean.
    ref.read(googleIdentityProvider)?.signOut().ignore();
    await _forget();
  }

  Future<void> logOut() async {
    final token = _token;
    final repository = ref.read(authRepositoryProvider);
    final google = ref.read(googleIdentityProvider);
    await _forget();
    // So the next Google sign-in asks which account to use.
    google?.signOut().ignore();
    if (token == null || repository == null) return;
    try {
      await repository.logOut(token);
    } catch (_) {
      // Offline: this device has forgotten the token; the server session expires on its own.
    }
  }

  Future<void> _start(AuthSession session) async {
    _token = session.token;
    try {
      await ref.read(tokenStoreProvider).write(session.token);
    } catch (_) {
      // Secure storage can be unavailable; the user then logs in again next launch.
    }
    _remember(session.user);
    ref.read(settingsProvider.notifier).finishOnboarding();
  }

  void _remember(User user) {
    ref.read(prefsProvider).setString(_userKey, jsonEncode(user.toJson()));
    state = user;
  }

  Future<void> _forget() async {
    _token = null;
    ref.read(prefsProvider).remove(_userKey);
    // The next person to use this device must not inherit the cart.
    ref.read(cartProvider.notifier).clear();
    state = null;
    try {
      await ref.read(tokenStoreProvider).delete();
    } catch (_) {}
  }
}

final authProvider = NotifierProvider<AuthNotifier, User?>(AuthNotifier.new);

final signedInProvider = Provider<bool>(
  (ref) => ref.watch(authRepositoryProvider) == null
      ? ref.watch(settingsProvider.select((s) => s.loggedIn))
      : ref.watch(authProvider) != null,
);

/// Contact details and the chosen delivery address, as sent with orders. Demo mode uses
/// placeholder contact details. The address is empty until the user adds one.
final accountProvider = Provider<Customer>((ref) {
  final user = ref.watch(authProvider);
  final address = ref.watch(selectedAddressProvider);
  return Customer(
    name: user?.name ?? MockData.customer.name,
    email: user?.email ?? MockData.customer.email,
    phone: user?.phone ?? MockData.customer.phone,
    address: address?.line ?? '',
    city: address?.city ?? '',
  );
});
