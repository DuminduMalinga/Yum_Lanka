import 'dart:convert';
import 'dart:io';

import 'package:yum_lanka/data/catalog.dart';
import 'package:yum_lanka/data/catalog_repository.dart';
import 'package:yum_lanka/data/models.dart';

/// The bundled sample catalog, read straight from disk.
final sampleCatalog = Catalog.fromJson(
  jsonDecode(File(AssetCatalogRepository.path).readAsStringSync()) as Map<String, dynamic>,
);

Restaurant restaurantById(String id) => sampleCatalog.restaurant(id)!;
Dish dishById(String id) => sampleCatalog.dish(id)!;

class FixtureCatalogRepository implements CatalogRepository {
  FixtureCatalogRepository([Catalog? catalog]) : catalog = catalog ?? sampleCatalog;

  final Catalog catalog;

  /// While true, loading fails like an unreachable server.
  bool offline = false;

  @override
  Future<Catalog> load() async {
    if (offline) throw const CatalogException('offline');
    return catalog;
  }
}
