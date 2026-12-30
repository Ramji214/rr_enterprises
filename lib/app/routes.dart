import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

// Authentication screens
import 'package:rr_enterprises/screens/auth/splash_screen.dart' as splash;
import 'package:rr_enterprises/screens/auth/login_screen.dart' as login;
import 'package:rr_enterprises/screens/auth/register_screen.dart' as register;
import 'package:rr_enterprises/screens/auth/registration_success_screen.dart'
    as registration;

// Admin screens
import 'package:rr_enterprises/screens/admin/admin_dashboard_screen.dart';
import 'package:rr_enterprises/screens/admin/women_entrepreneurs_screen.dart';
import 'package:rr_enterprises/screens/admin/entrepreneur_profile_screen.dart';
import 'package:rr_enterprises/screens/admin/orders_screen.dart';
import 'package:rr_enterprises/screens/admin/replenishment_screen.dart';
import 'package:rr_enterprises/screens/admin/product_master_screen.dart';
import 'package:rr_enterprises/screens/admin/stock_management_screen.dart';
import 'package:rr_enterprises/screens/admin/kit_management_screen.dart';
import 'package:rr_enterprises/screens/admin/logistics_screen.dart';
import 'package:rr_enterprises/screens/admin/reports_screen.dart';
import 'package:rr_enterprises/screens/admin/notifications_screen.dart';
import 'package:rr_enterprises/screens/admin/settings_screen.dart';
import 'package:rr_enterprises/screens/admin/profile_screen.dart';


// Logistics screens
import 'package:rr_enterprises/screens/logistics/logistics_dashboard_screen.dart'
    as logistics;
import 'package:rr_enterprises/screens/logistics/warehouse_inventory_screen.dart'
    as warehouse;
import 'package:rr_enterprises/screens/logistics/stock_movement_screen.dart'
    as stock_movement;
import 'package:rr_enterprises/screens/logistics/exceptions_screen.dart'
    as exceptions;

// Entrepreneur screen
import 'package:rr_enterprises/screens/entreprenuer/entrepreneur_dashboard_screen.dart'
    as entrepreneur;

import 'package:rr_enterprises/screens/admin/new_entrepreneur_screen.dart';

import 'package:rr_enterprises/screens/entreprenuer/entrepreneur_self_registration_screen.dart';
import 'package:rr_enterprises/screens/entreprenuer/entrepreneur_orders_screen.dart'
    as entrepreneur_orders;
import 'package:rr_enterprises/screens/entreprenuer/entrepreneur_inventory_screen.dart'
    as entrepreneur_inventory;
import 'package:rr_enterprises/screens/entreprenuer/entrepreneur_sales_report_screen.dart'
    as entrepreneur_sales;
    import 'package:rr_enterprises/screens/entreprenuer/entrepreneur_profile_screen.dart'
    as entrepreneur_profile;
    import 'package:rr_enterprises/screens/entreprenuer/entrepreneur_replenishment_screen.dart'
    as entrepreneur_replenishment;

import 'package:rr_enterprises/core/constants/api_config.dart';
import 'package:rr_enterprises/services/auth_service.dart';

// Routes reachable without signing in.
const Set<String> _publicRoutes = {
  '/splash',
  '/login',
  '/register',
  '/register-success',
  '/entrepreneur/register',
};

// Signed-out users go to login; signed-in users stay inside the route group
// of the dashboard their Frappe roles open.
String? _authGuard(BuildContext context, GoRouterState state) {
  final auth = AuthService.instance;
  final location = state.matchedLocation;
  final role = auth.isSignedIn ? auth.role : null;

  if (_publicRoutes.contains(location)) {
    if (location == '/login' && role != null) {
      return AuthService.routeForRole(role);
    }
    return null;
  }

  if (role == null) return '/login';

  // Development token mode: every screen is reachable for testing.
  if (ApiConfig.usesApiToken) return null;

  final home = AuthService.routeForRole(role);
  if (location == home || location.startsWith('$home/')) return null;
  return home;
}

final GoRouter appRouter = GoRouter(
  initialLocation: '/splash',
  refreshListenable: AuthService.instance,
  redirect: _authGuard,
  routes: [
    // Authentication
    GoRoute(
      path: '/splash',
      builder: (context, state) => const splash.SplashScreen(),
    ),
    GoRoute(
      path: '/login',
      builder: (context, state) => const login.LoginScreen(),
    ),
    GoRoute(
      path: '/register',
      builder: (context, state) => const register.RegisterScreen(),
    ),
    GoRoute(
      path: '/register-success',
      builder: (context, state) =>
          const registration.RegistrationSuccessScreen(),
    ),

    // Admin
    GoRoute(
      path: '/admin',
      builder: (context, state) => const AdminDashboardScreen(),
    ),
    GoRoute(
      path: '/admin/entrepreneurs',
      builder: (context, state) => const WomenEntrepreneursScreen(),
    ),
    GoRoute(
      path: '/admin/entrepreneur-profile',
      builder: (context, state) {
        final data = state.extra;

        if (data is Map<String, dynamic>) {
          return EntrepreneurProfileScreen(
            entrepreneurId: data['id']?.toString() ?? 'WE0000',
            name: data['name']?.toString() ?? 'Entrepreneur',
            location: data['location']?.toString() ?? 'Not available',
            phone: data['phone']?.toString() ?? 'Not available',
            email: data['email']?.toString() ?? 'Not available',
            status: data['status']?.toString() ?? 'Pending Approval',
            kitsPurchased:
                int.tryParse(data['purchased']?.toString() ?? '') ?? 0,
            kitsSold: int.tryParse(data['sold']?.toString() ?? '') ?? 0,
            currentStock: int.tryParse(data['stock']?.toString() ?? '') ?? 0,
          );
        }

        return const EntrepreneurProfileScreen();
      },
    ),
    GoRoute(
      path: '/admin/orders',
      builder: (context, state) => const OrdersScreen(),
    ),
    GoRoute(
      path: '/admin/replenishments',
      builder: (context, state) => const ReplenishmentScreen(),
    ),
    GoRoute(
      path: '/admin/inventory',
      builder: (context, state) => const ProductMasterScreen(),
    ),
    GoRoute(
      path: '/admin/stock',
      builder: (context, state) => const StockManagementScreen(),
    ),
    GoRoute(
      path: '/admin/kits',
      builder: (context, state) => const KitManagementScreen(),
    ),
    GoRoute(
      path: '/admin/logistics',
      builder: (context, state) => const LogisticsScreen(),
    ),
    GoRoute(
      path: '/admin/reports',
      builder: (context, state) => const ReportsScreen(),
    ),
    GoRoute(
      path: '/admin/notifications',
      builder: (context, state) => const NotificationsScreen(),
    ),
    GoRoute(
      path: '/admin/settings',
      builder: (context, state) => const SettingsScreen(),
    ),
    GoRoute(
      path: '/admin/profile',
      builder: (context, state) => const ProfileScreen(),
    ),

    // Logistics
    GoRoute(
      path: '/logistics',
      builder: (context, state) => const logistics.LogisticsDashboardScreen(),
    ),
    GoRoute(
      path: '/logistics/inventory',
      builder: (context, state) => const warehouse.WarehouseInventoryScreen(),
    ),
    GoRoute(
      path: '/logistics/stock-movement',
      builder: (context, state) => const stock_movement.StockMovementScreen(),
    ),
    GoRoute(
      path: '/logistics/exceptions',
      builder: (context, state) => const exceptions.ExceptionsScreen(),
    ),

    // Entrepreneur
    GoRoute(
      path: '/entrepreneur',
      builder: (context, state) =>
          const entrepreneur.EntrepreneurDashboardScreen(),
    ),
    GoRoute(
      path: '/admin/new-entrepreneur',
      builder: (context, state) => const NewEntrepreneurScreen(),
    ),
    GoRoute(
      path: '/entrepreneur/register',
      builder: (context, state) => const EntrepreneurSelfRegistrationScreen(),
    ),
    GoRoute(
      path: '/entrepreneur/orders',
      builder: (context, state) =>
          const entrepreneur_orders.EntrepreneurOrdersScreen(),
    ),
    GoRoute(
      path: '/entrepreneur/inventory',
      builder: (context, state) =>
          const entrepreneur_inventory.EntrepreneurInventoryScreen(),
    ),
    GoRoute(
      path: '/entrepreneur/sales-report',
      builder: (context, state) =>
          const entrepreneur_sales.EntrepreneurSalesReportScreen(),
    ),
    GoRoute(
  path: '/entrepreneur/profile',
  builder: (context, state) =>
      const entrepreneur_profile.EntrepreneurProfileScreen(),
),
GoRoute(
  path: '/entrepreneur/replenishment',
  builder: (context, state) =>
      const entrepreneur_replenishment.EntrepreneurReplenishmentScreen(),
),
  ],
);

class PlaceholderScreen extends StatelessWidget {
  final String title;

  const PlaceholderScreen({super.key, required this.title});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(title)),
      body: Center(
        child: Text(
          '$title screen will be implemented next.',
          textAlign: TextAlign.center,
          style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w600),
        ),
      ),
    );
  }
}
