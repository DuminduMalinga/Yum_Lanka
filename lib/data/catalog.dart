import 'models.dart';

/// Every restaurant and menu, with lookups that return null for unknown ids.
class Catalog {
  Catalog({required this.restaurants, required List<Dish> dishes})
    : dishes = List.unmodifiable(dishes),
      _restaurantsById = {for (final r in restaurants) r.id: r},
      _dishesById = {for (final d in dishes) d.id: d};

  /// Parses `{ "restaurants": [ { ..., "menu": [...] } ] }`, the shape shared by the
  /// bundled sample file and the API's `/catalog`.
  factory Catalog.fromJson(Map<String, dynamic> json) {
    final restaurants = <Restaurant>[];
    final dishes = <Dish>[];
    for (final entry in (json['restaurants'] as List).cast<Map<String, dynamic>>()) {
      final restaurant = Restaurant.fromJson(entry);
      restaurants.add(restaurant);
      for (final item in (entry['menu'] as List).cast<Map<String, dynamic>>()) {
        dishes.add(Dish.fromJson(item, restaurantId: restaurant.id));
      }
    }
    return Catalog(restaurants: List.unmodifiable(restaurants), dishes: dishes);
  }

  final List<Restaurant> restaurants;
  final List<Dish> dishes;
  final Map<String, Restaurant> _restaurantsById;
  final Map<String, Dish> _dishesById;

  Restaurant? restaurant(String id) => _restaurantsById[id];
  Dish? dish(String id) => _dishesById[id];
  List<Dish> menuFor(String restaurantId) => dishes.where((d) => d.restaurantId == restaurantId).toList();

  /// District names in alphabetical order.
  List<String> get districts =>
      {for (final r in restaurants) if (r.district.isNotEmpty) r.district}.toList()..sort();
}
