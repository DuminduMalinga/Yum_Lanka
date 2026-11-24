import 'package:animations/animations.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../features/auth/login_screen.dart';
import '../../features/cart/cart_screen.dart';
import '../../features/checkout/checkout_screen.dart';
import '../../features/confirmation/confirmation_screen.dart';
import '../../features/favorites/favorites_screen.dart';
import '../../features/home/home_screen.dart';
import '../../features/menu/menu_screen.dart';
import '../../features/onboarding/onboarding_screen.dart';
import '../../features/orders/orders_screen.dart';
import '../../features/profile/profile_screen.dart';
import '../../features/restaurants/restaurants_screen.dart';
import '../../features/splash/splash_screen.dart';
import '../../features/tracking/tracking_screen.dart';
import '../widgets/bottom_nav.dart';

abstract final class Routes {
  static const splash = '/';
  static const onboarding = '/onboarding';
  static const login = '/login';
  static const home = '/home';
  static const favorites = '/favorites';
  static const orders = '/orders';
  static const profile = '/profile';
  static const restaurants = '/restaurants';
  static const cart = '/cart';
  static const checkout = '/checkout';
  static String restaurant(String id) => '/restaurant/$id';
  static String confirmed(String orderId) => '/confirmed/$orderId';
  static String tracking(String orderId) => '/tracking/$orderId';
}

CustomTransitionPage<void> _fadeThrough(GoRouterState s, Widget child) => CustomTransitionPage(
  key: s.pageKey,
  child: child,
  transitionDuration: const Duration(milliseconds: 450),
  transitionsBuilder: (context, a, sa, child) =>
      FadeThroughTransition(animation: a, secondaryAnimation: sa, fillColor: Colors.transparent, child: child),
);

CustomTransitionPage<void> _sharedAxis(
  GoRouterState s,
  Widget child, {
  SharedAxisTransitionType type = SharedAxisTransitionType.horizontal,
}) => CustomTransitionPage(
  key: s.pageKey,
  child: child,
  transitionDuration: const Duration(milliseconds: 400),
  reverseTransitionDuration: const Duration(milliseconds: 350),
  transitionsBuilder: (context, a, sa, child) => SharedAxisTransition(
    animation: a,
    secondaryAnimation: sa,
    transitionType: type,
    fillColor: Colors.transparent,
    child: child,
  ),
);

final appRouter = GoRouter(
  initialLocation: Routes.splash,
  routes: [
    GoRoute(path: Routes.splash, pageBuilder: (c, s) => _fadeThrough(s, const SplashScreen())),
    GoRoute(path: Routes.onboarding, pageBuilder: (c, s) => _fadeThrough(s, const OnboardingScreen())),
    GoRoute(path: Routes.login, pageBuilder: (c, s) => _fadeThrough(s, const LoginScreen())),
    StatefulShellRoute.indexedStack(
      pageBuilder: (c, s, shell) => _fadeThrough(s, MainShell(shell: shell)),
      branches: [
        StatefulShellBranch(
          routes: [
            GoRoute(
              path: Routes.home,
              pageBuilder: (c, s) => NoTransitionPage(child: const HomeScreen()),
            ),
          ],
        ),
        StatefulShellBranch(
          routes: [
            GoRoute(
              path: Routes.favorites,
              pageBuilder: (c, s) => NoTransitionPage(child: const FavoritesScreen()),
            ),
          ],
        ),
        StatefulShellBranch(
          routes: [
            GoRoute(
              path: Routes.orders,
              pageBuilder: (c, s) => NoTransitionPage(child: const OrdersScreen()),
            ),
          ],
        ),
        StatefulShellBranch(
          routes: [
            GoRoute(
              path: Routes.profile,
              pageBuilder: (c, s) => NoTransitionPage(child: const ProfileScreen()),
            ),
          ],
        ),
      ],
    ),
    GoRoute(
      path: Routes.restaurants,
      pageBuilder: (c, s) => _sharedAxis(
        s,
        RestaurantsScreen(
          initialQuery: s.uri.queryParameters['q'] ?? '',
          initialCategory: s.uri.queryParameters['cat'] ?? 'all',
          openFilters: s.uri.queryParameters['filters'] == '1',
        ),
      ),
    ),
    GoRoute(
      path: '/restaurant/:id',
      // Material page so the Hero flight from the card plays.
      pageBuilder: (c, s) => MaterialPage(
        key: s.pageKey,
        child: MenuScreen(restaurantId: s.pathParameters['id']!, heroTag: s.extra as String?),
      ),
    ),
    GoRoute(path: Routes.cart, pageBuilder: (c, s) => _sharedAxis(s, const CartScreen())),
    GoRoute(path: Routes.checkout, pageBuilder: (c, s) => _sharedAxis(s, const CheckoutScreen())),
    GoRoute(
      path: '/confirmed/:orderId',
      pageBuilder: (c, s) =>
          _sharedAxis(s, ConfirmationScreen(orderId: s.pathParameters['orderId']!), type: SharedAxisTransitionType.scaled),
    ),
    GoRoute(
      path: '/tracking/:orderId',
      pageBuilder: (c, s) =>
          _sharedAxis(s, TrackingScreen(orderId: s.pathParameters['orderId']!), type: SharedAxisTransitionType.vertical),
    ),
  ],
);
