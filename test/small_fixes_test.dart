import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:yum_lanka/core/theme/app_colors.dart';
import 'package:yum_lanka/core/utils/format.dart';
import 'package:yum_lanka/data/catalog.dart';
import 'package:yum_lanka/data/mock_data.dart';
import 'package:yum_lanka/data/models.dart';
import 'package:yum_lanka/data/order_repository.dart';
import 'package:yum_lanka/features/tracking/tracking_screen.dart';
import 'package:yum_lanka/state/app_state.dart';
import 'package:yum_lanka/state/saved_state.dart';

import 'support/fixture.dart';

const _paradise = 'little-paradise-anuradhapura';

/// The sample catalog with changes, as if the menu had been edited on the server.
Catalog changedCatalog({int priceChange = 0, Set<String> remove = const {}, int deliveryFee = 0}) {
  final json = jsonDecode(jsonEncode({
    'restaurants': [
      for (final r in sampleCatalog.restaurants)
        {
          ...r.toJson(),
          if (r.id == _paradise) 'deliveryFee': r.deliveryFee + deliveryFee,
          'menu': [
            for (final d in sampleCatalog.menuFor(r.id))
              if (!remove.contains(d.id)) {...d.toJson(), 'price': d.price + (r.id == _paradise ? priceChange : 0)},
          ],
        },
    ],
  })) as Map<String, dynamic>;
  return Catalog.fromJson(json);
}

void main() {
  GoogleFonts.config.allowRuntimeFetching = false;
  late SharedPreferences prefs;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    prefs = await SharedPreferences.getInstance();
  });

  ProviderContainer newContainer([Catalog? catalog]) {
    final container = ProviderContainer(
      overrides: [
        prefsProvider.overrideWithValue(prefs),
        catalogRepositoryProvider.overrideWithValue(FixtureCatalogRepository(catalog)),
      ],
    );
    addTearDown(container.dispose);
    return container;
  }

  void fill(ProviderContainer c, {String dish = 'lime-juice', int qty = 2}) {
    final d = dishById('$_paradise--$dish');
    c.read(cartProvider.notifier).add(restaurantById(_paradise), d, qty: qty, size: d.sizes.firstOrNull);
  }

  group('wording and display', () {
    test('zero is written as a plain zero, even negative zero', () {
      expect(rs(0), 'Rs 0');
      expect(rs(-0.0), 'Rs 0');
      expect(rs(1250), 'Rs 1,250');
      expect(rs(-0.0 * 5), 'Rs 0');
    });

    test('one item is singular', () {
      expect([itemCount(1), itemCount(2), itemCount(0)], ['1 item', '2 items', '0 items']);
    });
  });

  group('the cart follows the menu', () {
    test('a changed price is picked up, with a notice', () {
      final c = newContainer();
      fill(c);
      c.read(cartProvider.notifier).refreshPrices(changedCatalog(priceChange: 100));
      expect(c.read(cartProvider).subtotal, (350 + 100) * 2);
      expect(c.read(syncProblemProvider)?.message, 'Prices in your cart were updated.');
    });

    test('a removed dish or size is taken out, with a notice', () {
      final c = newContainer();
      fill(c);
      fill(c, dish: 'chicken-rice', qty: 1);
      c.read(cartProvider.notifier).refreshPrices(changedCatalog(remove: {'$_paradise--lime-juice'}));
      expect(c.read(cartProvider).items.map((i) => i.dish.id), ['$_paradise--chicken-rice']);
      expect(c.read(syncProblemProvider)?.message, contains('no longer on the menu'));
    });

    test('a cart with nothing left is emptied', () {
      final c = newContainer();
      fill(c);
      c.read(cartProvider.notifier).refreshPrices(changedCatalog(remove: {'$_paradise--lime-juice'}));
      expect(c.read(cartProvider).isEmpty, isTrue);
    });

    test('a new delivery fee is used for the total', () {
      final c = newContainer();
      fill(c);
      final before = c.read(cartProvider).total;
      c.read(cartProvider.notifier).refreshPrices(changedCatalog(deliveryFee: 50));
      expect(c.read(cartProvider).total, before + 50);
    });

    test('an unchanged menu changes nothing and says nothing', () {
      final c = newContainer();
      fill(c);
      final before = c.read(cartProvider).total;
      c.read(cartProvider.notifier).refreshPrices(sampleCatalog);
      expect(c.read(cartProvider).total, before);
      expect(c.read(syncProblemProvider), isNull);
    });

    test('a saved cart is updated when the menu loads after a restart', () async {
      fill(newContainer());
      final restarted = newContainer(changedCatalog(priceChange: 200));
      expect(restarted.read(cartProvider).subtotal, 700); // the old price, until the menu arrives
      await restarted.read(catalogProvider.future);
      await Future<void>.delayed(Duration.zero);
      expect(restarted.read(cartProvider).subtotal, (350 + 200) * 2);
    });
  });

  group('scheduled delivery', () {
    test('is kept on the order and survives a restart', () async {
      final c = newContainer();
      fill(c);
      final when = DateTime.now().add(const Duration(hours: 2));
      final order = await c.read(ordersProvider.notifier).submit(
        cart: c.read(cartProvider),
        payment: PaymentMethod.cash,
        scheduledFor: when,
      );
      expect(order.scheduledFor, when);
      final restored = newContainer().read(ordersProvider).first;
      expect(restored.scheduledFor?.toUtc(), when.toUtc());
      expect(Order.fromJson(restored.toJson()).scheduledFor?.toUtc(), when.toUtc());
    });

    test('is sent to the server in UTC, and an out-of-date cart is recognised', () async {
      final bodies = <Map<String, dynamic>>[];
      final repository = ApiOrderRepository(
        'http://localhost:3000',
        client: MockClient((request) async {
          bodies.add(jsonDecode(request.body) as Map<String, dynamic>);
          return http.Response('{"error":"Prices have changed","code":"cart_outdated"}', 409);
        }),
      );
      final c = newContainer();
      fill(c);
      final when = DateTime.utc(2026, 12, 3, 13, 30);
      await expectLater(
        repository.place(cart: c.read(cartProvider), payment: PaymentMethod.cash, customer: MockData.customer, scheduledFor: when),
        throwsA(isA<OrderException>().having((e) => e.cartOutdated, 'cartOutdated', isTrue)),
      );
      expect(bodies.single['scheduledFor'], '2026-12-03T13:30:00.000Z');
      await expectLater(
        repository.place(cart: c.read(cartProvider), payment: PaymentMethod.cash, customer: MockData.customer),
        throwsA(isA<OrderException>()),
      );
      expect(bodies.last.containsKey('scheduledFor'), isFalse);
    });
  });

  testWidgets('a cancelled order is shown as cancelled, not delivered', (tester) async {
    final original = FlutterError.onError;
    FlutterError.onError = (d) {
      final text = d.exceptionAsString();
      if (text.contains('google_fonts') || text.contains('GoogleFonts') || text.contains('NetworkImage')) return;
      original?.call(d);
    };
    addTearDown(() => FlutterError.onError = original);
    tester.view.physicalSize = const Size(390 * 3, 844 * 3);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);

    final container = newContainer();
    final cancelled = container.read(ordersProvider).firstWhere((o) => o.status == OrderStatus.cancelled);
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp(
          theme: ThemeData(extensions: const [YLColors.dark]),
          home: TrackingScreen(orderId: cancelled.id),
        ),
      ),
    );
    await tester.pump(const Duration(seconds: 2));
    expect(find.text('This order was cancelled'), findsOneWidget);
    expect(find.text('Cancelled'), findsOneWidget);
    expect(find.text('Your food has arrived'), findsNothing);
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 1));
  });
}
