import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/providers/alerts_provider.dart';
import '../../core/providers/auth_provider.dart';
import '../../core/router.dart';

class AppShell extends ConsumerWidget {
  final Widget child;
  const AppShell({super.key, required this.child});

  static const _destinations = [
    _NavItem(AppRoutes.dashboard, Icons.dashboard_outlined,  Icons.dashboard,     'Dashboard'),
    _NavItem(AppRoutes.patients,  Icons.people_outline,      Icons.people,        'Patients'),
    _NavItem(AppRoutes.history,   Icons.history_outlined,    Icons.history,       'History'),
    _NavItem(AppRoutes.alerts,    Icons.notifications_none,  Icons.notifications, 'Alerts'),
  ];

  int _selectedIndex(BuildContext context) {
    final loc = GoRouterState.of(context).uri.path;
    for (var i = 0; i < _destinations.length; i++) {
      if (loc == _destinations[i].path ||
          (i == 0 && loc.startsWith('/devices'))) return i;
    }
    return 0;
  }

  void _logout(BuildContext context, WidgetRef ref) {
    ref.read(authNotifierProvider.notifier).logout();
    // Router guard redirects to /login automatically
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final auth     = ref.watch(authNotifierProvider);
    final username = auth.user?.username ?? '';
    final role     = auth.user?.role     ?? '';
    final selected = _selectedIndex(context);
    final isWide   = MediaQuery.sizeOf(context).width >= 720;

    final alertCount = ref.watch(unacknowledgedCountProvider).valueOrNull ?? 0;

    if (isWide) {
      return Scaffold(
        body: Row(
          children: [
            NavigationRail(
              selectedIndex: selected,
              labelType:     NavigationRailLabelType.all,
              leading: Padding(
                padding: const EdgeInsets.symmetric(vertical: 8),
                child: Column(mainAxisSize: MainAxisSize.min, children: [
                  CircleAvatar(
                    radius: 20,
                    child: Text(username.isNotEmpty ? username[0].toUpperCase() : '?'),
                  ),
                  const SizedBox(height: 4),
                  Text(role, style: const TextStyle(fontSize: 11)),
                ]),
              ),
              trailing: IconButton(
                icon:    const Icon(Icons.logout),
                tooltip: 'Sign out',
                onPressed: () => _logout(context, ref),
              ),
              onDestinationSelected: (i) => context.go(_destinations[i].path),
              destinations: [
                for (var i = 0; i < _destinations.length; i++)
                  NavigationRailDestination(
                    icon:         _badgedIcon(Icon(_destinations[i].icon),         i == 3 ? alertCount : 0),
                    selectedIcon: _badgedIcon(Icon(_destinations[i].selectedIcon), i == 3 ? alertCount : 0),
                    label:        Text(_destinations[i].label),
                  ),
              ],
            ),
            const VerticalDivider(width: 1),
            Expanded(child: child),
          ],
        ),
      );
    }

    // ── Mobile layout ─────────────────────────────────────────────────────
    return Scaffold(
      appBar: AppBar(
        title: Row(mainAxisSize: MainAxisSize.min, children: [
          const Icon(Icons.medical_services_outlined, size: 20),
          const SizedBox(width: 8),
          const Text('Clinical DMS'),
        ]),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 4),
            child: PopupMenuButton<String>(
              tooltip: username,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 8),
                child: Row(mainAxisSize: MainAxisSize.min, children: [
                  CircleAvatar(
                    radius: 14,
                    child: Text(username.isNotEmpty ? username[0].toUpperCase() : '?',
                                style: const TextStyle(fontSize: 13)),
                  ),
                  const SizedBox(width: 4),
                  const Icon(Icons.arrow_drop_down),
                ]),
              ),
              itemBuilder: (_) => [
                PopupMenuItem(
                  enabled: false,
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(username, style: const TextStyle(fontWeight: FontWeight.bold)),
                    Text(role,     style: const TextStyle(fontSize: 12)),
                  ]),
                ),
                const PopupMenuDivider(),
                PopupMenuItem(
                  value: 'logout',
                  child: const Row(children: [
                    Icon(Icons.logout, size: 18),
                    SizedBox(width: 8),
                    Text('Sign out'),
                  ]),
                ),
              ],
              onSelected: (v) {
                if (v == 'logout') _logout(context, ref);
              },
            ),
          ),
        ],
      ),
      body: child,
      bottomNavigationBar: NavigationBar(
        selectedIndex:         selected,
        onDestinationSelected: (i) => context.go(_destinations[i].path),
        destinations: [
          for (var i = 0; i < _destinations.length; i++)
            NavigationDestination(
              icon:         _badgedIcon(Icon(_destinations[i].icon),         i == 3 ? alertCount : 0),
              selectedIcon: _badgedIcon(Icon(_destinations[i].selectedIcon), i == 3 ? alertCount : 0),
              label:        _destinations[i].label,
            ),
        ],
      ),
    );
  }
}

Widget _badgedIcon(Widget icon, int count) {
  if (count <= 0) return icon;
  return Badge(
    label: Text(count > 99 ? '99+' : '$count'),
    child: icon,
  );
}

class _NavItem {
  final String   path;
  final IconData icon;
  final IconData selectedIcon;
  final String   label;
  const _NavItem(this.path, this.icon, this.selectedIcon, this.label);
}
