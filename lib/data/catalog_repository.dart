import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;

import 'catalog.dart';

/// Where restaurants and menus come from.
abstract interface class CatalogRepository {
  Future<Catalog> load();
}

/// The sample data bundled with the app. Used when no API is configured.
class AssetCatalogRepository implements CatalogRepository {
  AssetCatalogRepository([AssetBundle? bundle]) : _bundle = bundle ?? rootBundle;

  static const path = 'assets/data/restaurants.json';
  final AssetBundle _bundle;

  @override
  Future<Catalog> load() async =>
      Catalog.fromJson(jsonDecode(await _bundle.loadString(path)) as Map<String, dynamic>);
}

class CatalogException implements Exception {
  const CatalogException(this.message);
  final String message;

  @override
  String toString() => message;
}

/// Reads `/catalog` from the YumLanka API. Failures are thrown, never replaced with sample data.
class ApiCatalogRepository implements CatalogRepository {
  ApiCatalogRepository(String baseUrl, {http.Client? client, this.timeout = const Duration(seconds: 15)})
    : _uri = Uri.parse('${baseUrl.replaceFirst(RegExp(r'/+$'), '')}/catalog'),
      _client = client ?? http.Client();

  final Uri _uri;
  final http.Client _client;
  final Duration timeout;

  @override
  Future<Catalog> load() async {
    final response = await _client.get(_uri).timeout(timeout);
    if (response.statusCode != 200) {
      throw CatalogException('The server answered with ${response.statusCode}');
    }
    // Decode the bytes: names and descriptions may not be ASCII.
    return Catalog.fromJson(jsonDecode(utf8.decode(response.bodyBytes)) as Map<String, dynamic>);
  }

  void close() => _client.close();
}
