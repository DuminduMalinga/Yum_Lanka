import 'dart:convert';

import 'package:http/http.dart' as http;

import '../state/app_state.dart' show CartState;
import 'models.dart';

/// A message that can be shown to the customer.
class OrderException implements Exception {
  const OrderException(this.message, {this.code});
  final String message;

  /// Set by the server for problems the app can act on; `cart_outdated` means prices or dishes changed.
  final String? code;

  bool get cartOutdated => code == 'cart_outdated';

  @override
  String toString() => message;
}

/// [sessionToken] links a new order to the signed-in account, and lets its owner read or pay
/// an order placed on another device.
abstract interface class OrderRepository {
  Future<Order> place({
    required CartState cart,
    required PaymentMethod payment,
    required Customer customer,
    String? sessionToken,
    DateTime? scheduledFor,
  });

  /// The order as the server has it now: its status, payment and when the status last changed.
  Future<Order> fetchOrder(Order order, {String? sessionToken});

  /// A fresh address of the payment page. It replaces any earlier link.
  Future<String> paymentLink(Order order, {String? sessionToken});

  /// Cancels the order if the kitchen hasn't started on it. Throws an [OrderException] saying why not.
  Future<Order> cancelOrder(Order order, {String? sessionToken});
}

class ApiOrderRepository implements OrderRepository {
  ApiOrderRepository(String baseUrl, {http.Client? client, this.timeout = const Duration(seconds: 20)})
    : _base = baseUrl.replaceFirst(RegExp(r'/+$'), ''),
      _client = client ?? http.Client();

  final String _base;
  final http.Client _client;
  final Duration timeout;

  @override
  Future<Order> place({
    required CartState cart,
    required PaymentMethod payment,
    required Customer customer,
    String? sessionToken,
    DateTime? scheduledFor,
  }) async {
    // Only ids and quantities are sent. The server sets every price; the expected total
    // lets it refuse the order if the customer was shown a different amount.
    final body = await _send(
      () => _client.post(
        Uri.parse('$_base/orders'),
        headers: {
          'Content-Type': 'application/json',
          if (sessionToken != null) 'Authorization': 'Bearer $sessionToken',
        },
        body: jsonEncode({
          'restaurantId': cart.restaurantId,
          'paymentMethod': payment.name,
          'promoCode': cart.promoCode,
          'expectedTotal': cart.total,
          if (scheduledFor != null) 'scheduledFor': scheduledFor.toUtc().toIso8601String(),
          'customer': customer.toJson(),
          'items': [
            for (final i in cart.items)
              {
                'dishId': i.dish.id,
                'qty': i.qty,
                'sizeId': i.size?.id,
                'addonIds': [for (final a in i.addons) a.id],
                'note': i.note,
              },
          ],
        }),
      ),
      expected: 201,
    );
    return Order.fromJson({
      ...body['order'] as Map<String, dynamic>,
      'accessToken': body['accessToken'],
      'checkoutUrl': body['checkoutUrl'],
    });
  }

  Map<String, String> _auth(Order order, String? sessionToken) =>
      {'Authorization': 'Bearer ${order.accessToken ?? sessionToken}'};

  @override
  Future<Order> fetchOrder(Order order, {String? sessionToken}) async {
    final body = await _send(
      () => _client.get(Uri.parse('$_base/orders/${order.id}'), headers: _auth(order, sessionToken)),
      expected: 200,
    );
    return Order.fromJson(body['order'] as Map<String, dynamic>);
  }

  @override
  Future<Order> cancelOrder(Order order, {String? sessionToken}) async {
    final body = await _send(
      () => _client.post(Uri.parse('$_base/orders/${order.id}/cancel'), headers: _auth(order, sessionToken)),
      expected: 200,
    );
    return Order.fromJson(body['order'] as Map<String, dynamic>);
  }

  @override
  Future<String> paymentLink(Order order, {String? sessionToken}) async {
    final body = await _send(
      () => _client.post(Uri.parse('$_base/orders/${order.id}/pay-link'), headers: _auth(order, sessionToken)),
      expected: 200,
    );
    return body['checkoutUrl'] as String;
  }

  Future<Map<String, dynamic>> _send(Future<http.Response> Function() request, {required int expected}) async {
    final http.Response response;
    try {
      response = await request().timeout(timeout);
    } catch (_) {
      throw const OrderException('Couldn’t reach the server. Check your connection and try again.');
    }
    Object? decoded;
    try {
      decoded = jsonDecode(utf8.decode(response.bodyBytes));
    } on FormatException {
      decoded = null;
    }
    if (response.statusCode == expected && decoded is Map<String, dynamic>) return decoded;
    final message = decoded is Map ? decoded['error'] : null;
    final code = decoded is Map ? decoded['code'] : null;
    throw OrderException(
      message is String ? message : 'The server answered with ${response.statusCode}',
      code: code is String ? code : null,
    );
  }

  void close() => _client.close();
}
