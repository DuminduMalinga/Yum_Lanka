import 'package:flutter/foundation.dart';

abstract final class FoodImages {
  static const kottu = 'assets/images/kottu.svg';
  static const riceCurry = 'assets/images/rice_curry.svg';
  static const hoppers = 'assets/images/hoppers.svg';
  static const biryani = 'assets/images/biryani.svg';
  static const devilled = 'assets/images/devilled.svg';
  static const burger = 'assets/images/burger.svg';
  static const pizza = 'assets/images/pizza.svg';
  static const dessert = 'assets/images/dessert.svg';
  static const drink = 'assets/images/drink.svg';
  static const map = 'assets/images/map.svg';
}

@immutable
class FoodCategory {
  const FoodCategory(this.id, this.label, this.image);
  final String id;
  final String label;
  final String image;
}

@immutable
class Restaurant {
  const Restaurant({
    required this.id,
    required this.name,
    required this.cuisine,
    required this.image,
    required this.rating,
    required this.reviews,
    required this.etaMinutes,
    required this.deliveryFee,
    required this.priceLevel,
    required this.minOrder,
    required this.area,
    required this.categories,
    this.badge,
  });

  final String id;
  final String name;
  final String cuisine;
  final String image;
  final double rating;
  final int reviews;

  /// Middle of the delivery window; shown as `eta-5 – eta+5 min`.
  final int etaMinutes;

  /// 0 means free delivery.
  final int deliveryFee;
  final int priceLevel;
  final int minOrder;
  final String area;
  final Set<String> categories;
  final String? badge;

  bool get freeDelivery => deliveryFee == 0;
  String get etaLabel => '${etaMinutes - 5}–${etaMinutes + 5} min';
  String get etaRange => '${etaMinutes - 5}–${etaMinutes + 5}';
  String get reviewsLabel => reviews >= 1000 ? '${(reviews / 1000).toStringAsFixed(1)}k' : '$reviews';
}

@immutable
class DishOption {
  const DishOption(this.id, this.label, this.price);
  final String id;
  final String label;
  final int price;
}

@immutable
class Dish {
  const Dish({
    required this.id,
    required this.restaurantId,
    required this.name,
    required this.description,
    required this.price,
    required this.image,
    required this.section,
    this.spicy = false,
    this.bestseller = false,
    this.rating = 4.6,
    this.ratingCount = 120,
    this.sizes = const [],
    this.addons = const [],
  });

  final String id;
  final String restaurantId;
  final String name;
  final String description;
  final int price;
  final String image;
  final String section;
  final bool spicy;
  final bool bestseller;
  final double rating;
  final int ratingCount;
  final List<DishOption> sizes;
  final List<DishOption> addons;
}

@immutable
class CartItem {
  const CartItem({required this.key, required this.dish, required this.qty, this.size, this.addons = const [], this.note = ''});

  /// Unique per line in the cart.
  final String key;
  final Dish dish;
  final int qty;
  final DishOption? size;
  final List<DishOption> addons;
  final String note;

  int get unitPrice => dish.price + (size?.price ?? 0) + addons.fold(0, (t, a) => t + a.price);
  int get lineTotal => unitPrice * qty;

  String get optionsLabel {
    final parts = [if (size != null) size!.label, ...addons.map((a) => a.label), if (note.isNotEmpty) note];
    return parts.isEmpty ? 'Standard' : parts.join(' · ');
  }

  CartItem copyWith({int? qty}) => CartItem(key: key, dish: dish, qty: qty ?? this.qty, size: size, addons: addons, note: note);

  Map<String, Object?> toJson() => {
    'key': key,
    'dish': dish.id,
    'qty': qty,
    'size': size?.id,
    'addons': addons.map((a) => a.id).toList(),
    'note': note,
  };
}

enum OrderStatus {
  placed('Placed'),
  preparing('Preparing'),
  onTheWay('On the way'),
  delivered('Delivered'),
  cancelled('Cancelled');

  const OrderStatus(this.label);
  final String label;

  bool get isActive => this == placed || this == preparing || this == onTheWay;
}

enum PaymentMethod {
  cash('Cash on delivery', 'Cash'),
  card('Credit / debit card', 'Card');

  const PaymentMethod(this.label, this.short);
  final String label;
  final String short;
}

@immutable
class OrderLine {
  const OrderLine({required this.dishId, required this.name, required this.qty, required this.price});
  final String dishId;
  final String name;
  final int qty;
  final int price;
}

@immutable
class Order {
  const Order({
    required this.id,
    required this.restaurantId,
    required this.lines,
    required this.total,
    required this.placedAt,
    required this.status,
    required this.payment,
    required this.address,
  });

  final String id;
  final String restaurantId;
  final List<OrderLine> lines;
  final int total;
  final DateTime placedAt;
  final OrderStatus status;
  final PaymentMethod payment;
  final String address;

  int get itemCount => lines.fold(0, (t, l) => t + l.qty);
  String get itemsLabel => lines.map((l) => l.qty > 1 ? '${l.name} ×${l.qty}' : l.name).join(', ');

  Order copyWith({OrderStatus? status}) => Order(
    id: id,
    restaurantId: restaurantId,
    lines: lines,
    total: total,
    placedAt: placedAt,
    status: status ?? this.status,
    payment: payment,
    address: address,
  );
}
