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
  Future<User> updatePhone(String token, String phone) async =>
      User(id: googleUser.id, name: googleUser.name, email: googleUser.email, phone: phone);

  @override
  Future<User> currentUser(String token) async {
    if (sessionProblem != null) throw sessionProblem!;
    return _user;
  }

  @override
  Future<void> logOut(String token) async => loggedOut.add(token);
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
    expect(find.text('Enter a valid phone number.'), findsOneWidget);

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
