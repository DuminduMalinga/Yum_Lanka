import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:yum_lanka/data/mock_data.dart';
import 'package:yum_lanka/data/models.dart';
import 'package:yum_lanka/state/app_state.dart';

void main() {
  late ProviderContainer container;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    container = ProviderContainer(overrides: [prefsProvider.overrideWithValue(prefs)]);
  });

  tearDown(() => container.dispose());

  test('cart totals with promo, delivery and service fee', () {
    final cart = container.read(cartProvider.notifier);
    final kottu = MockData.dish('ck-cheese-kottu');
    cart.add(kottu, size: kottu.sizes.first, addons: [kottu.addons.first]); // 1650 + 250
    cart.add(MockData.dish('ck-faluda'), qty: 2); // 1300
    var s = container.read(cartProvider);
    expect(s.subtotal, 3200);
    expect(s.count, 3);
    expect(s.total, 3200 + 150 + 250);

    expect(cart.applyPromo('yum20'), isTrue);
    s = container.read(cartProvider);
    expect(s.discount, 500); // 20% capped at Rs 500
    expect(cart.applyPromo('NOPE'), isFalse);
    expect(container.read(cartProvider).discount, 0);
  });

  test('adding from another kitchen is flagged and replaces the cart', () {
    final cart = container.read(cartProvider.notifier);
    cart.add(MockData.dish('ck-faluda'));
    final hopper = MockData.dish('ap-egg-hoppers');
    expect(cart.conflictsWith(hopper), isTrue);
    cart.add(hopper);
    final s = container.read(cartProvider);
    expect(s.restaurantId, 'appa-co');
    expect(s.items.length, 1);
  });

  test('placing an order clears nothing by itself and adds an active order', () {
    final cart = container.read(cartProvider.notifier);
    cart.add(MockData.dish('ck-faluda'));
    final order = container.read(ordersProvider.notifier).place(cart: container.read(cartProvider), payment: PaymentMethod.cash);
    expect(order.status.isActive, isTrue);
    expect(container.read(ordersProvider).first.id, order.id);
  });
}
