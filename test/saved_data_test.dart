import 'dart:async';
import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:yum_lanka/core/theme/app_colors.dart';
import 'package:yum_lanka/core/widgets/address_sheet.dart';
import 'package:yum_lanka/data/account_repository.dart';
import 'package:yum_lanka/data/auth_repository.dart';
import 'package:yum_lanka/data/models.dart';
import 'package:yum_lanka/state/app_state.dart';
import 'package:yum_lanka/state/auth_state.dart';
import 'package:yum_lanka/state/saved_state.dart';

/// A server that keeps each token's data apart.
class FakeAccount implements AccountRepository {
  final addressBook = <String, List<Address>>{};
  final saved = <String, List<String>>{};
  final history = <String, List<Order>>{};
  AuthException? failure;
  Completer<void>? holdFavorites;
  var _ids = 0;

  void _check() {
    if (failure != null) throw failure!;
  }

  List<Address> _of(String t) => addressBook[t] ?? [];
  List<Address> _default(String t, List<Address> list, String id) =>
      addressBook[t] = [for (final a in list) a.copyWith(isDefault: a.id == id)];

  @override
  Future<List<Address>> addresses(String token) async {
    _check();
    return _of(token);
  }

  @override
  Future<List<Address>> saveAddress(String token, Address address) async {
    _check();
    if (address.id.isNotEmpty) {
      return addressBook[token] = [for (final a in _of(token)) a.id == address.id ? address : a];
    }
    final id = 'server-${++_ids}';
    return _default(token, [..._of(token), address.copyWith(id: id)], id);
  }

  @override
  Future<List<Address>> chooseAddress(String token, String id) async {
    _check();
    return _default(token, _of(token), id);
  }

  @override
  Future<List<Address>> removeAddress(String token, String id) async {
    _check();
    return addressBook[token] = [for (final a in _of(token)) if (a.id != id) a];
  }

  @override
  Future<List<String>> favorites(String token) async {
    final answer = [...?saved[token]]; // what the server had when asked
    await holdFavorites?.future;
    _check();
    return answer;
  }

  @override
  Future<List<String>> setFavorite(String token, String restaurantId, bool isSaved) async {
    _check();
    final list = {...?saved[token]};
    isSaved ? list.add(restaurantId) : list.remove(restaurantId);
    return saved[token] = list.toList();
  }

  @override
  Future<List<Order>> orders(String token) async {
    _check();
    return history[token] ?? [];
  }
}

/// Signs in as whichever email is given; the token is derived from it.
class FakeAuth implements AuthRepository {
  bool sessionEnded = false;

  User _user(String email) => User(id: email, name: 'Person $email', email: email, phone: '0770000000');

  @override
  Future<AuthSession> logIn({required String email, required String password}) async =>
      (token: 'token-$email', user: _user(email));
  @override
  Future<User> currentUser(String token) async {
    if (sessionEnded) throw const AuthException('Please log in again', unauthorized: true);
    return _user(token.substring(6));
  }
  @override
  Future<void> logOut(String token) async {}
  @override
  Future<AuthSession> google(String idToken) => throw UnimplementedError();
  @override
  Future<User> updateProfile(String token, {String? name, String? phone}) => throw UnimplementedError();
  @override
  Future<AuthSession> signUp({required String name, required String email, required String phone, required String password}) =>
      throw UnimplementedError();
  @override
  Future<void> forgotPassword(String email) => throw UnimplementedError();
  @override
  Future<void> resetPassword({required String email, required String code, required String password}) => throw UnimplementedError();
  @override
  Future<void> sendVerification(String token) => throw UnimplementedError();
  @override
  Future<User> verifyEmail(String token, String code) => throw UnimplementedError();
  @override
  Future<void> deleteAccount(String token, {String? password}) => throw UnimplementedError();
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

Order order(String id, {PaymentStatus payment = PaymentStatus.cod, OrderStatus status = OrderStatus.placed, int day = 1}) => Order(
  id: id,
  restaurantId: 'nuga-gama',
  restaurantName: 'Nuga Gama',
  restaurantImage: 'assets/images/rice_curry.svg',
  etaMinutes: 30,
  lines: const [],
  total: 100,
  placedAt: DateTime(2026, 11, day),
  status: status,
  payment: payment == PaymentStatus.cod ? PaymentMethod.cash : PaymentMethod.online,
  paymentStatus: payment,
  address: 'Somewhere',
);

const _home = Address(label: 'Home', line: '1 Test Street', city: 'Kandy');

void main() {
  GoogleFonts.config.allowRuntimeFetching = false;
  late SharedPreferences prefs;
  late FakeAccount server;
  late FakeAuth auth;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    prefs = await SharedPreferences.getInstance();
    server = FakeAccount();
    auth = FakeAuth();
  });

  ProviderContainer newContainer() {
    final container = ProviderContainer(
      overrides: [
        prefsProvider.overrideWithValue(prefs),
        authRepositoryProvider.overrideWithValue(auth),
        accountRepositoryProvider.overrideWithValue(server),
        tokenStoreProvider.overrideWithValue(MemoryTokenStore()),
        googleIdentityProvider.overrideWithValue(null),
      ],
    );
    addTearDown(container.dispose);
    // Keep the providers alive, as the screens would.
    container.listen(favoritesProvider, (_, _) {});
    container.listen(addressesProvider, (_, _) {});
    container.listen(ordersProvider, (_, _) {});
    return container;
  }

  Future<void> settle() => Future<void>.delayed(const Duration(milliseconds: 10));

  Future<void> logIn(ProviderContainer c, String who) async {
    await c.read(authProvider.notifier).logIn(email: who, password: 'whatever it is');
    await settle();
  }

  test('each account loads its own favorites, addresses and orders', () async {
    server.saved['token-a'] = ['balaji-dosai'];
    server.addressBook['token-a'] = [_home.copyWith(id: '1', isDefault: true)];
    server.history['token-a'] = [order('YL-A')];
    final container = newContainer();

    await logIn(container, 'a');
    expect(container.read(favoritesProvider), ['balaji-dosai']);
    expect(container.read(selectedAddressProvider)?.city, 'Kandy');
    expect(container.read(accountProvider).address, '1 Test Street');
    expect(container.read(ordersProvider).map((o) => o.id), ['YL-A']);

    await container.read(authProvider.notifier).logOut();
    await logIn(container, 'b');
    expect(container.read(favoritesProvider), isEmpty);
    expect(container.read(addressesProvider), isEmpty);
    expect(container.read(accountProvider).address, isEmpty);
    expect(container.read(ordersProvider), isEmpty);
  });

  test('a favorite is saved to the account, in the order tapped', () async {
    final container = newContainer();
    await logIn(container, 'a');
    final favorites = container.read(favoritesProvider.notifier);
    favorites.toggle('nuga-gama');
    favorites.toggle('balaji-dosai');
    await favorites.toggle('nuga-gama');
    expect(server.saved['token-a'], ['balaji-dosai']);
    expect(container.read(favoritesProvider), ['balaji-dosai']);
  });

  test('a favorite that can’t be saved is put back, with a message', () async {
    final container = newContainer();
    await logIn(container, 'a');
    server.failure = const AuthException('You are offline');
    final saving = container.read(favoritesProvider.notifier).toggle('nuga-gama');
    expect(container.read(favoritesProvider), ['nuga-gama']); // shown at once
    await saving;
    expect(container.read(favoritesProvider), isEmpty);
    expect(container.read(syncProblemProvider)?.message, contains('You are offline'));
    expect(container.read(authProvider), isNotNull);
  });

  test('a slow answer from the server doesn’t undo a newer change', () async {
    final container = newContainer();
    await logIn(container, 'a');
    server.holdFavorites = Completer();
    final loading = container.read(favoritesProvider.notifier).sync();
    await container.read(favoritesProvider.notifier).toggle('nuga-gama');
    server.holdFavorites!.complete();
    await loading;
    expect(container.read(favoritesProvider), ['nuga-gama']);
  });

  test('offline keeps the saved copy', () async {
    server.saved['token-a'] = ['nuga-gama'];
    server.addressBook['token-a'] = [_home.copyWith(id: '1', isDefault: true)];
    final container = newContainer();
    await logIn(container, 'a');
    server.failure = const AuthException('offline');
    await container.read(favoritesProvider.notifier).sync();
    await container.read(addressesProvider.notifier).sync();
    expect(await container.read(ordersProvider.notifier).sync(), isFalse);
    expect(container.read(favoritesProvider), ['nuga-gama']);
    expect(container.read(addressesProvider), hasLength(1));
    await expectLater(container.read(addressesProvider.notifier).save(_home), throwsA(isA<AuthException>()));
    expect(container.read(addressesProvider), hasLength(1));
  });

  test('an ended session signs out', () async {
    final container = newContainer();
    await logIn(container, 'a');
    server.failure = const AuthException('Please log in again', unauthorized: true);
    auth.sessionEnded = true;
    await expectLater(container.read(addressesProvider.notifier).save(_home), throwsA(isA<AuthException>()));
    expect(container.read(authProvider), isNull);
    expect(container.read(signedInProvider), isFalse);
  });

  test('order history takes the server’s status and keeps what only this device has', () async {
    server.history['token-a'] = [order('YL-SAME', payment: PaymentStatus.pending, day: 2)];
    await prefs.setString(
      'orders:a',
      jsonEncode([
        order('YL-SAME', payment: PaymentStatus.pending, status: OrderStatus.preparing, day: 2).toJson(),
        order('YL-LOCAL', day: 1).toJson(),
      ]),
    );
    final container = newContainer();
    await logIn(container, 'a');
    server.history['token-a'] = [
      order('YL-SAME', payment: PaymentStatus.paid, day: 2),
      order('YL-OTHER-DEVICE', payment: PaymentStatus.pending, day: 3),
    ];
    expect(await container.read(ordersProvider.notifier).sync(), isTrue);
    final orders = container.read(ordersProvider);
    expect(orders.map((o) => o.id), ['YL-OTHER-DEVICE', 'YL-SAME', 'YL-LOCAL']);
    // The server decides the status, so its "placed" replaces this device's older "preparing".
    expect((orders[1].status, orders[1].paymentStatus), (OrderStatus.placed, PaymentStatus.paid));
    // Unpaid, and known only from the server: it still waits for payment here.
    expect(orders.first.awaitingPayment, isTrue);
  });

  test('demo mode has sample data and edits it on the device', () async {
    final container = ProviderContainer(overrides: [prefsProvider.overrideWithValue(prefs)]);
    addTearDown(container.dispose);
    final addresses = container.read(addressesProvider.notifier);
    expect(container.read(selectedAddressProvider)?.label, 'Home');
    await addresses.save(_home);
    expect(container.read(selectedAddressProvider)?.line, '1 Test Street');
    await addresses.remove(container.read(selectedAddressProvider)!.id);
    expect(container.read(selectedAddressProvider)?.label, 'Home');
    expect(container.read(ordersProvider).every((o) => !o.awaitingPayment), isTrue);
  });

  test('the API client sends the session and reports an ended one', () async {
    final seen = <String>[];
    final repository = ApiAccountRepository(
      'http://localhost:3000/',
      client: MockClient((request) async {
        seen.add('${request.method} ${request.url.path} ${request.headers['Authorization']}');
        return request.url.path.startsWith('/me/favorites')
            ? http.Response('{"favorites":["x"]}', 200)
            : http.Response('{"error":"Please log in again"}', 401);
      }),
    );
    expect(await repository.setFavorite('t', 'x', true), ['x']);
    await repository.setFavorite('t', 'x', false);
    await expectLater(
      repository.saveAddress('t', _home),
      throwsA(isA<AuthException>().having((e) => e.unauthorized, 'unauthorized', isTrue)),
    );
    expect(seen, ['PUT /me/favorites/x Bearer t', 'DELETE /me/favorites/x Bearer t', 'POST /me/addresses Bearer t']);
  });

  testWidgets('the address sheet adds, chooses and deletes', (tester) async {
    final original = FlutterError.onError;
    FlutterError.onError = (d) {
      if (d.exceptionAsString().contains('google_fonts') || d.exceptionAsString().contains('GoogleFonts')) return;
      original?.call(d);
    };
    addTearDown(() => FlutterError.onError = original);
    tester.view.physicalSize = const Size(390 * 3, 844 * 3);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);

    final container = ProviderContainer(overrides: [prefsProvider.overrideWithValue(prefs)]);
    addTearDown(container.dispose);
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp(
          theme: ThemeData(extensions: const [YLColors.dark]),
          home: Builder(
            builder: (context) =>
                Scaffold(body: TextButton(onPressed: () => showAddressSheet(context), child: const Text('Open'))),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Open'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Add address'));
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(TextFormField).at(1), 'x');
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect(find.text('Enter the street address.'), findsOneWidget);
    expect(find.text('Enter the city.'), findsOneWidget);

    await tester.enterText(find.byType(TextFormField).at(0), 'Parents');
    await tester.enterText(find.byType(TextFormField).at(1), '5 Temple Road');
    await tester.enterText(find.byType(TextFormField).at(2), 'Galle');
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect(find.text('5 Temple Road, Galle'), findsOneWidget);
    expect(container.read(selectedAddressProvider)?.label, 'Parents');

    await tester.tap(find.byTooltip('Delete Parents'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Delete'));
    await tester.pumpAndSettle();
    expect(find.text('5 Temple Road, Galle'), findsNothing);

    await tester.tap(find.text('Work'));
    await tester.pumpAndSettle();
    expect(container.read(selectedAddressProvider)?.label, 'Work');
    expect(find.text('Deliver to'), findsNothing); // the sheet closed
  });
}
