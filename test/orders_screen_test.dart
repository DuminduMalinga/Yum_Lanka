import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:yum_lanka/core/theme/app_theme.dart';
import 'package:yum_lanka/data/models.dart';
import 'package:yum_lanka/features/orders/orders_screen.dart';
import 'package:yum_lanka/state/app_state.dart';

import 'support/fixture.dart';

void main() {
  GoogleFonts.config.allowRuntimeFetching = false;

  testWidgets('an active order shows on the Orders screen with a Track button', (tester) async {
    final original = FlutterError.onError;
    var layoutErrors = 0;
    FlutterError.onError = (d) {
      final text = d.exceptionAsString();
      if (text.contains('google_fonts') || text.contains('GoogleFonts') || text.contains('NetworkImage')) return;
      layoutErrors++;
      original?.call(d);
    };
    addTearDown(() => FlutterError.onError = original);
    tester.view.physicalSize = const Size(390 * 3, 844 * 3);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);

    SharedPreferences.setMockInitialValues({});
    final container = ProviderContainer(
      overrides: [prefsProvider.overrideWithValue(await SharedPreferences.getInstance())],
    );
    addTearDown(container.dispose);
    final kitchen = restaurantById('little-paradise-anuradhapura');
    container.read(cartProvider.notifier).add(kitchen, dishById('little-paradise-anuradhapura--lime-juice'));
    final order = await container.read(ordersProvider.notifier).submit(cart: container.read(cartProvider), payment: PaymentMethod.cash);
    expect(order.status.isActive, isTrue);

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp(theme: AppTheme.dark, home: const OrdersScreen()),
      ),
    );
    await tester.pump(const Duration(seconds: 1));

    expect(layoutErrors, 0, reason: 'the active order card must lay out without errors');
    expect(find.text('Track'), findsOneWidget);
    expect(find.textContaining('#${order.id}'), findsOneWidget);

    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 1));
  });

  testWidgets('an order that arrives after the screen opened moves it to Active, unless the person chose a tab', (tester) async {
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

    SharedPreferences.setMockInitialValues({});
    final container = ProviderContainer(overrides: [prefsProvider.overrideWithValue(await SharedPreferences.getInstance())]);
    addTearDown(container.dispose);
    expect(container.read(ordersProvider).any((o) => o.status.isActive), isFalse, reason: 'the sample history has nothing active');
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp(theme: AppTheme.dark, home: const OrdersScreen()),
      ),
    );
    await tester.pump(const Duration(seconds: 1));
    expect(find.text('Track'), findsNothing); // starts on Past

    final kitchen = restaurantById('little-paradise-anuradhapura');
    container.read(cartProvider.notifier).add(kitchen, dishById('little-paradise-anuradhapura--lime-juice'));
    await container.read(ordersProvider.notifier).submit(cart: container.read(cartProvider), payment: PaymentMethod.cash);
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    expect(find.text('Track'), findsOneWidget, reason: 'it moved to Active by itself');

    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 1));
  });
}
