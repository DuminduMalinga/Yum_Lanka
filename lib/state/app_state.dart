import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:uuid/uuid.dart';

import '../data/account_repository.dart';
import '../data/auth_repository.dart';
import '../data/catalog.dart';
import '../data/catalog_repository.dart';
import '../data/location_service.dart';
import '../data/mock_data.dart';
import '../data/models.dart';
import '../data/order_repository.dart';
import '../data/sample_orders.dart';
import 'auth_state.dart';
import 'saved_state.dart';

/// Overridden in `main()` with the loaded instance.
final prefsProvider = Provider<SharedPreferences>((ref) => throw UnimplementedError('prefsProvider not overridden'));

const _uuid = Uuid();

// ---------------------------------------------------------------------------
// Settings: onboarding, login, theme
// ---------------------------------------------------------------------------

class Settings {
  const Settings({required this.onboardingSeen, required this.loggedIn, required this.darkMode});
  final bool onboardingSeen;
  final bool loggedIn;
  final bool darkMode;

  Settings copyWith({bool? onboardingSeen, bool? loggedIn, bool? darkMode}) => Settings(
    onboardingSeen: onboardingSeen ?? this.onboardingSeen,
    loggedIn: loggedIn ?? this.loggedIn,
    darkMode: darkMode ?? this.darkMode,
  );
}

class SettingsNotifier extends Notifier<Settings> {
  SharedPreferences get _p => ref.read(prefsProvider);

  @override
  Settings build() => Settings(
    onboardingSeen: _p.getBool('onboardingSeen') ?? false,
    loggedIn: _p.getBool('loggedIn') ?? false,
    darkMode: _p.getBool('darkMode') ?? true,
  );

  void finishOnboarding() {
    _p.setBool('onboardingSeen', true);
    state = state.copyWith(onboardingSeen: true);
  }

  void logIn() {
    _p.setBool('loggedIn', true);
    state = state.copyWith(loggedIn: true, onboardingSeen: true);
  }

  void logOut() {
    _p.setBool('loggedIn', false);
    state = state.copyWith(loggedIn: false);
  }

  void setDarkMode(bool on) {
    _p.setBool('darkMode', on);
    state = state.copyWith(darkMode: on);
  }
}

final settingsProvider = NotifierProvider<SettingsNotifier, Settings>(SettingsNotifier.new);

// ---------------------------------------------------------------------------
// Catalog: restaurants and menus
// ---------------------------------------------------------------------------

/// Set with `--dart-define=API_URL=http://localhost:3000`. Empty means the bundled sample data.
const apiUrl = String.fromEnvironment('API_URL');

final catalogRepositoryProvider = Provider<CatalogRepository>((ref) {
  if (apiUrl.isEmpty) return AssetCatalogRepository();
  final repository = ApiCatalogRepository(apiUrl);
  ref.onDispose(repository.close);
  return repository;
});

/// No automatic retry: a failure goes to the screen, which offers its own Retry button.
final catalogProvider = FutureProvider<Catalog>(
  (ref) => ref.watch(catalogRepositoryProvider).load(),
  retry: (retryCount, error) => null,
);

/// The chosen district, or null for the whole country. Persisted.
class DistrictNotifier extends Notifier<String?> {
  SharedPreferences get _p => ref.read(prefsProvider);

  @override
  String? build() => _p.getString('district');

  void select(String? district) {
    state = district;
    district == null ? _p.remove('district') : _p.setString('district', district);
  }
}

final districtProvider = NotifierProvider<DistrictNotifier, String?>(DistrictNotifier.new);

/// Overridden in tests so nothing asks a real phone for its location.
final locationServiceProvider = Provider<LocationService>((ref) => const GeolocatorLocationService());

/// Set right after someone logs in, so Home offers to use their location once. Home clears it.
final askLocationProvider = NotifierProvider<AskLocationNotifier, bool>(AskLocationNotifier.new);

class AskLocationNotifier extends Notifier<bool> {
  @override
  bool build() => false;

  /// Only if they haven't already answered the question.
  void request() => state = ref.read(prefsProvider).getString('locationChoice') == null;
  void clear() => state = false;
}

/// What the person chose when asked about location: 'allowed' or 'declined'. Null until asked.
final locationChoiceProvider = NotifierProvider<LocationChoiceNotifier, String?>(LocationChoiceNotifier.new);

class LocationChoiceNotifier extends Notifier<String?> {
  SharedPreferences get _p => ref.read(prefsProvider);

  @override
  String? build() => _p.getString('locationChoice');

  void set(String choice) {
    state = choice;
    _p.setString('locationChoice', choice);
  }
}

/// Restaurants in the chosen district. To reload, refresh or invalidate [catalogProvider].
final restaurantsProvider = Provider<AsyncValue<List<Restaurant>>>((ref) {
  final district = ref.watch(districtProvider);
  return ref
      .watch(catalogProvider)
      .whenData(
        (catalog) => district == null ? catalog.restaurants : catalog.restaurants.where((r) => r.district == district).toList(),
      );
});

// ---------------------------------------------------------------------------
// Favorites
// ---------------------------------------------------------------------------

/// With an account, favorites are saved on the server and copied here for offline use.
/// The heart changes at once and is put back if the server can't save it.
class FavoritesNotifier extends Notifier<List<String>> {
  late String _key;
  int _revision = 0;
  Future<void> _queue = Future.value();
  SharedPreferences get _p => ref.read(prefsProvider);

  @override
  List<String> build() {
    final userId = ref.watch(authProvider.select((user) => user?.id));
    _key = userId == null ? 'favoriteIds' : 'favoriteIds:$userId';
    if (userId != null && ref.watch(accountRepositoryProvider) != null) scheduleMicrotask(sync);
    // Demo mode starts with a few favorites; a new account starts with none.
    return _p.getStringList(_key) ?? (userId == null ? const ['nuga-gama', 'balaji-dosai', 'pedlars-inn-cafe'] : const []);
  }

  (AccountRepository, String)? get _remote {
    final repository = ref.read(accountRepositoryProvider);
    final token = ref.read(authProvider) == null ? null : ref.read(authProvider.notifier).token;
    return repository == null || token == null ? null : (repository, token);
  }

  Future<void> sync() async {
    if (!ref.mounted) return;
    final remote = _remote;
    if (remote == null) return;
    final key = _key, revision = _revision;
    try {
      final list = await remote.$1.favorites(remote.$2);
      if (ref.mounted && key == _key && revision == _revision) _save(list);
    } on AuthException catch (e) {
      if (e.unauthorized && ref.mounted) await ref.read(authProvider.notifier).verify();
    }
  }

  bool isFav(String id) => state.contains(id);

  Future<void> toggle(String id) => _setSaved(id, !state.contains(id));
  Future<void> remove(String id) => _setSaved(id, false);

  Future<void> _setSaved(String id, bool saved) {
    if (state.contains(id) == saved) return _queue;
    _revision++;
    _apply(id, saved);
    final remote = _remote;
    if (remote == null) return Future.value();
    final key = _key;
    // One request at a time, so quick taps reach the server in the order they were made.
    return _queue = _queue.then((_) async {
      try {
        await remote.$1.setFavorite(remote.$2, id, saved);
      } on AuthException catch (e) {
        if (!ref.mounted || key != _key) return;
        _apply(id, !saved);
        ref.read(syncProblemProvider.notifier).report('Couldn’t save your favorite. ${e.message}');
        if (e.unauthorized) await ref.read(authProvider.notifier).verify();
      }
    });
  }

  void _apply(String id, bool saved) {
    if (state.contains(id) != saved) _save(saved ? [...state, id] : [...state.where((x) => x != id)]);
  }

  void _save(List<String> next) {
    state = next;
    _p.setStringList(_key, next);
  }
}

final favoritesProvider = NotifierProvider<FavoritesNotifier, List<String>>(FavoritesNotifier.new);

// ---------------------------------------------------------------------------
// Cart
// ---------------------------------------------------------------------------

class CartState {
  const CartState({this.restaurant, this.items = const [], this.promoCode});

  /// A snapshot taken when the first item was added, so the cart restores offline.
  final Restaurant? restaurant;
  final List<CartItem> items;
  final String? promoCode;

  static const validCode = 'YUM20';

  bool get isEmpty => items.isEmpty;
  String? get restaurantId => restaurant?.id;
  int get count => items.fold(0, (t, i) => t + i.qty);
  int get subtotal => items.fold(0, (t, i) => t + i.lineTotal);
  int get deliveryFee => isEmpty ? 0 : (restaurant?.deliveryFee ?? 0);
  int get serviceFee => isEmpty ? 0 : MockData.serviceFee;
  int get discount => promoCode == validCode ? (subtotal * 0.2).round().clamp(0, 500) : 0;
  int get total => subtotal + deliveryFee + serviceFee - discount;

  CartState copyWith({Restaurant? restaurant, List<CartItem>? items, String? promoCode, bool clearPromo = false}) => CartState(
    restaurant: restaurant ?? this.restaurant,
    items: items ?? this.items,
    promoCode: clearPromo ? null : (promoCode ?? this.promoCode),
  );
}

class CartNotifier extends Notifier<CartState> {
  SharedPreferences get _p => ref.read(prefsProvider);

  @override
  CartState build() {
    // Whenever the menu is loaded or reloaded, bring the saved cart up to date with it.
    ref.listen(catalogProvider, (_, next) {
      if (next.hasValue) refreshPrices(next.requireValue);
    });
    final raw = _p.getString('cart');
    if (raw == null) return const CartState();
    try {
      final j = jsonDecode(raw) as Map<String, dynamic>;
      final items = (j['items'] as List).map((e) {
        final m = e as Map<String, dynamic>;
        final dish = Dish.fromJson(m['dish'] as Map<String, dynamic>);
        final sizeId = m['size'] as String?;
        final addonIds = (m['addons'] as List).cast<String>();
        return CartItem(
          key: m['key'] as String,
          dish: dish,
          qty: m['qty'] as int,
          size: sizeId == null ? null : dish.sizes.firstWhere((s) => s.id == sizeId),
          addons: dish.addons.where((a) => addonIds.contains(a.id)).toList(),
          note: m['note'] as String? ?? '',
        );
      }).toList();
      if (items.isEmpty) return const CartState();
      return CartState(
        restaurant: Restaurant.fromJson(j['restaurant'] as Map<String, dynamic>),
        items: items,
        promoCode: j['promo'] as String?,
      );
    } catch (_) {
      // Unreadable data, including carts saved in the old ids-only format.
      return const CartState();
    }
  }

  void _set(CartState next) {
    state = next;
    _p.setString(
      'cart',
      jsonEncode({
        'restaurant': next.restaurant?.toJson(),
        'promo': next.promoCode,
        'items': next.items.map((i) => i.toJson()).toList(),
      }),
    );
  }

  /// True when adding [dish] would replace a cart from another kitchen.
  bool conflictsWith(Dish dish) => !state.isEmpty && state.restaurantId != dish.restaurantId;

  void add(
    Restaurant restaurant,
    Dish dish, {
    int qty = 1,
    DishOption? size,
    List<DishOption> addons = const [],
    String note = '',
  }) {
    assert(dish.restaurantId == restaurant.id, '${dish.id} is not on the menu of ${restaurant.id}');
    final base = conflictsWith(dish) ? const CartState() : state;
    final addonIds = addons.map((a) => a.id).toSet();
    final idx = base.items.indexWhere(
      (i) =>
          i.dish.id == dish.id &&
          i.size?.id == size?.id &&
          i.note == note &&
          i.addons.map((a) => a.id).toSet().containsAll(addonIds) &&
          i.addons.length == addons.length,
    );
    final items = [...base.items];
    if (idx >= 0) {
      items[idx] = items[idx].copyWith(qty: items[idx].qty + qty);
    } else {
      items.add(CartItem(key: _uuid.v4(), dish: dish, qty: qty, size: size, addons: addons, note: note));
    }
    _set(base.copyWith(restaurant: restaurant, items: items));
  }

  void setQty(String key, int qty) {
    if (qty <= 0) return remove(key);
    _set(state.copyWith(items: [for (final i in state.items) i.key == key ? i.copyWith(qty: qty) : i]));
  }

  void remove(String key) {
    final items = state.items.where((i) => i.key != key).toList();
    _set(items.isEmpty ? const CartState() : state.copyWith(items: items));
  }

  /// Returns true if the code was valid.
  bool applyPromo(String code) {
    final ok = code.trim().toUpperCase() == CartState.validCode;
    _set(ok ? state.copyWith(promoCode: CartState.validCode) : state.copyWith(clearPromo: true));
    return ok;
  }

  void clear() => _set(const CartState());

  /// Re-prices the cart from the current menu: dishes that are gone, or whose size is gone,
  /// are removed, extras that are gone are dropped, and the rest take their current prices.
  /// Tells the user if the total changed or something was removed.
  void refreshPrices(Catalog catalog) {
    final before = state;
    if (before.isEmpty) return;
    var removed = 0;
    final items = <CartItem>[];
    for (final item in before.items) {
      final dish = catalog.dish(item.dish.id);
      final size = item.size == null ? null : dish?.sizes.where((s) => s.id == item.size!.id).firstOrNull;
      if (dish == null || (item.size != null && size == null)) {
        removed++;
        continue;
      }
      final addons = [for (final a in item.addons) ?dish.addons.where((x) => x.id == a.id).firstOrNull];
      items.add(CartItem(key: item.key, dish: dish, qty: item.qty, size: size, addons: addons, note: item.note));
    }
    final next = items.isEmpty
        ? const CartState()
        : CartState(
            restaurant: catalog.restaurant(before.restaurant!.id) ?? before.restaurant,
            items: items,
            promoCode: before.promoCode,
          );
    String fingerprint(CartState s) => jsonEncode([s.restaurant?.toJson(), for (final i in s.items) i.toJson()]);
    if (fingerprint(next) == fingerprint(before)) return;
    _set(next);
    if (removed > 0) {
      ref.read(syncProblemProvider.notifier).report('Some items are no longer on the menu and were removed from your cart.');
    } else if (next.total != before.total) {
      ref.read(syncProblemProvider.notifier).report('Prices in your cart were updated.');
    }
  }

  /// Re-adds the lines of a past order that are still on the menu, at current prices and
  /// in the first size. Returns the number of items added; at zero the cart is untouched.
  int reorder(Order order, Catalog catalog) {
    final restaurant = catalog.restaurant(order.restaurantId);
    final available = [
      for (final line in order.lines)
        if (catalog.dish(line.dishId) case final dish? when dish.restaurantId == order.restaurantId) (dish, line.qty),
    ];
    if (restaurant == null || available.isEmpty) return 0;
    _set(const CartState());
    for (final (dish, qty) in available) {
      add(restaurant, dish, qty: qty, size: dish.sizes.firstOrNull);
    }
    return available.fold(0, (total, line) => total + line.$2);
  }
}

final cartProvider = NotifierProvider<CartNotifier, CartState>(CartNotifier.new);

// ---------------------------------------------------------------------------
// Orders
// ---------------------------------------------------------------------------

/// Null without an API: orders then stay on this device and only cash is offered.
final orderRepositoryProvider = Provider<OrderRepository?>((ref) {
  if (apiUrl.isEmpty) return null;
  final repository = ApiOrderRepository(apiUrl);
  ref.onDispose(repository.close);
  return repository;
});

/// Opens a web page outside the app. A provider so tests don't launch a browser.
final openUrlProvider = Provider<Future<bool> Function(Uri)>(
  (ref) =>
      (uri) => launchUrl(uri, mode: LaunchMode.externalApplication),
);

class OrdersNotifier extends Notifier<List<Order>> {
  /// Each account keeps its own history on this device.
  late String _key;
  SharedPreferences get _p => ref.read(prefsProvider);

  @override
  List<Order> build() {
    final userId = ref.watch(authProvider.select((user) => user?.id));
    _key = userId == null ? 'orders' : 'orders:$userId';
    if (userId != null && ref.watch(accountRepositoryProvider) != null) scheduleMicrotask(sync);
    // Sample history is for demo mode only; a new account starts empty.
    List<Order> fallback() => userId == null ? sampleOrders() : [];
    final raw = _p.getString(_key);
    if (raw == null) return fallback();
    try {
      return [for (final o in jsonDecode(raw) as List) Order.fromJson(o as Map<String, dynamic>)];
    } catch (_) {
      return fallback();
    }
  }

  void _set(List<Order> next) {
    state = next;
    _p.setString(_key, jsonEncode([for (final o in next) o.toJson()]));
  }

  String? get _sessionToken => ref.read(authProvider) == null ? null : ref.read(authProvider.notifier).token;

  /// Brings in the account's order history from the server. Returns false if it couldn't.
  /// The server decides each order's status; this device keeps only what is its own, such as the order token.
  Future<bool> sync() async {
    if (!ref.mounted) return false;
    final repository = ref.read(accountRepositoryProvider);
    final token = _sessionToken;
    if (repository == null || token == null) return true;
    final key = _key;
    final List<Order> remote;
    try {
      remote = await repository.orders(token);
    } on AuthException catch (e) {
      if (e.unauthorized && ref.mounted) await ref.read(authProvider.notifier).verify();
      return false;
    }
    if (!ref.mounted || key != _key) return false;
    final local = {for (final o in state) o.id: o};
    final newlyPaid = <Order>[];
    final merged = [
      for (final order in remote)
        if (local.remove(order.id) case final mine?)
          mine.copyWith(status: order.status, paymentStatus: order.paymentStatus, statusChangedAt: order.statusChangedAt)
        else
          order,
    ];
    for (final order in merged) {
      final before = byId(order.id);
      if (before != null && before.awaitingPayment && order.paymentStatus == PaymentStatus.paid) newlyPaid.add(order);
    }
    // Anything only this device knows about, such as an order from before accounts kept history.
    _set([...merged, ...local.values]..sort((a, b) => b.placedAt.compareTo(a.placedAt)));
    newlyPaid.forEach(_clearCartIfPaidFor);
    return true;
  }

  /// A page where this order can be paid, or null if none can be had.
  Future<String?> paymentLink(String id) async {
    final repository = ref.read(orderRepositoryProvider);
    final order = byId(id);
    if (repository == null || order == null) return null;
    try {
      return await repository.paymentLink(order, sessionToken: _sessionToken);
    } on OrderException {
      return order.checkoutUrl;
    }
  }

  /// Places the cart. With an API the server prices and saves the order. A cash order empties
  /// the cart now; an online order keeps it until payment is confirmed.
  Future<Order> submit({required CartState cart, required PaymentMethod payment, DateTime? scheduledFor}) async {
    final repository = ref.read(orderRepositoryProvider);
    if (repository == null) {
      if (payment == PaymentMethod.online) throw const OrderException('Online payment needs the YumLanka server');
      final order = place(cart: cart, payment: payment, scheduledFor: scheduledFor);
      ref.read(cartProvider.notifier).clear();
      return order;
    }
    final token = _sessionToken;
    final Order order;
    try {
      order = await repository.place(
        cart: cart,
        payment: payment,
        customer: ref.read(accountProvider),
        sessionToken: token,
        scheduledFor: scheduledFor,
      );
    } on OrderException {
      // If the session has ended, this signs out.
      if (token != null) await ref.read(authProvider.notifier).verify();
      rethrow;
    }
    _set([order, ...state]);
    if (payment == PaymentMethod.cash) ref.read(cartProvider.notifier).clear();
    return order;
  }

  /// Asks the server whether an online order has been paid.
  Future<void> refreshPayment(String id) => refresh(id);

  /// Asks the server how an order stands now: its payment and where it is in the kitchen.
  /// Without a server the order is simulated on this device instead, so there is nothing to ask.
  Future<void> refresh(String id) async {
    final repository = ref.read(orderRepositoryProvider);
    final order = byId(id);
    if (repository == null || order == null) return;
    final fresh = await repository.fetchOrder(order, sessionToken: _sessionToken);
    final now = byId(id);
    if (!ref.mounted || now == null) return;
    final unchanged =
        fresh.status == now.status &&
        fresh.paymentStatus == now.paymentStatus &&
        fresh.statusChangedAt == now.statusChangedAt &&
        fresh.riderLatitude == now.riderLatitude &&
        fresh.riderLongitude == now.riderLongitude;
    if (unchanged) return;
    _set([
      for (final o in state)
        if (o.id == id)
          o.copyWith(
            status: fresh.status,
            paymentStatus: fresh.paymentStatus,
            statusChangedAt: fresh.statusChangedAt,
            riderLatitude: fresh.riderLatitude,
            riderLongitude: fresh.riderLongitude,
            riderAt: fresh.riderAt,
          )
        else
          o,
    ]);
    if (order.awaitingPayment && fresh.paymentStatus == PaymentStatus.paid) _clearCartIfPaidFor(order);
  }

  /// Whether the kitchen, not this device, decides how far this order has got.
  bool get followsServer => ref.read(orderRepositoryProvider) != null;

  /// Leaves the cart alone if it has been changed since the order was placed.
  void _clearCartIfPaidFor(Order order) {
    final cart = ref.read(cartProvider);
    final inCart = [for (final i in cart.items) '${i.dish.id} ${i.qty} ${i.unitPrice}']..sort();
    final ordered = [for (final l in order.lines) '${l.dishId} ${l.qty} ${l.price}']..sort();
    if (cart.restaurantId == order.restaurantId && listEquals(inCart, ordered)) ref.read(cartProvider.notifier).clear();
  }

  Order place({required CartState cart, required PaymentMethod payment, DateTime? scheduledFor}) {
    final digits = _uuid.v4().replaceAll(RegExp(r'[^0-9]'), '');
    final id = 'YL-${digits.padRight(5, '7').substring(0, 5)}';
    final kitchen = cart.restaurant!;
    final order = Order(
      id: id,
      restaurantId: kitchen.id,
      restaurantName: kitchen.name,
      restaurantImage: kitchen.image,
      etaMinutes: kitchen.etaMinutes,
      latitude: kitchen.latitude,
      longitude: kitchen.longitude,
      lines: [for (final i in cart.items) OrderLine(dishId: i.dish.id, name: i.dish.name, qty: i.qty, price: i.unitPrice)],
      total: cart.total,
      placedAt: DateTime.now(),
      status: OrderStatus.placed,
      payment: payment,
      address: ref.read(accountProvider).address,
      scheduledFor: scheduledFor,
    );
    _set([order, ...state]);
    return order;
  }

  /// Cancels an order the kitchen hasn't started on. With a server it decides, and may refuse by
  /// throwing an [OrderException]; without one the order is only a demo, so it is cancelled here.
  Future<void> cancel(String id) async {
    final order = byId(id);
    if (order == null) return;
    final repository = ref.read(orderRepositoryProvider);
    final result = repository == null
        ? order.copyWith(status: OrderStatus.cancelled)
        : await repository.cancelOrder(order, sessionToken: _sessionToken);
    if (!ref.mounted) return;
    _set([
      for (final o in state)
        if (o.id == id) o.copyWith(status: result.status, statusChangedAt: result.statusChangedAt) else o,
    ]);
  }

  void setStatus(String id, OrderStatus status) {
    _set([for (final o in state) o.id == id ? o.copyWith(status: status) : o]);
  }

  Order? byId(String id) {
    for (final o in state) {
      if (o.id == id) return o;
    }
    return null;
  }
}

final ordersProvider = NotifierProvider<OrdersNotifier, List<Order>>(OrdersNotifier.new);
