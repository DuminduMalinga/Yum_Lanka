import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:yum_lanka/core/theme/app_theme.dart';
import 'package:yum_lanka/core/widgets/common.dart';
import 'package:yum_lanka/features/cart/cart_screen.dart';
import 'package:yum_lanka/state/app_state.dart';

import 'support/fixture.dart';

const _paradise = 'little-paradise-anuradhapura';

void main() {
  GoogleFonts.config.allowRuntimeFetching = false;

  test('a kitchen delivers within its own district, however the city is written', () {
    final kitchen = restaurantById(_paradise);
    expect(kitchen.district, 'Anuradhapura');
    expect([kitchen.delivers('Anuradhapura'), kitchen.delivers('anuradhapura'), kitchen.delivers('Anuradhapura city')], everyElement(isTrue));
    expect([kitchen.delivers('Colombo'), kitchen.delivers('')], everyElement(isFalse));
  });

  testWidgets('the cart asks for more until the minimum order is reached', (tester) async {
    final original = FlutterError.onError;
    FlutterError.onError = (d) {
      if (d.exceptionAsString().contains('google_fonts') || d.exceptionAsString().contains('GoogleFonts')) return;
      original?.call(d);
    };
    addTearDown(() => FlutterError.onError = original);
    tester.view.physicalSize = const Size(390 * 3, 844 * 3);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);

    SharedPreferences.setMockInitialValues({});
    final container = ProviderContainer(overrides: [prefsProvider.overrideWithValue(await SharedPreferences.getInstance())]);
    addTearDown(container.dispose);
    final kitchen = restaurantById(_paradise);
    final dish = dishById('$_paradise--lime-juice');
    container.read(cartProvider.notifier).add(kitchen, dish);
    expect(container.read(cartProvider).subtotal, lessThan(kitchen.minOrder), reason: 'one juice is below the minimum');

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp(theme: AppTheme.dark, home: const CartScreen()),
      ),
    );
    await tester.pump(const Duration(seconds: 1));
    final short = kitchen.minOrder - container.read(cartProvider).subtotal;
    expect(find.textContaining('Add Rs $short more'), findsOneWidget);
    expect(tester.widget<PrimaryButton>(find.byType(PrimaryButton).last).onPressed, isNull);

    while (container.read(cartProvider).subtotal < kitchen.minOrder) {
      container.read(cartProvider.notifier).add(kitchen, dish);
    }
    await tester.pump(const Duration(seconds: 1));
    expect(find.textContaining('more to reach'), findsNothing);
    expect(tester.widget<PrimaryButton>(find.byType(PrimaryButton).last).onPressed, isNotNull);

    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 1));
  });
}
