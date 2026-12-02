import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:yum_lanka/core/theme/app_theme.dart';
import 'package:yum_lanka/core/utils/location.dart';
import 'package:yum_lanka/core/widgets/location_prompt.dart';
import 'package:yum_lanka/data/location_service.dart';
import 'package:yum_lanka/state/app_state.dart';

import 'support/fixture.dart';

class _FakeLocation implements LocationService {
  _FakeLocation(this.result);
  final LocationResult result;
  int calls = 0;

  @override
  Future<LocationResult> locate() async {
    calls++;
    return result;
  }

  @override
  Future<void> openSettings() async {}
}

void main() {
  GoogleFonts.config.allowRuntimeFetching = false;
  late SharedPreferences prefs;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    prefs = await SharedPreferences.getInstance();
  });

  test('the nearest district is that of the closest kitchen', () {
    final jaffna = restaurantById('nallur-bhavan');
    expect(
      nearestDistrict(sampleCatalog.restaurants, jaffna.latitude! + .01, jaffna.longitude! + .01),
      'Jaffna',
    );
  });

  test('a position far from every kitchen gives no district', () {
    // London.
    expect(nearestDistrict(sampleCatalog.restaurants, 51.5, -.12), isNull);
  });

  Future<(_FakeLocation, ProviderContainer)> open(WidgetTester tester, LocationResult result) async {
    final fake = _FakeLocation(result);
    final container = ProviderContainer(
      overrides: [
        prefsProvider.overrideWithValue(prefs),
        locationServiceProvider.overrideWithValue(fake),
        catalogRepositoryProvider.overrideWithValue(FixtureCatalogRepository()),
      ],
    );
    addTearDown(container.dispose);
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp(
          theme: AppTheme.dark,
          home: Scaffold(
            body: Consumer(
              builder: (context, ref, _) => TextButton(onPressed: () => offerLocation(context, ref), child: const Text('go')),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('go'));
    await tester.pumpAndSettle();
    return (fake, container);
  }

  testWidgets('saying Not now never asks the phone for the location', (tester) async {
    final (fake, container) = await open(tester, const LocationResult(LocationStatus.ok, latitude: 9.66, longitude: 80.02));
    expect(find.text('Find kitchens near you?'), findsOneWidget);
    await tester.tap(find.text('Not now'));
    await tester.pumpAndSettle();
    expect(fake.calls, 0);
    expect(container.read(locationChoiceProvider), 'declined');
    expect(container.read(districtProvider), isNull);
  });

  testWidgets('Allow reads the location once and picks the district', (tester) async {
    final jaffna = restaurantById('nallur-bhavan');
    final (fake, container) = await open(
      tester,
      LocationResult(LocationStatus.ok, latitude: jaffna.latitude, longitude: jaffna.longitude),
    );
    await tester.tap(find.text('Allow'));
    await tester.pumpAndSettle();
    expect(fake.calls, 1);
    expect(container.read(locationChoiceProvider), 'allowed');
    expect(container.read(districtProvider), 'Jaffna');
  });

  testWidgets('a refused phone permission leaves the district alone and says so', (tester) async {
    final (_, container) = await open(tester, const LocationResult(LocationStatus.denied));
    await tester.tap(find.text('Allow'));
    await tester.pumpAndSettle();
    expect(container.read(districtProvider), isNull);
    expect(find.textContaining('Pick a district'), findsOneWidget);
  });

  test('the prompt is requested after login only until it has been answered', () {
    final container = ProviderContainer(overrides: [prefsProvider.overrideWithValue(prefs)]);
    addTearDown(container.dispose);
    container.read(askLocationProvider.notifier).request();
    expect(container.read(askLocationProvider), isTrue);
    container.read(askLocationProvider.notifier).clear();
    container.read(locationChoiceProvider.notifier).set('declined');
    container.read(askLocationProvider.notifier).request();
    expect(container.read(askLocationProvider), isFalse);
  });
}
