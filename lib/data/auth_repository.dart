import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:http/http.dart' as http;

@immutable
class User {
  const User({required this.id, required this.name, required this.email, required this.phone});

  factory User.fromJson(Map<String, dynamic> json) => User(
    id: json['id'] as String,
    name: json['name'] as String,
    email: json['email'] as String,
    phone: json['phone'] as String,
  );

  final String id;
  final String name;
  final String email;
  final String phone;

  Map<String, Object?> toJson() => {'id': id, 'name': name, 'email': email, 'phone': phone};
}

typedef AuthSession = ({String token, User user});

/// A message that can be shown to the customer.
class AuthException implements Exception {
  const AuthException(this.message, {this.unauthorized = false});
  final String message;

  /// The server rejected the credentials or session, as opposed to being unreachable.
  final bool unauthorized;

  @override
  String toString() => message;
}

abstract interface class AuthRepository {
  Future<AuthSession> signUp({required String name, required String email, required String phone, required String password});
  Future<AuthSession> logIn({required String email, required String password});
  Future<AuthSession> google(String idToken);
  Future<User> currentUser(String token);
  Future<User> updatePhone(String token, String phone);
  Future<void> logOut(String token);
}

class ApiAuthRepository implements AuthRepository {
  ApiAuthRepository(String baseUrl, {http.Client? client, this.timeout = const Duration(seconds: 20)})
    : _base = baseUrl.replaceFirst(RegExp(r'/+$'), ''),
      _client = client ?? http.Client();

  final String _base;
  final http.Client _client;
  final Duration timeout;

  @override
  Future<AuthSession> signUp({required String name, required String email, required String phone, required String password}) =>
      _session('/auth/signup', {'name': name, 'email': email, 'phone': phone, 'password': password});

  @override
  Future<AuthSession> logIn({required String email, required String password}) =>
      _session('/auth/login', {'email': email, 'password': password});

  @override
  Future<AuthSession> google(String idToken) => _session('/auth/google', {'idToken': idToken});

  @override
  Future<User> updatePhone(String token, String phone) async {
    final body = await _send(
      () => _client.patch(
        Uri.parse('$_base/auth/me'),
        headers: {..._bearer(token), 'Content-Type': 'application/json'},
        body: jsonEncode({'phone': phone}),
      ),
    );
    return User.fromJson(body['user'] as Map<String, dynamic>);
  }

  @override
  Future<User> currentUser(String token) async {
    final body = await _send(() => _client.get(Uri.parse('$_base/auth/me'), headers: _bearer(token)));
    return User.fromJson(body['user'] as Map<String, dynamic>);
  }

  @override
  Future<void> logOut(String token) async {
    await _client.post(Uri.parse('$_base/auth/logout'), headers: _bearer(token)).timeout(timeout);
  }

  Map<String, String> _bearer(String token) => {'Authorization': 'Bearer $token'};

  Future<AuthSession> _session(String path, Map<String, Object?> fields) async {
    final body = await _send(
      () => _client.post(Uri.parse('$_base$path'), headers: {'Content-Type': 'application/json'}, body: jsonEncode(fields)),
    );
    return (token: body['token'] as String, user: User.fromJson(body['user'] as Map<String, dynamic>));
  }

  Future<Map<String, dynamic>> _send(Future<http.Response> Function() request) async {
    final http.Response response;
    try {
      response = await request().timeout(timeout);
    } catch (_) {
      throw const AuthException('Couldn’t reach the server. Check your connection and try again.');
    }
    Object? decoded;
    try {
      decoded = jsonDecode(utf8.decode(response.bodyBytes));
    } on FormatException {
      decoded = null;
    }
    if ((response.statusCode == 200 || response.statusCode == 201) && decoded is Map<String, dynamic>) return decoded;
    final message = decoded is Map ? decoded['error'] : null;
    throw AuthException(
      message is String ? message : 'The server answered with ${response.statusCode}',
      unauthorized: response.statusCode == 401,
    );
  }

  void close() => _client.close();
}

/// Where the session token is kept between launches.
abstract interface class TokenStore {
  Future<String?> read();
  Future<void> write(String token);
  Future<void> delete();
}

/// Android Keystore, iOS Keychain, or the browser's storage with encryption on web.
class SecureTokenStore implements TokenStore {
  const SecureTokenStore([this._storage = const FlutterSecureStorage()]);

  static const _key = 'session_token';
  final FlutterSecureStorage _storage;

  @override
  Future<String?> read() => _storage.read(key: _key);

  @override
  Future<void> write(String token) => _storage.write(key: _key, value: token);

  @override
  Future<void> delete() => _storage.delete(key: _key);
}
