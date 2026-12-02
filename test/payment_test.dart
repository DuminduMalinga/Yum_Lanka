import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:yum_lanka/core/theme/app_colors.dart';
import 'package:yum_lanka/data/mock_data.dart';
import 'package:yum_lanka/data/models.dart';
import 'package:yum_lanka/data/order_repository.dart';
import 'package:yum_lanka/features/confirmation/payment_view.dart';
import 'package:yum_lanka/state/app_state.dart';

import 'support/fixture.dart';

const _paradise = 'little-paradise-anuradhapura';

class FakeOrders implements OrderRepository {
  PaymentStatus status = PaymentStatus.pending;
  OrderException? failure;

  @override
  Future<Order> place({
    required CartState cart,
    required PaymentMethod payment,
    required Customer customer,
    String? sessionToken,
    DateTime? scheduledFor,
  }) async {
    if (failure != null) throw failure!;
    return Order(
      id: 'YL-TEST0001',
      restaurantId: cart.restaurantId!,
      restaurantName: cart.restaurant!.name,
      restaurantImage: cart.restaurant!.image,
      etaMinutes: 30,
      lines: [for (final i in cart.items) OrderLine(dishId: i.dish.id, name: i.dish.name, qty: i.qty, price: i.unitPrice)],
      total: cart.total,
      placedAt: DateTime(2026),
      status: OrderStatus.placed,
      payment: payment,
      paymentStatus: payment == PaymentMethod.cash ? PaymentStatus.cod : PaymentStatus.pending,
      address: customer.address,
      scheduledFor: scheduledFor,
      accessToken: 'token',
      checkoutUrl: payment == PaymentMethod.online ? 'https://pay.example.test/pay/YL-TEST0001?key=k' : null,
    );
  }

  @override
  Future<String> paymentLink(Order order, {String? sessionToken}) async => order.checkoutUrl!;

  /// Set to move an order along the way the kitchen would.
  OrderStatus kitchen = OrderStatus.placed;

  @override
  Future<Order> cancelOrder(Order order, {String? sessionToken}) async => order.copyWith(status: OrderStatus.cancelled);

  @override
  Future<Order> fetchOrder(Order order, {String? sessionToken}) async {
    if (failure != null) throw failure!;
    return order.copyWith(paymentStatus: status, status: kitchen, statusChangedAt: DateTime.now());
  }
}

void main() {
  GoogleFonts.config.allowRuntimeFetching = false;
  late SharedPreferences prefs;
  late FakeOrders orders;
  final opened = <Uri>[];

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    prefs = await SharedPreferences.getInstance();
    orders = FakeOrders();
    opened.clear();
  });

  ProviderContainer newContainer() {
    final container = ProviderContainer(
      overrides: [
        prefsProvider.overrideWithValue(prefs),
        orderRepositoryProvider.overrideWithValue(orders),
        openUrlProvider.overrideWithValue((uri) async {
          opened.add(uri);
          return true;
        }),
      ],
    );
    addTearDown(container.dispose);
    return container;
  }

  void fillCart(ProviderContainer container) => container
      .read(cartProvider.notifier)
      .add(restaurantById(_paradise), dishById('$_paradise--lime-juice'), qty: 2);

  Future<Order> submit(ProviderContainer container, PaymentMethod payment) =>
      container.read(ordersProvider.notifier).submit(cart: container.read(cartProvider), payment: payment);

  test('a cash order empties the cart at once', () async {
    final container = newContainer();
    fillCart(container);
    final order = await submit(container, PaymentMethod.cash);
    expect(order.awaitingPayment, isFalse);
    expect(container.read(cartProvider).isEmpty, isTrue);
  });

  test('an online order keeps the cart until the server says paid', () async {
    final container = newContainer();
    fillCart(container);
    final order = await submit(container, PaymentMethod.online);
    expect(order.awaitingPayment, isTrue);

    for (final status in [PaymentStatus.pending, PaymentStatus.cancelled, PaymentStatus.failed]) {
      orders.status = status;
      await container.read(ordersProvider.notifier).refreshPayment(order.id);
      expect(container.read(cartProvider).isEmpty, isFalse, reason: status.name);
    }

    orders.status = PaymentStatus.paid;
    await container.read(ordersProvider.notifier).refreshPayment(order.id);
    expect(container.read(ordersProvider).first.awaitingPayment, isFalse);
    expect(container.read(cartProvider).isEmpty, isTrue);
  });

  test('payment does not empty a cart that has changed since the order', () async {
    final container = newContainer();
    fillCart(container);
    final order = await submit(container, PaymentMethod.online);
    fillCart(container);
    orders.status = PaymentStatus.paid;
    await container.read(ordersProvider.notifier).refreshPayment(order.id);
    expect(container.read(cartProvider).count, 4);
  });

  test('a refused order leaves the cart and history alone', () async {
    final container = newContainer();
    fillCart(container);
    final before = container.read(ordersProvider).length;
    orders.failure = const OrderException('Prices have changed');
    await expectLater(submit(container, PaymentMethod.online), throwsA(isA<OrderException>()));
    expect(container.read(ordersProvider), hasLength(before));
    expect(container.read(cartProvider).count, 2);
  });

  test('orders are still there after a restart', () async {
    final first = newContainer();
    fillCart(first);
    final order = await submit(first, PaymentMethod.online);
    final restored = newContainer().read(ordersProvider).first;
    expect(restored.toJson(), order.toJson());
    expect(restored.awaitingPayment, isTrue);
  });

  test('without a server, online payment is refused and cash stays on the device', () async {
    final container = ProviderContainer(overrides: [prefsProvider.overrideWithValue(prefs)]);
    addTearDown(container.dispose);
    fillCart(container);
    await expectLater(submit(container, PaymentMethod.online), throwsA(isA<OrderException>()));
    expect((await submit(container, PaymentMethod.cash)).accessToken, isNull);
  });

  group('API order repository', () {
    CartState cart() {
      final container = newContainer();
      fillCart(container);
      return container.read(cartProvider);
    }

    test('sends ids and quantities, not prices, and reads the saved order', () async {
      late Map<String, dynamic> sent;
      final repository = ApiOrderRepository(
        'http://localhost:3000/',
        client: MockClient((request) async {
          sent = jsonDecode(request.body) as Map<String, dynamic>;
          return http.Response(
            jsonEncode({
              'accessToken': 'abc',
              'checkoutUrl': null,
              'order': {
                'id': 'YL-ABCDEFGH', 'restaurantId': _paradise, 'restaurantName': 'P', 'restaurantImage': 'x.svg',
                'etaMinutes': 30, 'latitude': 8.3, 'longitude': 80.4, 'total': 1150,
                'lines': [{'dishId': 'd', 'name': 'Lime', 'qty': 2, 'price': 350, 'options': ''}],
                'placedAt': '2026-11-30T10:00:00.000Z', 'status': 'placed', 'paymentMethod': 'cash',
                'paymentStatus': 'cod', 'address': 'Here',
              },
            }),
            201,
          );
        }),
      );
      final order = await repository.place(cart: cart(), payment: PaymentMethod.cash, customer: MockData.customer);
      expect((order.id, order.accessToken, order.payment), ('YL-ABCDEFGH', 'abc', PaymentMethod.cash));
      expect((sent['items'] as List).single.keys, unorderedEquals(['dishId', 'qty', 'sizeId', 'addonIds', 'note']));
    });

    test('shows the server’s message, and a plain one when unreachable', () async {
      final refusing = ApiOrderRepository(
        'http://localhost:3000',
        client: MockClient((_) async => http.Response('{"error":"Prices have changed"}', 409)),
      );
      await expectLater(
        refusing.place(cart: cart(), payment: PaymentMethod.cash, customer: MockData.customer),
        throwsA(isA<OrderException>().having((e) => e.message, 'message', 'Prices have changed')),
      );
      final offline = ApiOrderRepository('http://localhost:3000', client: MockClient((_) async => throw Exception('no net')));
      await expectLater(
        offline.place(cart: cart(), payment: PaymentMethod.cash, customer: MockData.customer),
        throwsA(isA<OrderException>().having((e) => e.message, 'message', startsWith('Couldn’t reach'))),
      );
    });
  });

  test('a new order carries the session, and another device reads it with the session too', () async {
    final headers = <String?>[];
    final repository = ApiOrderRepository(
      'http://localhost:3000',
      client: MockClient((request) async {
        headers.add(request.headers['Authorization']);
        return http.Response('{"error":"stop here"}', 409);
      }),
    );
    final container = newContainer();
    fillCart(container);
    final cart = container.read(cartProvider);
    final fromServer = await FakeOrders().place(cart: cart, payment: PaymentMethod.online, customer: MockData.customer);
    final elsewhere = Order.fromJson({...fromServer.toJson(), 'accessToken': null, 'checkoutUrl': null});
    for (final call in [
      () => repository.place(cart: cart, payment: PaymentMethod.cash, customer: MockData.customer, sessionToken: 'session'),
      () => repository.fetchOrder(elsewhere, sessionToken: 'session'),
      () => repository.fetchOrder(fromServer, sessionToken: 'session'),
    ]) {
      await expectLater(call(), throwsA(isA<OrderException>()));
    }
    expect(headers, ['Bearer session', 'Bearer session', 'Bearer token']);
  });

  testWidgets('the payment screen opens PayHere and polls until paid', (tester) async {
    final original = FlutterError.onError;
    FlutterError.onError = (d) {
      if (d.exceptionAsString().contains('google_fonts') || d.exceptionAsString().contains('GoogleFonts')) return;
      original?.call(d);
    };
    addTearDown(() => FlutterError.onError = original);

    final container = newContainer();
    fillCart(container);
    final order = await submit(container, PaymentMethod.online);
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp(
          theme: ThemeData(extensions: const [YLColors.dark]),
          home: PaymentView(order: order, pollEvery: const Duration(seconds: 1)),
        ),
      ),
    );
    expect(find.text('Payment pending'), findsOneWidget);

    await tester.tap(find.text('Open PayHere'));
    await tester.pump();
    expect(opened.single.toString(), order.checkoutUrl);

    orders.status = PaymentStatus.paid;
    await tester.pump(const Duration(seconds: 1));
    await tester.pump();
    expect(container.read(ordersProvider).first.paymentStatus, PaymentStatus.paid);
    await tester.pumpWidget(const SizedBox());
  });
}
