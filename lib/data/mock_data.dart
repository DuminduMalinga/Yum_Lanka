import 'models.dart';

/// Placeholder values that are not part of the catalog, until there are real accounts.
abstract final class MockData {
  static const userName = 'Malinga';
  static const userEmail = 'malinga@email.com';
  static const userPhone = '+94 77 123 4567';
  static const deliveryArea = 'Colombo 03, Kollupitiya';
  static const homeAddress = '24/3 Flower Road, Colombo 03';
  static const serviceFee = 250;

  /// Placeholder contact details sent with an order until there are real accounts.
  static const customer = Customer(
    name: userName,
    email: userEmail,
    phone: userPhone,
    address: homeAddress,
    city: 'Colombo',
  );

  static const categories = [
    FoodCategory('all', 'All', FoodImages.riceCurry),
    FoodCategory('kottu', 'Kottu', FoodImages.kottu),
    FoodCategory('hoppers', 'Hoppers', FoodImages.hoppers),
    FoodCategory('biryani', 'Biryani', FoodImages.biryani),
    FoodCategory('burgers', 'Burgers', FoodImages.burger),
    FoodCategory('pizza', 'Pizza', FoodImages.pizza),
    FoodCategory('desserts', 'Desserts', FoodImages.dessert),
    FoodCategory('drinks', 'Drinks', FoodImages.drink),
  ];
}
