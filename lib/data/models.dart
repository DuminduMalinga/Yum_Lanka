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
    this.cuisines = const [],
    this.district = '',
    this.province = '',
    this.address = '',
    this.phone = '',
    this.latitude,
    this.longitude,
  });

  factory Restaurant.fromJson(Map<String, dynamic> json) => Restaurant(
    id: json['id'] as String,
    name: json['name'] as String,
    cuisine: json['cuisine'] as String,
    image: json['image'] as String,
    rating: (json['rating'] as num).toDouble(),
    reviews: json['reviews'] as int,
    etaMinutes: json['etaMinutes'] as int,
    deliveryFee: json['deliveryFee'] as int,
    priceLevel: json['priceLevel'] as int,
    minOrder: json['minOrder'] as int,
    area: json['area'] as String,
    categories: {...(json['categories'] as List).cast<String>()},
    badge: json['badge'] as String?,
    cuisines: (json['cuisines'] as List? ?? const []).cast<String>(),
    district: json['district'] as String? ?? '',
    province: json['province'] as String? ?? '',
    address: json['address'] as String? ?? '',
    phone: json['phone'] as String? ?? '',
    latitude: (json['latitude'] as num?)?.toDouble(),
    longitude: (json['longitude'] as num?)?.toDouble(),
  );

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

  /// Whether this kitchen delivers to [city]. It serves its own district; one without a district serves anywhere.
  bool delivers(String city) => district.isEmpty || city.toLowerCase().contains(district.toLowerCase());
  final String area;
  /// Category chip ids, such as `kottu` or `desserts`.
  final Set<String> categories;
  final String? badge;

  /// Labels used by the cuisine filter, such as `Sri Lankan`.
  final List<String> cuisines;
  final String district;
  final String province;
  final String address;
  final String phone;

  /// Approximate; town level in the sample data.
  final double? latitude;
  final double? longitude;

  Map<String, Object?> toJson() => {
    'id': id,
    'name': name,
    'cuisine': cuisine,
    'image': image,
    'rating': rating,
    'reviews': reviews,
    'etaMinutes': etaMinutes,
    'deliveryFee': deliveryFee,
    'priceLevel': priceLevel,
    'minOrder': minOrder,
    'area': area,
    'categories': categories.toList(),
    'badge': badge,
    'cuisines': cuisines,
    'district': district,
    'province': province,
    'address': address,
    'phone': phone,
    'latitude': latitude,
    'longitude': longitude,
  };

  bool get freeDelivery => deliveryFee == 0;
  String get etaLabel => '${etaMinutes - 5}–${etaMinutes + 5} min';
  String get etaRange => '${etaMinutes - 5}–${etaMinutes + 5}';
  String get reviewsLabel => reviews >= 1000 ? '${(reviews / 1000).toStringAsFixed(1)}k' : '$reviews';
}

@immutable
class DishOption {
  const DishOption(this.id, this.label, this.price);

  factory DishOption.fromJson(Map<String, dynamic> json) =>
      DishOption(json['id'] as String, json['label'] as String, json['price'] as int);

  final String id;
  final String label;
  final int price;

  Map<String, Object?> toJson() => {'id': id, 'label': label, 'price': price};
}

List<DishOption> _options(Object? json) =>
    [for (final o in json as List? ?? const []) DishOption.fromJson(o as Map<String, dynamic>)];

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

  /// [restaurantId] is needed for menu entries, which are nested under their restaurant.
  factory Dish.fromJson(Map<String, dynamic> json, {String? restaurantId}) => Dish(
    id: json['id'] as String,
    restaurantId: restaurantId ?? json['restaurantId'] as String,
    name: json['name'] as String,
    description: json['description'] as String,
    price: json['price'] as int,
    image: json['image'] as String,
    section: json['section'] as String,
    spicy: json['spicy'] as bool? ?? false,
    bestseller: json['bestseller'] as bool? ?? false,
    rating: (json['rating'] as num).toDouble(),
    ratingCount: json['ratingCount'] as int,
    sizes: _options(json['sizes']),
    addons: _options(json['addons']),
  );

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

  Map<String, Object?> toJson() => {
    'id': id,
    'restaurantId': restaurantId,
    'name': name,
    'description': description,
    'price': price,
    'image': image,
    'section': section,
    'spicy': spicy,
    'bestseller': bestseller,
    'rating': rating,
    'ratingCount': ratingCount,
    'sizes': [for (final o in sizes) o.toJson()],
    'addons': [for (final o in addons) o.toJson()],
  };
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
    'dish': dish.toJson(),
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
  online('Pay online with PayHere', 'PayHere');

  const PaymentMethod(this.label, this.short);
  final String label;
  final String short;
}

/// As reported by the server. Only a verified PayHere notification can make it [paid].
enum PaymentStatus {
  cod('Pay on delivery'),
  pending('Payment pending'),
  paid('Paid'),
  cancelled('Payment cancelled'),
  failed('Payment failed'),
  chargedback('Payment reversed');

  const PaymentStatus(this.label);
  final String label;
}

@immutable
class OrderLine {
  const OrderLine({required this.dishId, required this.name, required this.qty, required this.price});
  final String dishId;
  final String name;
  final int qty;
  final int price;

  factory OrderLine.fromJson(Map<String, dynamic> json) => OrderLine(
    dishId: json['dishId'] as String,
    name: json['name'] as String,
    qty: json['qty'] as int,
    price: json['price'] as int,
  );

  Map<String, Object?> toJson() => {'dishId': dishId, 'name': name, 'qty': qty, 'price': price};
}

@immutable
class Order {
  const Order({
    required this.id,
    required this.restaurantId,
    required this.restaurantName,
    required this.restaurantImage,
    required this.etaMinutes,
    required this.lines,
    required this.total,
    required this.placedAt,
    required this.status,
    required this.payment,
    required this.address,
    this.latitude,
    this.longitude,
    this.paymentStatus = PaymentStatus.cod,
    this.accessToken,
    this.checkoutUrl,
    this.scheduledFor,
    this.statusChangedAt,
    this.riderLatitude,
    this.riderLongitude,
    this.riderAt,
  });

  /// Reads both the server's order and the copy saved on this device.
  factory Order.fromJson(Map<String, dynamic> json) => Order(
    id: json['id'] as String,
    restaurantId: json['restaurantId'] as String,
    restaurantName: json['restaurantName'] as String,
    restaurantImage: json['restaurantImage'] as String,
    etaMinutes: json['etaMinutes'] as int,
    latitude: (json['latitude'] as num?)?.toDouble(),
    longitude: (json['longitude'] as num?)?.toDouble(),
    lines: [for (final l in json['lines'] as List) OrderLine.fromJson(l as Map<String, dynamic>)],
    total: json['total'] as int,
    placedAt: DateTime.parse(json['placedAt'] as String).toLocal(),
    status: OrderStatus.values.byName(json['status'] as String),
    payment: PaymentMethod.values.byName((json['payment'] ?? json['paymentMethod']) as String),
    paymentStatus: PaymentStatus.values.byName(json['paymentStatus'] as String),
    address: json['address'] as String,
    accessToken: json['accessToken'] as String?,
    checkoutUrl: json['checkoutUrl'] as String?,
    scheduledFor: switch (json['scheduledFor']) {
      final String time => DateTime.parse(time).toLocal(),
      _ => null,
    },
    statusChangedAt: switch (json['statusChangedAt']) {
      final String time => DateTime.parse(time).toLocal(),
      _ => null,
    },
    riderLatitude: (json['riderLatitude'] as num?)?.toDouble(),
    riderLongitude: (json['riderLongitude'] as num?)?.toDouble(),
    riderAt: switch (json['riderAt']) {
      final String time => DateTime.parse(time).toLocal(),
      _ => null,
    },
  );

  final String id;
  final String restaurantId;

  /// Kept on the order, so history still displays if the catalog changes.
  final String restaurantName;
  final String restaurantImage;
  final int etaMinutes;
  final double? latitude;
  final double? longitude;
  final List<OrderLine> lines;
  final int total;
  final DateTime placedAt;
  final OrderStatus status;
  final PaymentMethod payment;
  final String address;
  final PaymentStatus paymentStatus;

  /// Proof that this device placed the order; null for orders that were never sent to a server.
  final String? accessToken;

  /// The server page that sends the customer to PayHere.
  final String? checkoutUrl;

  /// When the customer asked for delivery, or null for as soon as possible.
  final DateTime? scheduledFor;

  /// When the kitchen last moved the order along. It places the rider on the map.
  final DateTime? statusChangedAt;

  /// Where the rider last shared their position, while the order is on the way. Live data: the
  /// server sends it only when it is recent, and it is not saved on this device.
  final double? riderLatitude;
  final double? riderLongitude;
  final DateTime? riderAt;

  /// An online order isn't confirmed until the server says it is paid. Demo orders never wait:
  /// their status stays [PaymentStatus.cod].
  bool get awaitingPayment =>
      payment == PaymentMethod.online && paymentStatus != PaymentStatus.cod && paymentStatus != PaymentStatus.paid;

  Map<String, Object?> toJson() => {
    'id': id,
    'restaurantId': restaurantId,
    'restaurantName': restaurantName,
    'restaurantImage': restaurantImage,
    'etaMinutes': etaMinutes,
    'latitude': latitude,
    'longitude': longitude,
    'lines': [for (final l in lines) l.toJson()],
    'total': total,
    'placedAt': placedAt.toUtc().toIso8601String(),
    'status': status.name,
    'payment': payment.name,
    'paymentStatus': paymentStatus.name,
    'address': address,
    'accessToken': accessToken,
    'checkoutUrl': checkoutUrl,
    'scheduledFor': scheduledFor?.toUtc().toIso8601String(),
    'statusChangedAt': statusChangedAt?.toUtc().toIso8601String(),
  };

  String get etaLabel => '${etaMinutes - 5}–${etaMinutes + 5} min';
  int get itemCount => lines.fold(0, (t, l) => t + l.qty);
  String get itemsLabel => lines.map((l) => l.qty > 1 ? '${l.name} ×${l.qty}' : l.name).join(', ');

  /// The rider position is live data, so it comes only from the arguments and is never carried over.
  Order copyWith({
    OrderStatus? status,
    PaymentStatus? paymentStatus,
    DateTime? statusChangedAt,
    double? riderLatitude,
    double? riderLongitude,
    DateTime? riderAt,
  }) => Order(
    riderLatitude: riderLatitude,
    riderLongitude: riderLongitude,
    riderAt: riderAt,
    statusChangedAt: statusChangedAt ?? this.statusChangedAt,
    paymentStatus: paymentStatus ?? this.paymentStatus,
    accessToken: accessToken,
    checkoutUrl: checkoutUrl,
    scheduledFor: scheduledFor,
    id: id,
    restaurantId: restaurantId,
    restaurantName: restaurantName,
    restaurantImage: restaurantImage,
    etaMinutes: etaMinutes,
    latitude: latitude,
    longitude: longitude,
    lines: lines,
    total: total,
    placedAt: placedAt,
    status: status ?? this.status,
    payment: payment,
    address: address,
  );
}

/// Contact and delivery details sent with an order.
@immutable
class Customer {
  const Customer({required this.name, required this.email, required this.phone, required this.address, required this.city});
  final String name;
  final String email;
  final String phone;
  final String address;
  final String city;

  Map<String, Object?> toJson() => {'name': name, 'email': email, 'phone': phone, 'address': address, 'city': city};
}

/// A saved delivery address.
@immutable
class Address {
  const Address({this.id = '', required this.label, required this.line, required this.city, this.isDefault = false});

  factory Address.fromJson(Map<String, dynamic> json) => Address(
    id: json['id'] as String,
    label: json['label'] as String,
    line: json['line'] as String,
    city: json['city'] as String,
    isDefault: json['isDefault'] as bool? ?? false,
  );

  /// Empty for an address that hasn't been saved yet.
  final String id;
  final String label;
  final String line;
  final String city;
  final bool isDefault;

  Address copyWith({String? id, bool? isDefault}) =>
      Address(id: id ?? this.id, label: label, line: line, city: city, isDefault: isDefault ?? this.isDefault);

  Map<String, Object?> toJson() => {'id': id, 'label': label, 'line': line, 'city': city, 'isDefault': isDefault};
}
