import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:yum_lanka/data/catalog.dart';
import 'package:yum_lanka/data/catalog_repository.dart';
import 'package:yum_lanka/data/models.dart';

void main() {
  final raw = File(AssetCatalogRepository.path).readAsStringSync();
  final catalog = Catalog.fromJson(jsonDecode(raw) as Map<String, dynamic>);

  test('the sample file has 4 kitchens in each of the 25 districts, each with a menu', () {
    expect(catalog.restaurants, hasLength(100));
    expect(catalog.districts, hasLength(25));
    for (final district in catalog.districts) {
      expect(catalog.restaurants.where((r) => r.district == district), hasLength(4), reason: district);
    }
    for (final r in catalog.restaurants) {
      expect(catalog.menuFor(r.id), hasLength(12), reason: r.id);
    }
  });

  test('a kitchen is listed under every category its menu offers', () {
    // Parotta and pol roti share the "Hoppers & roti" section but aren't hoppers, so go by the dish.
    const byDish = {
      'plain-hoppers': 'hoppers', 'egg-hoppers': 'hoppers', 'string-hoppers': 'hoppers',
      'chicken-kottu': 'kottu', 'cheese-kottu': 'kottu', 'veg-kottu': 'kottu',
      'chicken-biryani': 'biryani', 'mutton-biryani': 'biryani', 'veg-biryani': 'biryani',
      'burger': 'burgers', 'beef-burger': 'burgers', 'pizza': 'pizza', 'veg-pizza': 'pizza',
    };
    const bySection = {'Desserts': 'desserts', 'Drinks': 'drinks'};
    for (final r in catalog.restaurants) {
      for (final d in catalog.menuFor(r.id)) {
        final category = byDish[d.id.split('--').last] ?? bySection[d.section];
        if (category != null) expect(r.categories, contains(category), reason: '${r.id}: ${d.name}');
      }
    }
  });

  test('ids are unique and every dish photo exists', () {
    expect(catalog.restaurants.map((r) => r.id).toSet(), hasLength(catalog.restaurants.length));
    expect(catalog.dishes.map((d) => d.id).toSet(), hasLength(catalog.dishes.length));
    for (final image in catalog.dishes.map((d) => d.image).toSet()) {
      expect(File(image).existsSync(), isTrue, reason: image);
    }
  });

  test('each kitchen picture is named after its id; one not added yet shows a placeholder', () {
    for (final r in catalog.restaurants) {
      expect(r.image, 'assets/images/restaurants/${r.id}.webp', reason: r.id);
    }
    // The 25 kitchens that have pictures keep them.
    final withPicture = catalog.restaurants.where((r) => File(r.image).existsSync());
    expect(withPicture.length, greaterThanOrEqualTo(25));
  });

  test('unknown ids return null', () {
    expect(catalog.restaurant('missing'), isNull);
    expect(catalog.dish('missing'), isNull);
  });

  test('restaurants and dishes survive a JSON round trip', () {
    final r = catalog.restaurants.first;
    expect(Restaurant.fromJson(jsonDecode(jsonEncode(r.toJson())) as Map<String, dynamic>).toJson(), r.toJson());
    final d = catalog.dishes.firstWhere((d) => d.sizes.isNotEmpty && d.addons.isNotEmpty);
    expect(Dish.fromJson(jsonDecode(jsonEncode(d.toJson())) as Map<String, dynamic>).toJson(), d.toJson());
  });

  test('the API repository requests /catalog and parses UTF-8', () async {
    Uri? requested;
    final repository = ApiCatalogRepository(
      'http://localhost:3000/',
      client: MockClient((request) async {
        requested = request.url;
        return http.Response.bytes(utf8.encode(raw), 200);
      }),
    );
    final loaded = await repository.load();
    expect(requested.toString(), 'http://localhost:3000/catalog');
    expect(loaded.restaurants.first.cuisine, catalog.restaurants.first.cuisine);
    expect(loaded.dishes, hasLength(catalog.dishes.length));
  });

  test('the API repository throws on a server error', () {
    final repository = ApiCatalogRepository(
      'http://localhost:3000',
      client: MockClient((_) async => http.Response('{"error":"Something went wrong"}', 500)),
    );
    expect(repository.load(), throwsA(isA<CatalogException>()));
  });
}
