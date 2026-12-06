import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:yum_lanka/data/catalog.dart';
import 'package:yum_lanka/data/models.dart';
import 'package:yum_lanka/state/app_state.dart';

import 'support/fixture.dart';

const _paradise = 'little-paradise-anuradhapura';

void main() {
  late ProviderContainer container;
  late SharedPreferences prefs;
  late FixtureCatalogRepository repository;

  ProviderContainer newContainer() => ProviderContainer(
    overrides: [prefsProvider.overrideWithValue(prefs), catalogRepositoryProvider.overrideWithValue(repository)],
  );

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    prefs = await SharedPreferences.getInstance();
    repository = FixtureCatalogRepository();
    container = newContainer();
  });

  tearDown(() => container.dispose());

  void add(String dishId, {int qty = 1}) {
    final dish = dishById(dishId);
    container.read(cartProvider.notifier).add(restaurantById(dish.restaurantId), dish, qty: qty);
  }

  Order pastOrder(List<String> dishIds) => Order(
    id: 'YL-1',
    restaurantId: _paradise,
    restaurantName: 'Little Paradise Restaurant',
    restaurantImage: restaurantById(_paradise).image,
    etaMinutes: 30,
    lines: [for (final id in dishIds) OrderLine(dishId: id, name: id, qty: 2, price: 100)],
    total: 100,
    placedAt: DateTime(2026),
    status: OrderStatus.delivered,
    payment: PaymentMethod.cash,
    address: 'Home',
  );

  test('cart totals with promo, delivery and service fee', () {
    final cart = container.read(cartProvider.notifier);
    final kottu = dishById('$_paradise--cheese-kottu');
    cart.add(restaurantById(_paradise), kottu, size: kottu.sizes.first, addons: [kottu.addons.first]); // 1670 + 250
    add('$_paradise--lime-juice', qty: 2); // 700
    var s = container.read(cartProvider);
    final fees = restaurantById(_paradise).deliveryFee + 250;
    expect(s.subtotal, 2620);
    expect(s.count, 3);
    expect(s.total, 2620 + fees);

    expect(cart.applyPromo('yum20'), isTrue);
    s = container.read(cartProvider);
    expect(s.discount, 500); // 20% capped at Rs 500
    expect(cart.applyPromo('NOPE'), isFalse);
    expect(container.read(cartProvider).discount, 0);
  });

  test('adding from another kitchen is flagged and replaces the cart', () {
    add('$_paradise--lime-juice');
    final dosa = dishById('balaji-dosai--plain-dosa');
    expect(container.read(cartProvider.notifier).conflictsWith(dosa), isTrue);
    add(dosa.id);
    final s = container.read(cartProvider);
    expect(s.restaurantId, 'balaji-dosai');
    expect(s.items.length, 1);
  });

  test('a placed order keeps the restaurant details', () {
    add('$_paradise--lime-juice');
    final order = container.read(ordersProvider.notifier).place(cart: container.read(cartProvider), payment: PaymentMethod.cash);
    expect(order.status.isActive, isTrue);
    expect(order.restaurantName, 'Little Paradise Restaurant');
    expect(order.latitude, restaurantById(_paradise).latitude);
    expect(container.read(ordersProvider).first.id, order.id);
  });

  test('a saved cart restores while the catalog is unreachable', () {
    final kottu = dishById('$_paradise--cheese-kottu');
    container
        .read(cartProvider.notifier)
        .add(restaurantById(_paradise), kottu, qty: 2, size: kottu.sizes.last, addons: [kottu.addons.last], note: 'No leeks');
    final before = container.read(cartProvider);

    repository.offline = true;
    container.dispose();
    container = newContainer();
    final restored = container.read(cartProvider);

    expect(restored.restaurant?.name, before.restaurant?.name);
    expect(restored.total, before.total);
    expect(restored.items.single.optionsLabel, before.items.single.optionsLabel);
  });

  test('a cart saved in the old format is dropped', () async {
    await prefs.setString(
      'cart',
      '{"restaurantId":"colombo-kottu","items":[{"key":"1","dish":"ck-faluda","qty":1,"size":null,"addons":[]}]}',
    );
    expect(container.read(cartProvider).isEmpty, isTrue);
  });

  test('reorder skips dishes that are gone', () {
    final cart = container.read(cartProvider.notifier);
    final added = cart.reorder(pastOrder(['$_paradise--lime-juice', '$_paradise--removed']), sampleCatalog);
    expect(added, 2);
    expect(container.read(cartProvider).items.single.dish.id, '$_paradise--lime-juice');
  });

  test('reorder leaves the cart alone when nothing is available', () {
    add('balaji-dosai--plain-dosa');
    final cart = container.read(cartProvider.notifier);
    expect(cart.reorder(pastOrder(['$_paradise--removed']), sampleCatalog), 0);
    expect(cart.reorder(pastOrder(['$_paradise--lime-juice']), Catalog(restaurants: const [], dishes: const [])), 0);
    expect(container.read(cartProvider).restaurantId, 'balaji-dosai');
  });

  test('sample orders and default favorites point at real entries', () {
    for (final order in container.read(ordersProvider)) {
      expect(sampleCatalog.restaurant(order.restaurantId)?.name, order.restaurantName);
      for (final line in order.lines) {
        final dish = sampleCatalog.dish(line.dishId);
        expect((dish?.name, dish?.price), (line.name, line.price), reason: line.dishId);
      }
    }
    for (final id in container.read(favoritesProvider)) {
      expect(sampleCatalog.restaurant(id), isNotNull, reason: id);
    }
  });

  test('choosing a district filters restaurants and is remembered', () async {
    await container.read(catalogProvider.future);
    expect(container.read(restaurantsProvider).value, hasLength(100));
    container.read(districtProvider.notifier).select('Kandy');
    final kandy = container.read(restaurantsProvider).value!;
    expect(kandy, hasLength(4));
    expect(kandy.map((r) => r.district).toSet(), {'Kandy'});
    expect(kandy.map((r) => r.id), contains('balaji-dosai'));
    expect(prefs.getString('district'), 'Kandy');
    container.read(districtProvider.notifier).select(null);
    expect(container.read(restaurantsProvider).value, hasLength(100));
  });
}
