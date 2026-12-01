import 'dart:convert';

import 'package:http/http.dart' as http;

import 'auth_repository.dart';
import 'models.dart';

/// A signed-in user's data on the server. Every change returns the full list.
abstract interface class AccountRepository {
  Future<List<Address>> addresses(String token);

  /// Adds the address when [Address.id] is empty, otherwise updates it.
  Future<List<Address>> saveAddress(String token, Address address);
  Future<List<Address>> chooseAddress(String token, String id);
  Future<List<Address>> removeAddress(String token, String id);
  Future<List<String>> favorites(String token);
  Future<List<String>> setFavorite(String token, String restaurantId, bool saved);
  Future<List<Order>> orders(String token);
}

/// Throws [AuthException]; `unauthorized` means the session has ended.
class ApiAccountRepository implements AccountRepository {
  ApiAccountRepository(String baseUrl, {http.Client? client, this.timeout = const Duration(seconds: 20)})
    : _base = baseUrl.replaceFirst(RegExp(r'/+$'), ''),
      _client = client ?? http.Client();

  final String _base;
  final http.Client _client;
  final Duration timeout;

  @override
  Future<List<Address>> addresses(String token) async => _addresses(await _send('GET', '/me/addresses', token));

  @override
  Future<List<Address>> saveAddress(String token, Address address) async {
    final isNew = address.id.isEmpty;
    return _addresses(
      await _send(
        isNew ? 'POST' : 'PUT',
        isNew ? '/me/addresses' : '/me/addresses/${Uri.encodeComponent(address.id)}',
        token,
        body: {'label': address.label, 'line': address.line, 'city': address.city},
      ),
    );
  }

  @override
  Future<List<Address>> chooseAddress(String token, String id) async =>
      _addresses(await _send('PUT', '/me/addresses/${Uri.encodeComponent(id)}/default', token));

  @override
  Future<List<Address>> removeAddress(String token, String id) async =>
      _addresses(await _send('DELETE', '/me/addresses/${Uri.encodeComponent(id)}', token));

  @override
  Future<List<String>> favorites(String token) async => _favorites(await _send('GET', '/me/favorites', token));

  @override
  Future<List<String>> setFavorite(String token, String restaurantId, bool saved) async => _favorites(
    await _send(saved ? 'PUT' : 'DELETE', '/me/favorites/${Uri.encodeComponent(restaurantId)}', token),
  );

  @override
  Future<List<Order>> orders(String token) async {
    final body = await _send('GET', '/me/orders', token);
    return [for (final o in body['orders'] as List) Order.fromJson(o as Map<String, dynamic>)];
  }

  List<Address> _addresses(Map<String, dynamic> body) =>
      [for (final a in body['addresses'] as List) Address.fromJson(a as Map<String, dynamic>)];

  List<String> _favorites(Map<String, dynamic> body) => (body['favorites'] as List).cast<String>();

  Future<Map<String, dynamic>> _send(String method, String path, String token, {Map<String, Object?>? body}) async {
    final request = http.Request(method, Uri.parse('$_base$path'))..headers['Authorization'] = 'Bearer $token';
    if (body != null) {
      request.headers['Content-Type'] = 'application/json';
      request.body = jsonEncode(body);
    }
    final http.Response response;
    try {
      response = await http.Response.fromStream(await _client.send(request).timeout(timeout)).timeout(timeout);
    } catch (_) {
      throw const AuthException('Couldn’t reach the server. Check your connection and try again.');
    }
    Object? decoded;
    try {
      decoded = jsonDecode(utf8.decode(response.bodyBytes));
    } on FormatException {
      decoded = null;
    }
    if (response.statusCode < 300 && decoded is Map<String, dynamic>) return decoded;
    final message = decoded is Map ? decoded['error'] : null;
    throw AuthException(
      message is String ? message : 'The server answered with ${response.statusCode}',
      unauthorized: response.statusCode == 401,
    );
  }

  void close() => _client.close();
}
