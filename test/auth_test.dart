import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:yum_lanka/core/router/app_router.dart';
import 'package:yum_lanka/data/auth_repository.dart';
import 'package:yum_lanka/data/google_identity.dart';
import 'package:yum_lanka/data/mock_data.dart';
import 'package:yum_lanka/main.dart';
import 'package:yum_lanka/state/app_state.dart';
import 'package:yum_lanka/state/auth_state.dart';

import 'support/fixture.dart';

const _user = User(id: 'u1', name: 'Nimal Perera', email: 'nimal@example.test', phone: '+94 77 000 0000');
const _password = 'correct password';

class FakeAuth implements AuthRepository {
  AuthException? sessionProblem;
  final loggedOut = <String>[];

  @override
  Future<AuthSession> signUp({
    required String name,
    required String email,
    required String phone,
    required String password,
  }) async => (token: 'new-token', user: User(id: 'u2', name: name, email: email, phone: phone));

  @override
  Future<AuthSession> logIn({required String email, required String password}) async {
    if (password != _password) throw const AuthException('Email or password is incorrect', unauthorized: true);
    return (token: 'token-1', user: _user);
  }

  /// What a Google account looks like on first sign-in: no phone yet.
  static const googleUser = User(id: 'g1', name: 'Gayani Silva', email: 'gayani@gmail.com', phone: '');
  final googleTokens = <String>[];

  @override
  Future<AuthSession> google(String idToken) async {
    googleTokens.add(idToken);
    return (token: 'google-session', user: googleUser);
  }

  @override
  Future<User> updateProfile(String token, {String? name, String? phone}) async =>
      _google = User(id: googleUser.id, name: name ?? _google.name, email: googleUser.email, phone: phone ?? _google.phone);

  /// What the server holds for the Google account, so changes add up like they would for real.
  User _google = googleUser;

  @override
  Future<User> currentUser(String token) async {
    if (sessionProblem != null) throw sessionProblem!;
    return _user;
  }

  @override
  Future<void> logOut(String token) async => loggedOut.add(token);

  final forgotten = <String>[];
  final resets = <String>[];
  var codesSent = 0;
  static const emailedCode = '123456';

  @override
  Future<void> forgotPassword(String email) async => forgotten.add(email);

  @override
  Future<void> resetPassword({required String email, required String code, required String password}) async {
    if (code != emailedCode) throw const AuthException('That code is wrong or has expired');
    resets.add('$email $password');
  }

  final deleted = <String>[];
  static const rightPassword = 'correct password';

  @override
  Future<void> deleteAccount(String token, {String? password}) async {
    if (password != null && password != rightPassword) throw const AuthException('That password isn’t right');
    deleted.add(token);
  }

  @override
  Future<void> sendVerification(String token) async => codesSent++;

  @override
  Future<User> verifyEmail(String token, String code) async {
    if (code != emailedCode) throw const AuthException('That code is wrong or has expired');
    return User(id: _user.id, name: _user.name, email: _user.email, phone: _user.phone, emailVerified: true);
  }
}

class FakeGoogle implements GoogleIdentity {
  String? token = 'google-id-token';
  int signOuts = 0;

  @override
  Future<String?> idToken() async => token;
  @override
  Future<void> signOut() async => signOuts++;
}

class MemoryTokenStore implements TokenStore {
  String? token;

  @override
  Future<String?> read() async => token;
  @override
  Future<void> write(String value) async => token = value;
  @override
  Future<void> delete() async => token = null;
}

void main() {
  test('Google sign-in is on by default on Android, without a --dart-define', () {
    expect(googleClientId, endsWith('.apps.googleusercontent.com'));
    final container = ProviderContainer();
    addTearDown(container.dispose);
    expect(container.read(googleIdentityProvider), isNotNull);
  });

  GoogleFonts.config.allowRuntimeFetching = false;
  late SharedPreferences prefs;
  late FakeAuth auth;
  late MemoryTokenStore store;
  late FakeGoogle google;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    prefs = await SharedPreferences.getInstance();
    auth = FakeAuth();
    store = MemoryTokenStore();
    google = FakeGoogle();
  });

  ProviderContainer newContainer() {
    final container = ProviderContainer(
      overrides: [
        prefsProvider.overrideWithValue(prefs),
        authRepositoryProvider.overrideWithValue(auth),
        tokenStoreProvider.overrideWithValue(store),
        googleIdentityProvider.overrideWithValue(google),
        initialTokenProvider.overrideWithValue(store.token),
        catalogRepositoryProvider.overrideWithValue(FixtureCatalogRepository()),
      ],
    );
    addTearDown(container.dispose);
    return container;
  }

  test('a wrong password signs nobody in', () async {
    final container = newContainer();
    await expectLater(
      container.read(authProvider.notifier).logIn(email: _user.email, password: 'nope nope'),
      throwsA(isA<AuthException>()),
    );
    expect(container.read(signedInProvider), isFalse);
    expect(store.token, isNull);
  });

  test('the token goes to secure storage only, and the session survives a restart', () async {
    await newContainer().read(authProvider.notifier).logIn(email: _user.email, password: _password);
    expect(store.token, 'token-1');
    for (final key in prefs.getKeys()) {
      expect('${prefs.get(key)}', isNot(contains('token-1')), reason: key);
    }
    final restarted = newContainer();
    expect(restarted.read(authProvider)?.name, 'Nimal Perera');
    expect(restarted.read(accountProvider).email, _user.email);
  });

  test('being offline keeps the session, but a rejected session signs out', () async {
    await newContainer().read(authProvider.notifier).logIn(email: _user.email, password: _password);
    final container = newContainer();
    auth.sessionProblem = const AuthException('offline');
    await container.read(authProvider.notifier).verify();
    expect(container.read(authProvider), isNotNull);

    auth.sessionProblem = const AuthException('Please log in again', unauthorized: true);
    await container.read(authProvider.notifier).verify();
    expect(container.read(authProvider), isNull);
    expect(store.token, isNull);
  });

  test('logging out ends the server session and clears the cart', () async {
    final container = newContainer();
    await container.read(authProvider.notifier).logIn(email: _user.email, password: _password);
    final dish = sampleCatalog.dishes.first;
    container.read(cartProvider.notifier).add(restaurantById(dish.restaurantId), dish);
    await container.read(authProvider.notifier).logOut();
    expect(auth.loggedOut, ['token-1']);
    expect(store.token, isNull);
    expect(container.read(cartProvider).isEmpty, isTrue);
    expect(container.read(accountProvider).email, MockData.customer.email);
  });

  test('each account has its own order history, starting empty', () async {
    final container = newContainer();
    expect(container.read(ordersProvider), isNotEmpty); // demo history while signed out
    await container.read(authProvider.notifier).logIn(email: _user.email, password: _password);
    expect(container.read(ordersProvider), isEmpty);
    await container.read(authProvider.notifier).logOut();
    expect(container.read(ordersProvider), isNotEmpty);
  });

  test('the API client reports the server’s message and marks rejected credentials', () async {
    late Map<String, dynamic> sent;
    final repository = ApiAuthRepository(
      'http://localhost:3000/',
      client: MockClient((request) async {
        sent = jsonDecode(request.body) as Map<String, dynamic>;
        expect(request.url.path, '/auth/login');
        return http.Response('{"error":"Email or password is incorrect"}', 401);
      }),
    );
    await expectLater(
      repository.logIn(email: 'a@b.test', password: 'wrong password'),
      throwsA(
        isA<AuthException>().having((e) => (e.message, e.unauthorized), 'result', ('Email or password is incorrect', true)),
      ),
    );
    expect(sent, {'email': 'a@b.test', 'password': 'wrong password'});
  });

  test('Google sign-in sends the ID token to the server and starts a session', () async {
    final container = newContainer();
    expect(await container.read(authProvider.notifier).signInWithGoogle(), isTrue);
    expect(auth.googleTokens, ['google-id-token']);
    expect(store.token, 'google-session');
    await container.read(authProvider.notifier).updatePhone('+94 77 222 2222');
    expect(container.read(accountProvider).phone, '+94 77 222 2222');
    await container.read(authProvider.notifier).logOut();
    expect(google.signOuts, 1);
  });

  test('backing out of Google sign-in changes nothing', () async {
    google.token = null;
    final container = newContainer();
    expect(await container.read(authProvider.notifier).signInWithGoogle(), isFalse);
    expect(auth.googleTokens, isEmpty);
    expect(container.read(signedInProvider), isFalse);
  });

  test('the API client sends reset and confirmation requests and accepts empty answers', () async {
    final seen = <String>[];
    final repository = ApiAuthRepository(
      'http://localhost:3000',
      client: MockClient((request) async {
        seen.add('${request.url.path} ${request.headers['Authorization'] ?? '-'} ${request.body}');
        if (request.url.path == '/auth/verify') {
          return http.Response('{"user":{"id":"u1","name":"N","email":"n@e.test","phone":"1","emailVerified":true}}', 200);
        }
        return request.url.path == '/auth/reset' ? http.Response('{"error":"That code is wrong or has expired"}', 400) : http.Response('', 204);
      }),
    );
    await repository.forgotPassword('n@e.test');
    await repository.sendVerification('tok');
    expect((await repository.verifyEmail('tok', '123456')).emailVerified, isTrue);
    await expectLater(
      repository.resetPassword(email: 'n@e.test', code: '000000', password: 'a new password'),
      throwsA(isA<AuthException>().having((e) => e.message, 'message', 'That code is wrong or has expired')),
    );
    expect(seen, [
      '/auth/forgot - {"email":"n@e.test"}',
      '/auth/verify/send Bearer tok ',
      '/auth/verify Bearer tok {"code":"123456"}',
      '/auth/reset - {"email":"n@e.test","code":"000000","password":"a new password"}',
    ]);
  });

  test('confirming the email updates the signed-in user, and a wrong code does not', () async {
    final container = newContainer();
    final notifier = container.read(authProvider.notifier);
    await notifier.logIn(email: _user.email, password: _password);
    expect(container.read(authProvider)?.emailVerified, isFalse);
    await notifier.sendVerification();
    expect(auth.codesSent, 1);
    await expectLater(notifier.verifyEmail('000000'), throwsA(isA<AuthException>()));
    expect(container.read(authProvider)?.emailVerified, isFalse);
    await notifier.verifyEmail(FakeAuth.emailedCode);
    expect(container.read(authProvider)?.emailVerified, isTrue);
  });

  test('the name and phone number can be changed together or one at a time', () async {
    final container = newContainer();
    final notifier = container.read(authProvider.notifier);
    await notifier.signInWithGoogle();
    await notifier.updateProfile(name: 'Gayani Fernando');
    expect(container.read(authProvider)?.name, 'Gayani Fernando');
    await notifier.updateProfile(phone: '+94 77 333 4444');
    expect((container.read(authProvider)?.name, container.read(authProvider)?.phone), ('Gayani Fernando', '+94 77 333 4444'));
  });

  test('the API client sends only what changed', () async {
    final bodies = <String>[];
    final repository = ApiAuthRepository(
      'http://localhost:3000',
      client: MockClient((request) async {
        bodies.add(request.body);
        expect((request.method, request.url.path), ('PATCH', '/auth/me'));
        return http.Response('{"user":{"id":"u1","name":"New Name","email":"n@e.test","phone":"+94 77 111 2222"}}', 200);
      }),
    );
    await repository.updateProfile('tok', name: 'New Name');
    await repository.updateProfile('tok', phone: '0771112222');
    await repository.updateProfile('tok', name: 'A B', phone: '0771112222');
    expect(bodies, ['{"name":"New Name"}', '{"phone":"0771112222"}', '{"name":"A B","phone":"0771112222"}']);
  });

  test('deleting the account signs this device out, and a wrong password changes nothing', () async {
    final container = newContainer();
    final notifier = container.read(authProvider.notifier);
    await notifier.logIn(email: _user.email, password: _password);
    await expectLater(notifier.deleteAccount(password: 'nope nope'), throwsA(isA<AuthException>()));
    expect(container.read(signedInProvider), isTrue);
    expect(auth.deleted, isEmpty);

    await notifier.deleteAccount(password: FakeAuth.rightPassword);
    expect(auth.deleted, ['token-1']);
    expect(container.read(signedInProvider), isFalse);
    expect(store.token, isNull);
    expect(prefs.getString('user'), isNull);
  });

  test('the API client sends the delete with the session and the password', () async {
    late http.BaseRequest seen;
    late String body;
    final repository = ApiAuthRepository(
      'http://localhost:3000',
      client: MockClient((request) async {
        seen = request;
        body = request.body;
        return request.headers['Authorization'] == 'Bearer tok' ? http.Response('', 204) : http.Response('{"error":"nope"}', 401);
      }),
    );
    await repository.deleteAccount('tok', password: 'secret pass');
    expect((seen.method, seen.url.path, seen.headers['Authorization']), ('DELETE', '/me', 'Bearer tok'));
    expect(jsonDecode(body), {'password': 'secret pass'});
    await expectLater(repository.deleteAccount('bad'), throwsA(isA<AuthException>()));
  });

  testWidgets('Forgot password sends a code, then sets a new password with it', (tester) async {
    final original = FlutterError.onError;
    FlutterError.onError = (d) {
      if (d.exceptionAsString().contains('google_fonts') || d.exceptionAsString().contains('GoogleFonts')) return;
      original?.call(d);
    };
    addTearDown(() => FlutterError.onError = original);
    tester.view.physicalSize = const Size(390 * 3, 844 * 3);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);

    final container = newContainer();
    await tester.pumpWidget(UncontrolledProviderScope(container: container, child: const YumLankaApp()));
    Future<void> settle() async {
      await tester.pump();
      await tester.pump(const Duration(seconds: 3));
    }

    await settle();
    appRouter.go(Routes.login);
    await settle();
    await tester.tap(find.text('Forgot password?'));
    await settle();
    expect(find.text('Reset your password'), findsOneWidget);
    final fields = find.descendant(of: find.byType(AlertDialog), matching: find.byType(TextField));

    await tester.enterText(fields.first, 'not an email');
    await tester.tap(find.text('Send code'));
    await settle();
    expect(find.text('Enter the email you signed up with.'), findsOneWidget);
    expect(auth.forgotten, isEmpty);

    await tester.enterText(fields.first, _user.email);
    await tester.tap(find.text('Send code'));
    await settle();
    expect(auth.forgotten, [_user.email]);
    expect(fields, findsNWidgets(3));

    await tester.enterText(fields.at(1), '000000');
    await tester.enterText(fields.at(2), 'a brand new password');
    await tester.tap(find.text('Reset password'));
    await settle();
    expect(find.text('That code is wrong or has expired'), findsOneWidget);
    expect(auth.resets, isEmpty);

    await tester.enterText(fields.at(1), FakeAuth.emailedCode);
    await tester.tap(find.text('Reset password'));
    await settle();
    expect(auth.resets, ['${_user.email} a brand new password']);
    expect(find.text('Reset your password'), findsNothing);
    expect(find.text('Password changed. Log in with the new one.'), findsOneWidget);

    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 1));
  });

  testWidgets('the Google button asks a new user for a phone number', (tester) async {
    final original = FlutterError.onError;
    FlutterError.onError = (d) {
      if (d.exceptionAsString().contains('google_fonts') || d.exceptionAsString().contains('GoogleFonts')) return;
      original?.call(d);
    };
    addTearDown(() => FlutterError.onError = original);
    tester.view.physicalSize = const Size(390 * 3, 844 * 3);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);

    final container = newContainer();
    await tester.pumpWidget(UncontrolledProviderScope(container: container, child: const YumLankaApp()));
    Future<void> settle() async {
      await tester.pump();
      await tester.pump(const Duration(seconds: 3));
    }

    await settle();
    appRouter.go(Routes.login);
    await settle();
    await tester.ensureVisible(find.text('Google'));
    await tester.tap(find.text('Google'));
    await settle();
    expect(find.text('Your phone number'), findsOneWidget);

    await tester.enterText(find.byType(TextField).last, '12');
    await tester.tap(find.text('Save'));
    await settle();
    expect(find.text('Enter a Sri Lankan number, like 077 123 4567.'), findsOneWidget);

    await tester.enterText(find.byType(TextField).last, '0772222222');
    await tester.tap(find.text('Save'));
    await settle();
    expect(find.text('Ayubowan, Gayani'), findsOneWidget);
    expect(container.read(authProvider)?.phone, '0772222222');

    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 1));
  });

  testWidgets('the login screen shows errors, then signs in, and logout returns to it', (tester) async {
    final original = FlutterError.onError;
    FlutterError.onError = (d) {
      if (d.exceptionAsString().contains('google_fonts') || d.exceptionAsString().contains('GoogleFonts')) return;
      original?.call(d);
    };
    addTearDown(() => FlutterError.onError = original);
    tester.view.physicalSize = const Size(390 * 3, 844 * 3);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);

    final container = newContainer();
    await tester.pumpWidget(UncontrolledProviderScope(container: container, child: const YumLankaApp()));
    Future<void> settle() async {
      await tester.pump();
      await tester.pump(const Duration(seconds: 3));
    }

    await settle(); // splash → onboarding, as for a first launch
    appRouter.go(Routes.login);
    await settle();
    Future<void> logIn(String password) async {
      await tester.enterText(find.byType(TextField).at(0), _user.email);
      await tester.enterText(find.byType(TextField).at(1), password);
      await tester.tap(find.text('Log in').last);
      await settle();
    }

    await logIn('wrong password');
    expect(find.text('Email or password is incorrect'), findsOneWidget);

    await logIn(_password);
    expect(find.text('Ayubowan, Nimal'), findsOneWidget);

    await container.read(authProvider.notifier).logOut();
    await settle();
    expect(find.text('Welcome back,\nhungry friend'), findsOneWidget);

    // Signing up asks for a phone number too.
    await tester.tap(find.text('Sign up'));
    await settle();
    expect(find.byType(TextField), findsNWidgets(4));

    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 1));
  });
}
