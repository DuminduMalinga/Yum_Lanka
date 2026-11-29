import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:yum_lanka/core/router/app_router.dart';
import 'package:yum_lanka/data/mock_data.dart';
import 'package:yum_lanka/data/models.dart';
import 'package:yum_lanka/main.dart';
import 'package:yum_lanka/state/app_state.dart';

/// Renders every screen at phone size in both themes and fails on any
/// layout overflow or build exception.
void main() {
  GoogleFonts.config.allowRuntimeFetching = false;

  Future<ProviderContainer> boot(WidgetTester tester, {bool dark = true}) async {
    tester.view.physicalSize = const Size(390 * 3, 844 * 3);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    SharedPreferences.setMockInitialValues({'loggedIn': true, 'onboardingSeen': true, 'darkMode': dark});
    final prefs = await SharedPreferences.getInstance();
    final container = ProviderContainer(overrides: [prefsProvider.overrideWithValue(prefs)]);
    addTearDown(container.dispose);
    await tester.pumpWidget(UncontrolledProviderScope(container: container, child: const YumLankaApp()));
    return container;
  }

  Future<void> visit(WidgetTester tester, String route) async {
    appRouter.go(route);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 600));
    await tester.pump(const Duration(seconds: 2));
  }

  for (final dark in [true, false]) {
    testWidgets('all screens render (${dark ? 'dark' : 'light'})', (tester) async {
      // Font loading failures are expected offline in tests; ignore only those.
      final original = FlutterError.onError;
      FlutterError.onError = (d) {
        if (d.exceptionAsString().contains('GoogleFonts') || d.exceptionAsString().contains('google_fonts')) return;
        original?.call(d);
      };
      addTearDown(() => FlutterError.onError = original);

      final container = await boot(tester, dark: dark);
      await tester.pump(const Duration(seconds: 3)); // splash → home

      for (final route in [
        Routes.onboarding,
        Routes.login,
        Routes.home,
        Routes.restaurants,
        '${Routes.restaurants}?filters=1',
        Routes.restaurant('colombo-kottu'),
        Routes.favorites,
        Routes.orders,
        Routes.profile,
        Routes.cart,
      ]) {
        await visit(tester, route);
      }

      // Fill the cart and walk the order flow.
      final kottu = MockData.dish('ck-cheese-kottu');
      final kitchen = MockData.restaurant('colombo-kottu');
      container.read(cartProvider.notifier).add(kitchen, kottu, size: kottu.sizes.first, addons: [kottu.addons.first]);
      container.read(cartProvider.notifier).add(kitchen, MockData.dish('ck-faluda'), qty: 2);
      await visit(tester, Routes.cart);
      await visit(tester, Routes.checkout);
      final order = container.read(ordersProvider.notifier).place(cart: container.read(cartProvider), payment: PaymentMethod.cash);
      await visit(tester, Routes.confirmed(order.id));
      await visit(tester, Routes.tracking(order.id));
      await tester.pump(const Duration(seconds: 10));

      // Dish sheet.
      await visit(tester, Routes.restaurant('colombo-kottu'));
      await tester.tap(find.text('Cheese Chicken Kottu').first);
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      expect(find.text('Add to cart'), findsOneWidget);

      appRouter.go(Routes.home);
      await tester.pump(const Duration(seconds: 2));
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(seconds: 1));
    });
  }
}
