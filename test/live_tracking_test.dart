import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:yum_lanka/core/theme/app_theme.dart';
import 'package:yum_lanka/data/models.dart';
import 'package:yum_lanka/data/order_repository.dart';
import 'package:yum_lanka/features/tracking/tracking_screen.dart';
import 'package:yum_lanka/state/app_state.dart';

import 'support/fixture.dart';

const _paradise = 'little-paradise-anuradhapura';

/// A kitchen that moves the order when the test says so.
class FakeKitchen implements OrderRepository {
  OrderStatus status = OrderStatus.placed;
  DateTime? changedAt;
  double? riderLat;
  double? riderLng;
  var asked = 0;

  @override
  Future<Order> place({
    required CartState cart,
    required PaymentMethod payment,
    required Customer customer,
    String? sessionToken,
    DateTime? scheduledFor,
  }) async => Order(
    id: 'YL-LIVE0001',
    restaurantId: cart.restaurantId!,
    restaurantName: cart.restaurant!.name,
    restaurantImage: cart.restaurant!.image,
    etaMinutes: 30,
    lines: const [],
    total: cart.total,
    placedAt: DateTime.now(),
    status: OrderStatus.placed,
    payment: payment,
    paymentStatus: PaymentStatus.cod,
    address: 'Test',
    accessToken: 'token',
  );

  @override
  Future<Order> fetchOrder(Order order, {String? sessionToken}) async {
    asked++;
    return order.copyWith(
      status: status,
      statusChangedAt: changedAt,
      riderLatitude: riderLat,
      riderLongitude: riderLng,
      riderAt: riderLat == null ? null : DateTime.now(),
    );
  }

  @override
  Future<String> paymentLink(Order order, {String? sessionToken}) async => throw UnimplementedError();

  @override
  Future<Order> cancelOrder(Order order, {String? sessionToken}) async {
    if (status != OrderStatus.placed) {
      throw const OrderException('The kitchen has already started on this order, so it can’t be cancelled here.', code: 'started');
    }
    status = OrderStatus.cancelled;
    return order.copyWith(status: OrderStatus.cancelled);
  }
}

void main() {
  GoogleFonts.config.allowRuntimeFetching = false;
  late SharedPreferences prefs;
  late FakeKitchen kitchen;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    prefs = await SharedPreferences.getInstance();
    kitchen = FakeKitchen();
  });

  Future<(ProviderContainer, Order)> placed() async {
    final container = ProviderContainer(
      overrides: [prefsProvider.overrideWithValue(prefs), orderRepositoryProvider.overrideWithValue(kitchen)],
    );
    addTearDown(container.dispose);
    final dish = dishById('$_paradise--lime-juice');
    container.read(cartProvider.notifier).add(restaurantById(_paradise), dish);
    final order = await container.read(ordersProvider.notifier).submit(cart: container.read(cartProvider), payment: PaymentMethod.cash);
    return (container, order);
  }

  test('an order takes the status the kitchen gives it, and when it changed', () async {
    final (container, order) = await placed();
    final sent = DateTime.now().subtract(const Duration(minutes: 3));
    kitchen
      ..status = OrderStatus.onTheWay
      ..changedAt = sent;
    await container.read(ordersProvider.notifier).refresh(order.id);
    final now = container.read(ordersProvider).first;
    expect((now.status, now.statusChangedAt), (OrderStatus.onTheWay, sent));
    expect(now.accessToken, 'token'); // what only this device has is kept
    expect(Order.fromJson(now.toJson()).statusChangedAt?.toUtc(), sent.toUtc());
  });

  test('the rider position follows what the kitchen server sends, and is never saved on the device', () async {
    final (container, order) = await placed();
    kitchen
      ..status = OrderStatus.onTheWay
      ..changedAt = DateTime.now()
      ..riderLat = 6.93
      ..riderLng = 79.85;
    await container.read(ordersProvider.notifier).refresh(order.id);
    var now = container.read(ordersProvider).first;
    expect((now.riderLatitude, now.riderLongitude), (6.93, 79.85));
    expect(now.toJson().containsKey('riderLatitude'), isFalse);

    kitchen.riderLat = null; // the server stopped sending it: delivered, or the page stopped sharing
    kitchen.riderLng = null;
    await container.read(ordersProvider.notifier).refresh(order.id);
    now = container.read(ordersProvider).first;
    expect((now.riderLatitude, now.riderLongitude, now.riderAt), (null, null, null));
  });

  test('an order from the server carries the rider position when there is one', () {
    final json = {
      'id': 'YL-LIVE0001', 'restaurantId': _paradise, 'restaurantName': 'P', 'restaurantImage': 'x.svg',
      'etaMinutes': 30, 'total': 100, 'lines': [], 'placedAt': '2026-12-02T10:00:00.000Z',
      'status': 'onTheWay', 'paymentMethod': 'cash', 'paymentStatus': 'cod', 'address': 'Here',
    };
    expect(Order.fromJson(json).riderLatitude, isNull);
    final live = Order.fromJson({...json, 'riderLatitude': 6.93, 'riderLongitude': 79.85, 'riderAt': '2026-12-02T10:06:00.000Z'});
    expect((live.riderLatitude, live.riderLongitude, live.riderAt?.toUtc()), (6.93, 79.85, DateTime.utc(2026, 12, 2, 10, 6)));
  });

  test('an order can be cancelled until the kitchen starts on it, and the server has the last word', () async {
    final (container, order) = await placed();
    await container.read(ordersProvider.notifier).cancel(order.id);
    expect(container.read(ordersProvider).first.status, OrderStatus.cancelled);

    kitchen.status = OrderStatus.preparing; // the kitchen got there first
    final (second, late) = await placed();
    await expectLater(
      second.read(ordersProvider.notifier).cancel(late.id),
      throwsA(isA<OrderException>().having((e) => e.code, 'code', 'started')),
    );
    expect(second.read(ordersProvider).first.status, OrderStatus.placed, reason: 'a refused cancel changes nothing here');
  });

  test('without a server nothing is asked, because the order is simulated here', () async {
    SharedPreferences.setMockInitialValues({});
    final container = ProviderContainer(overrides: [prefsProvider.overrideWithValue(await SharedPreferences.getInstance())]);
    addTearDown(container.dispose);
    final notifier = container.read(ordersProvider.notifier);
    expect(notifier.followsServer, isFalse);
    await notifier.refresh(container.read(ordersProvider).first.id);
  });

  test('the API client reads the order and when its status changed', () async {
    final repository = ApiOrderRepository(
      'http://localhost:3000',
      client: MockClient((request) async {
        expect(request.headers['Authorization'], 'Bearer token');
        return http.Response(
          jsonEncode({
            'order': {
              'id': 'YL-LIVE0001', 'restaurantId': _paradise, 'restaurantName': 'P', 'restaurantImage': 'x.svg',
              'etaMinutes': 30, 'total': 100, 'lines': [], 'placedAt': '2026-12-02T10:00:00.000Z',
              'status': 'preparing', 'paymentMethod': 'cash', 'paymentStatus': 'cod', 'address': 'Here',
              'statusChangedAt': '2026-12-02T10:05:00.000Z',
            },
          }),
          200,
        );
      }),
    );
    final (_, order) = await placed();
    final fresh = await repository.fetchOrder(order);
    expect((fresh.status, fresh.statusChangedAt?.toUtc()), (OrderStatus.preparing, DateTime.utc(2026, 12, 2, 10, 5)));
  });

  testWidgets('the tracking screen follows the kitchen and runs no timer of its own', (tester) async {
    final original = FlutterError.onError;
    FlutterError.onError = (d) {
      final text = d.exceptionAsString();
      // The test font is wider than the real one, so a long button label can "overflow" only here.
      if (text.contains('google_fonts') || text.contains('GoogleFonts') || text.contains('NetworkImage')) return;
      if (text.contains('overflowed') || text.contains('OpenStreetMap') || text.contains('tile')) return;
      original?.call(d);
    };
    addTearDown(() => FlutterError.onError = original);
    tester.view.physicalSize = const Size(390 * 3, 844 * 3);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);

    final (container, order) = await placed();
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp(theme: AppTheme.dark, home: TrackingScreen(orderId: order.id)),
      ),
    );
    await tester.pump(const Duration(seconds: 1));
    expect(find.text('We’ve received your order'), findsOneWidget);

    // The simulation would have moved it on after 4 and 8 seconds. It must not.
    await tester.pump(const Duration(seconds: 12));
    expect(find.text('We’ve received your order'), findsOneWidget);
    expect(kitchen.asked, greaterThan(1));

    kitchen.status = OrderStatus.preparing;
    await tester.pump(const Duration(seconds: 5));
    expect(find.text('The kitchen is preparing your food'), findsOneWidget);

    kitchen
      ..status = OrderStatus.onTheWay
      ..changedAt = DateTime.now().subtract(const Duration(minutes: 2));
    await tester.pump(const Duration(seconds: 5));
    expect(find.text('Your food is on its way to you'), findsOneWidget);
    // Two minutes into a twelve-minute ride: about ten minutes left.
    expect(find.textContaining(RegExp(r'^(10|11) min$')), findsOneWidget);
    expect(find.textContaining('Kasun'), findsNothing); // there is no made-up rider

    // On the way but no position shared yet: say so, and show no rider on the map.
    expect(find.text('Your rider'), findsNothing);
    expect(find.textContaining('live location isn’t available'), findsOneWidget);

    kitchen
      ..riderLat = 6.93
      ..riderLng = 79.85;
    await tester.pump(const Duration(seconds: 5));
    await tester.pump(const Duration(seconds: 3)); // the marker glides to its place
    expect(find.text('Your rider'), findsOneWidget);
    expect(find.textContaining('live location isn’t available'), findsNothing);

    kitchen.status = OrderStatus.delivered;
    kitchen.riderLat = null;
    kitchen.riderLng = null;
    await tester.pump(const Duration(seconds: 5));
    expect(find.text('Your food has arrived'), findsOneWidget);
    expect(find.text('Your rider'), findsNothing);

    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 1));
  });
}
