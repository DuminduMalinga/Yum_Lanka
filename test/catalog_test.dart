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

  test('the sample file covers 25 districts with a menu for each restaurant', () {
    expect(catalog.restaurants, hasLength(25));
    expect(catalog.districts, hasLength(25));
    for (final r in catalog.restaurants) {
      expect(catalog.menuFor(r.id), isNotEmpty, reason: r.id);
    }
  });

  test('ids are unique and every asset image exists', () {
    expect(catalog.restaurants.map((r) => r.id).toSet(), hasLength(catalog.restaurants.length));
    expect(catalog.dishes.map((d) => d.id).toSet(), hasLength(catalog.dishes.length));
    for (final image in {...catalog.restaurants.map((r) => r.image), ...catalog.dishes.map((d) => d.image)}) {
      // The old cartoon drawings (.svg) are gone and show a placeholder instead. Real photos must exist.
      if (image.toLowerCase().endsWith('.svg')) continue;
      expect(File(image).existsSync(), isTrue, reason: image);
    }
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
