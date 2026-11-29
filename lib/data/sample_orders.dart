import 'mock_data.dart';
import 'models.dart';

/// A little order history to start with. Orders live in memory until they are saved on a server.
List<Order> sampleOrders() {
  final now = DateTime.now();
  OrderLine line(String restaurantId, String dish, String name, int price, [int qty = 1]) =>
      OrderLine(dishId: '$restaurantId--$dish', name: name, qty: qty, price: price);

  return [
    Order(
      id: 'YL-41877',
      restaurantId: 'balaji-dosai',
      restaurantName: 'Balaji Dosai',
      restaurantImage: FoodImages.hoppers,
      etaMinutes: 30,
      latitude: 7.294,
      longitude: 80.636,
      lines: [
        line('balaji-dosai', 'masala-dosa', 'Masala Dosa', 480, 2),
        line('balaji-dosai', 'idli', 'Idli (4)', 320),
        line('balaji-dosai', 'milk-tea', 'Ceylon Milk Tea', 150, 2),
      ],
      total: 1950,
      placedAt: now.subtract(const Duration(days: 2, hours: 11)),
      status: OrderStatus.delivered,
      payment: PaymentMethod.cash,
      address: MockData.homeAddress,
    ),
    Order(
      id: 'YL-40112',
      restaurantId: 'little-paradise-anuradhapura',
      restaurantName: 'Little Paradise Restaurant',
      restaurantImage: FoodImages.riceCurry,
      etaMinutes: 35,
      latitude: 8.311,
      longitude: 80.404,
      lines: [
        line('little-paradise-anuradhapura', 'cheese-kottu', 'Cheese Chicken Kottu', 1670),
        line('little-paradise-anuradhapura', 'devilled-chicken', 'Devilled Chicken', 1610),
        line('little-paradise-anuradhapura', 'lime-juice', 'Fresh Lime Juice', 350, 2),
      ],
      total: 4430,
      placedAt: now.subtract(const Duration(days: 5, hours: 6)),
      status: OrderStatus.delivered,
      payment: PaymentMethod.online,
      address: MockData.homeAddress,
    ),
    Order(
      id: 'YL-39654',
      restaurantId: 'nuga-gama',
      restaurantName: 'Nuga Gama',
      restaurantImage: FoodImages.riceCurry,
      etaMinutes: 30,
      latitude: 6.917,
      longitude: 79.848,
      lines: [line('nuga-gama', 'chicken-rice', 'Chicken Rice & Curry', 1220, 2)],
      total: 2890,
      placedAt: now.subtract(const Duration(days: 8, hours: 7)),
      status: OrderStatus.cancelled,
      payment: PaymentMethod.cash,
      address: MockData.homeAddress,
    ),
  ];
}
