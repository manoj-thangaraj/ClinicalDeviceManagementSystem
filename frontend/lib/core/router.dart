import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../features/alerts/alerts_screen.dart';
import '../features/auth/login_screen.dart';
import '../features/dashboard/dashboard_screen.dart';
import '../features/device_monitor/device_monitor_screen.dart';
import '../features/history/history_screen.dart';
import '../features/patients/patients_screen.dart';
import '../shared/widgets/app_shell.dart';
import 'providers/auth_provider.dart';

// ---------------------------------------------------------------------------
// Route name constants
// ---------------------------------------------------------------------------
class AppRoutes {
  static const login         = '/login';
  static const dashboard     = '/';
  static const deviceMonitor = '/devices/:id';
  static const patients      = '/patients';
  static const history       = '/history';
  static const alerts        = '/alerts';
}

// ---------------------------------------------------------------------------
// RouterNotifier — bridges Riverpod auth state → GoRouter refreshListenable
// ---------------------------------------------------------------------------
class _RouterNotifier extends ChangeNotifier {
  _RouterNotifier(this._ref) {
    // Rebuild the router whenever auth state changes
    _ref.listen<AuthState>(authNotifierProvider, (_, __) => notifyListeners());
  }
  final Ref _ref;
}

// ---------------------------------------------------------------------------
// Router provider
// ---------------------------------------------------------------------------
final routerProvider = Provider<GoRouter>((ref) {
  final notifier = _RouterNotifier(ref);

  return GoRouter(
    initialLocation:    AppRoutes.dashboard,
    refreshListenable:  notifier,
    debugLogDiagnostics: false,
    redirect: (context, state) {
      final auth        = ref.read(authNotifierProvider);
      final isLoggedIn  = auth.isAuthenticated;
      final isLoginPage = state.matchedLocation == AppRoutes.login;

      if (!isLoggedIn && !isLoginPage) return AppRoutes.login;
      if (isLoggedIn && isLoginPage)  return AppRoutes.dashboard;
      return null;
    },
    routes: [
      GoRoute(
        path:    AppRoutes.login,
        name:    'login',
        builder: (_, __) => const LoginScreen(),
      ),
      ShellRoute(
        builder: (_, __, child) => AppShell(child: child),
        routes: [
          GoRoute(
            path:    AppRoutes.dashboard,
            name:    'dashboard',
            builder: (_, __) => const DashboardScreen(),
          ),
          GoRoute(
            path:    AppRoutes.deviceMonitor,
            name:    'deviceMonitor',
            builder: (_, state) {
              final id = int.tryParse(state.pathParameters['id'] ?? '0') ?? 0;
              return DeviceMonitorScreen(deviceId: id);
            },
          ),
          GoRoute(
            path:    AppRoutes.patients,
            name:    'patients',
            builder: (_, __) => const PatientsScreen(),
          ),
          GoRoute(
            path:    AppRoutes.history,
            name:    'history',
            builder: (_, __) => const HistoryScreen(),
          ),
          GoRoute(
            path:    AppRoutes.alerts,
            name:    'alerts',
            builder: (_, __) => const AlertsScreen(),
          ),
        ],
      ),
    ],
  );
});
