import 'dart:convert';

import 'package:http/http.dart' as http;

import '../state/app_state.dart' show CartState;
import 'models.dart';

/// A message that can be shown to the customer.
class OrderException implements Exception {
  const OrderException(this.message);
  final String message;

  @override
  String toString() => message;
}

abstract interface class OrderRepository {
  Future<Order> place({required CartState cart, required PaymentMethod payment, required Customer customer});
  Future<PaymentStatus> paymentStatus(Order order);
}

class ApiOrderRepository implements OrderRepository {
  ApiOrderRepository(String baseUrl, {http.Client? client, this.timeout = const Duration(seconds: 20)})
    : _base = baseUrl.replaceFirst(RegExp(r'/+$'), ''),
      _client = client ?? http.Client();

  final String _base;
  final http.Client _client;
  final Duration timeout;

  @override
  Future<Order> place({required CartState cart, required PaymentMethod payment, required Customer customer}) async {
    // Only ids and quantities are sent. The server sets every price; the expected total
    // lets it refuse the order if the customer was shown a different amount.
    final body = await _send(
      () => _client.post(
        Uri.parse('$_base/orders'),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({
          'restaurantId': cart.restaurantId,
          'paymentMethod': payment.name,
          'promoCode': cart.promoCode,
          'expectedTotal': cart.total,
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

  @override
  Future<PaymentStatus> paymentStatus(Order order) async {
    final body = await _send(
      () => _client.get(Uri.parse('$_base/orders/${order.id}'), headers: {'Authorization': 'Bearer ${order.accessToken}'}),
      expected: 200,
    );
    return PaymentStatus.values.byName((body['order'] as Map<String, dynamic>)['paymentStatus'] as String);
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
    throw OrderException(message is String ? message : 'The server answered with ${response.statusCode}');
  }

  void close() => _client.close();
}
